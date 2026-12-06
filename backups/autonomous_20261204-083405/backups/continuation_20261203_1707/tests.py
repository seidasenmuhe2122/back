import json
import hashlib
import os
import re
from datetime import timedelta
from importlib.util import module_from_spec, spec_from_file_location
from io import BytesIO
from pathlib import Path
import tempfile
from types import SimpleNamespace
from unittest.mock import patch

from django.conf import settings as django_settings
from django.contrib import admin
from django.contrib.auth.signals import user_login_failed
from django.contrib.auth.models import Permission
from django.contrib.messages.storage.fallback import FallbackStorage
from django.core.cache import cache
from django.core.files.uploadedfile import SimpleUploadedFile
from django.db import DatabaseError, connection
from django.db.migrations.executor import MigrationExecutor
from django.http import HttpResponse
from django.contrib.sessions.middleware import SessionMiddleware
from django.test import (
    Client,
    RequestFactory,
    SimpleTestCase,
    TestCase,
    TransactionTestCase,
    override_settings,
)
from django.test.client import BOUNDARY, encode_multipart
from django.urls import resolve, reverse
from django.utils import timezone
from PIL import Image
from firebase_admin import auth as firebase_auth
from firebase_admin import firestore
from firebase_admin import messaging
from firebase_admin.exceptions import FirebaseError
from google.api_core.exceptions import GoogleAPICallError, InvalidArgument
from rest_framework.authtoken.models import Token
from rest_framework.exceptions import ValidationError

from accounts.models import AdSenseReport, CustomUser
from .models import (
    AnalyticsEvent,
    AdminMobileSession,
    Article,
    ArticleBookmark,
    ArticleGallery,
    ArticleLike,
    AuditLog,
    Category,
    Comment,
    DashboardWidgetConfig,
    Feedback,
    NotificationPreference,
    NotificationReceipt,
    NotificationTopicSubscription,
    PushNotification,
    PushDevice,
    PushDelivery,
    SystemSetting,
    UserReport,
)
from .serializers import SystemSettingSerializer
from .serializers import RegisterSerializer
from .services import DashboardAnalyticsService
from .views import (
    ADMIN_MOBILE_SESSION_DURATION,
    AdminMobileLoginRateThrottle,
)
from . import firebase_article_images
from .firebase_article_images import MAX_FIRESTORE_IMAGE_BYTES
from .firebase_notifications import FirebaseConfigurationError, send_notification
from .firebase_auth import _firebase_app, verify_firebase_id_token
from .middleware import EndpointRateLimitMiddleware
from .security import login_failure_cache_keys
from .admin import (
    ArticleGalleryAdminForm,
    ArticleAdminForm,
    ArticleAdmin,
    CommentAdminForm,
    FeedbackAdminForm,
    NewsletterBroadcastAdminForm,
    PushNotificationAdmin,
    PushNotificationAdminForm,
    SystemSettingAdminForm,
    UserReportAdminForm,
)


def admin_path(suffix=''):
    return f'/{django_settings.ADMIN_URL}{suffix.lstrip("/")}'


def valid_png_upload(name='image.png', trailing_bytes=b''):
    image_buffer = BytesIO()
    Image.new('RGB', (1, 1), color='white').save(image_buffer, format='PNG')
    return SimpleUploadedFile(
        name,
        image_buffer.getvalue() + trailing_bytes,
        content_type='image/png',
    )


def load_settings_with_environment(environment):
    settings_path = Path(__file__).resolve().parents[1] / 'myapp' / 'settings.py'
    with patch.dict(os.environ, environment, clear=True):
        spec = spec_from_file_location('ven_app_test_settings', settings_path)
        module = module_from_spec(spec)
        spec.loader.exec_module(module)
    return module


class SecurityBoundaryTests(TestCase):
    def setUp(self):
        self.category = Category.objects.create(name='Security')
        self.subscriber = CustomUser.objects.create_user(
            username='security-subscriber', password='secret123', role=CustomUser.ROLE_SUBSCRIBER,
        )
        self.author = CustomUser.objects.create_user(
            username='security-author', password='secret123', role=CustomUser.ROLE_AUTHOR,
        )
        self.editor = CustomUser.objects.create_user(
            username='security-editor', password='secret123', role=CustomUser.ROLE_EDITOR,
        )

    def test_subscriber_cannot_mutate_taxonomy_or_create_articles(self):
        self.client.force_login(self.subscriber)

        category_response = self.client.post('/api/categories/', {'name': 'Forbidden'}, content_type='application/json')
        tag_response = self.client.post('/api/tags/', {'name': 'Forbidden'}, content_type='application/json')
        article_response = self.client.post(
            '/api/articles/',
            {'title': 'Forbidden', 'content': '<script>alert(1)</script>', 'category': self.category.pk, 'status': 'published'},
            content_type='application/json',
        )

        self.assertEqual(category_response.status_code, 403)
        self.assertEqual(tag_response.status_code, 403)
        self.assertEqual(article_response.status_code, 403)

    @override_settings(AUTH_LOGIN_FAILURE_LIMIT=20)
    def test_token_login_is_rate_limited(self):
        cache.clear()
        credentials = json.dumps({'username': self.subscriber.username, 'password': 'incorrect-password'})
        responses = [
            self.client.post('/api/login/', credentials, content_type='application/json')
            for _ in range(11)
        ]

        self.assertTrue(all(response.status_code == 400 for response in responses[:10]))
        self.assertEqual(responses[-1].status_code, 429)

    def test_token_logout_revokes_the_current_token(self):
        token, _ = Token.objects.get_or_create(user=self.subscriber)

        response = self.client.post(
            '/api/logout/',
            '{}',
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {token.key}',
        )

        self.assertEqual(response.status_code, 204)
        self.assertFalse(Token.objects.filter(pk=token.pk).exists())
        self.assertEqual(self.client.get('/api/me/').status_code, 403)

    def test_token_logout_requires_authentication_and_only_revokes_own_token(self):
        subscriber_token, _ = Token.objects.get_or_create(user=self.subscriber)
        editor_token, _ = Token.objects.get_or_create(user=self.editor)

        self.assertEqual(
            self.client.post('/api/logout/', '{}', content_type='application/json').status_code,
            401,
        )

        response = self.client.post(
            '/api/logout/',
            '{}',
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {subscriber_token.key}',
        )

        self.assertEqual(response.status_code, 204)
        self.assertFalse(Token.objects.filter(pk=subscriber_token.pk).exists())
        self.assertTrue(Token.objects.filter(pk=editor_token.pk).exists())

    def test_successful_login_rotates_the_previous_token(self):
        old_token, _ = Token.objects.get_or_create(user=self.subscriber)

        response = self.client.post(
            '/api/login/',
            json.dumps({'username': self.subscriber.username, 'password': 'secret123'}),
            content_type='application/json',
        )

        self.assertEqual(response.status_code, 200)
        self.assertNotEqual(response.json()['token'], old_token.key)
        self.assertFalse(Token.objects.filter(pk=old_token.pk).exists())

    def test_failed_login_does_not_revoke_the_existing_token(self):
        old_token, _ = Token.objects.get_or_create(user=self.subscriber)

        response = self.client.post(
            '/api/login/',
            json.dumps({'username': self.subscriber.username, 'password': 'wrong-password'}),
            content_type='application/json',
        )

        self.assertEqual(response.status_code, 400)
        self.assertTrue(Token.objects.filter(pk=old_token.pk).exists())

    def test_push_device_registration_is_authenticated_and_moves_token_on_account_switch(self):
        body = json.dumps({'token': 'device-registration-token', 'platform': 'android'})
        response = self.client.post(
            '/api/notifications/devices/',
            body,
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {Token.objects.create(user=self.subscriber).key}',
        )
        self.assertEqual(response.status_code, 201)
        device = PushDevice.objects.get(token='device-registration-token')
        self.assertEqual(device.user, self.subscriber)

        response = self.client.post(
            '/api/notifications/devices/',
            body,
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {Token.objects.create(user=self.editor).key}',
        )
        self.assertEqual(response.status_code, 200)
        device.refresh_from_db()
        self.assertEqual(device.user, self.editor)
        self.assertEqual(PushDevice.objects.filter(token='device-registration-token').count(), 1)

    def test_logout_revokes_push_registration_for_current_device(self):
        token = Token.objects.create(user=self.subscriber)
        device = PushDevice.objects.create(
            user=self.subscriber,
            token='logout-device-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )

        response = self.client.post(
            '/api/logout/',
            json.dumps({'push_token': device.token}),
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {token.key}',
        )

        self.assertEqual(response.status_code, 204)
        self.assertFalse(PushDevice.objects.filter(pk=device.pk).exists())
        self.assertFalse(Token.objects.filter(pk=token.pk).exists())

    def test_notification_preferences_and_history_are_user_scoped(self):
        token = Token.objects.create(user=self.subscriber)
        notification = PushNotification.objects.create(
            title='Private update',
            body='For the subscriber only',
            target_type=PushNotification.TARGET_USER,
            target_user=self.subscriber,
        )
        NotificationReceipt.objects.create(
            user=self.subscriber,
            notification=notification,
        )
        headers = {'HTTP_AUTHORIZATION': f'Token {token.key}'}

        preferences = self.client.patch(
            '/api/notifications/preferences/',
            json.dumps({
                'enabled': False,
                'topics': ['technology', 'world-news'],
            }),
            content_type='application/json',
            **headers,
        )
        self.assertEqual(preferences.json()['topics'], ['technology', 'world-news'])
        self.assertEqual(
            NotificationTopicSubscription.objects.filter(user=self.subscriber).count(),
            2,
        )

        history = self.client.get('/api/notifications/history/', **headers)
        self.assertEqual(history.status_code, 200)
        self.assertEqual([item['id'] for item in history.json()['results']], [notification.pk])

        mark_read = self.client.post(
            f'/api/notifications/{notification.pk}/read/',
            '{}',
            content_type='application/json',
            **headers,
        )
        self.assertEqual(mark_read.status_code, 200)
        self.assertIsNotNone(
            NotificationReceipt.objects.get(
                user=self.subscriber,
                notification=notification,
            ).read_at,
        )

        other_user_token = Token.objects.create(user=self.editor)
        other_history = self.client.get(
            '/api/notifications/history/',
            HTTP_AUTHORIZATION=f'Token {other_user_token.key}',
        )
        self.assertEqual(other_history.json()['results'], [])

    def test_invalid_notification_preference_patch_does_not_partially_update(self):
        token = Token.objects.create(user=self.subscriber)
        response = self.client.patch(
            '/api/notifications/preferences/',
            json.dumps({'enabled': False, 'topics': ['invalid/topic']}),
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {token.key}',
        )

        self.assertEqual(response.status_code, 400)
        self.assertFalse(
            NotificationPreference.objects.filter(
                user=self.subscriber,
                enabled=False,
            ).exists(),
        )

    def test_registration_is_rate_limited(self):
        self.client.defaults['REMOTE_ADDR'] = '192.0.2.81'
        responses = [
            self.client.post('/api/register/', {}, content_type='application/json')
            for _ in range(6)
        ]

        self.assertTrue(all(response.status_code == 400 for response in responses[:5]))
        self.assertEqual(responses[-1].status_code, 429)

    def test_feedback_is_rate_limited(self):
        self.client.defaults['REMOTE_ADDR'] = '192.0.2.82'
        responses = [
            self.client.post('/api/feedback/', {}, content_type='application/json')
            for _ in range(11)
        ]

        self.assertTrue(all(response.status_code == 400 for response in responses[:10]))
        self.assertEqual(responses[-1].status_code, 429)

    def test_author_cannot_manage_taxonomy_or_view_staff_analytics(self):
        self.client.force_login(self.author)

        category_response = self.client.post(
            '/api/categories/', {'name': 'Author-only category'}, content_type='application/json',
        )
        tag_response = self.client.post(
            '/api/tags/', {'name': 'author-only-tag'}, content_type='application/json',
        )
        stats_response = self.client.get('/api/dashboard-stats/')
        widgets_response = self.client.get('/api/dashboard/widgets/')
        analytics_response = self.client.get('/api/admin/analytics/')
        metrics_response = self.client.get('/api/dashboard-metrics/')
        audit_response = self.client.get('/api/audit-logs/')

        self.assertEqual(category_response.status_code, 403)
        self.assertEqual(tag_response.status_code, 403)
        self.assertEqual(stats_response.status_code, 403)
        self.assertEqual(widgets_response.status_code, 403)
        self.assertEqual(analytics_response.status_code, 403)
        self.assertEqual(metrics_response.status_code, 403)
        self.assertEqual(audit_response.status_code, 403)

    def test_editor_retains_taxonomy_management_access(self):
        self.client.force_login(self.editor)

        category_response = self.client.post(
            '/api/categories/', {'name': 'Editor-managed category'}, content_type='application/json',
        )
        tag_response = self.client.post(
            '/api/tags/', {'name': 'editor-managed-tag'}, content_type='application/json',
        )

        self.assertEqual(category_response.status_code, 201, category_response.content)
        self.assertEqual(tag_response.status_code, 201, tag_response.content)

    def test_author_articles_stay_under_review_and_cannot_be_deleted(self):
        self.client.force_login(self.author)
        response = self.client.post(
            '/api/articles/',
            {'title': 'Review me', 'content': 'Article body', 'category': self.category.pk, 'status': 'published'},
            content_type='application/json',
        )

        self.assertEqual(response.status_code, 201, response.content)
        article = Article.objects.get(title='Review me')
        self.assertEqual(article.status, Article.STATUS_UNDER_REVIEW)
        self.assertEqual(article.author_id, self.author.pk)

        update = self.client.patch(
            f'/api/articles/{article.pk}/', {'status': 'published'}, content_type='application/json',
        )
        self.assertEqual(update.status_code, 200)
        article.refresh_from_db()
        self.assertEqual(article.status, Article.STATUS_UNDER_REVIEW)

        delete = self.client.delete(f'/api/articles/{article.pk}/')
        self.assertEqual(delete.status_code, 403)

    def test_author_cannot_bypass_article_status_rules_with_admin_actions(self):
        article = Article.objects.create(
            title='Published author story',
            content='Story body',
            category=self.category,
            author=self.author,
            status=Article.STATUS_PUBLISHED,
        )
        notification = PushNotification.objects.get(article_id=article.pk)
        request = RequestFactory().post(admin_path('news/article/'))
        SessionMiddleware(lambda request: None).process_request(request)
        request.user = self.author
        request._messages = FallbackStorage(request)
        article_admin = ArticleAdmin(Article, admin.site)
        queryset = Article.objects.filter(pk=article.pk)

        article_admin.mark_as_draft(request, queryset)
        article.refresh_from_db()
        self.assertEqual(article.status, Article.STATUS_PUBLISHED)

        article_admin.mark_as_archived(request, queryset)
        article.refresh_from_db()
        self.assertEqual(article.status, Article.STATUS_PUBLISHED)

        article_admin.send_article_notifications(request, queryset)
        notification.refresh_from_db()
        self.assertFalse(notification.is_sent)

    def test_subscriber_cannot_view_or_mutate_dashboard_data(self):
        self.client.force_login(self.subscriber)

        stats = self.client.get('/api/dashboard-stats/')
        widgets = self.client.get('/api/dashboard/widgets/')
        create_widget = self.client.post('/api/dashboard/widgets/', {'widget_type': 'metric'}, content_type='application/json')

        self.assertEqual(stats.status_code, 403)
        self.assertEqual(widgets.status_code, 403)
        self.assertEqual(create_widget.status_code, 403)

    def test_anonymous_mobile_settings_response_excludes_operational_secrets(self):
        settings = SystemSetting.get_instance()
        settings.admob_app_id = 'secret-app-id'
        settings.ad_networks = [{'placement': 'secret-placement'}]
        settings.save()

        response = self.client.get('/api/settings/1/')

        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertNotIn('admob_app_id', payload)
        self.assertNotIn('ad_networks', payload)
        self.assertIn('latest_version', payload)

    def test_rich_text_is_sanitized_before_public_rendering(self):
        article = Article.objects.create(
            title='Sanitized story',
            content='<p>Safe</p><script>alert(1)</script><a href="javascript:alert(1)">Unsafe</a>',
            category=self.category,
            status=Article.STATUS_PUBLISHED,
        )

        self.assertEqual(article.content, '<p>Safe</p>alert(1)<a>Unsafe</a>')
        self.assertNotIn('<script', article.content)
        self.assertNotIn('javascript:', article.content)

    def test_rich_text_new_tab_links_are_protected_from_tabnabbing(self):
        article = Article.objects.create(
            title='Safe external link',
            content='<a href="https://example.com" target="_blank">External source</a>',
            category=self.category,
            status=Article.STATUS_PUBLISHED,
        )

        self.assertIn('target="_blank"', article.content)
        self.assertIn('rel="noopener noreferrer"', article.content)

    def test_homepage_survives_malformed_ui_button_settings(self):
        settings = SystemSetting.get_instance()
        settings.ui_buttons = ['not', 'a', 'dict']
        settings.save()

        response = self.client.get('/')

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'Home')
        self.assertContains(response, 'Latest')
        self.assertNotContains(response, f'href="{admin_path()}"')

    def test_public_pages_do_not_expose_admin_login_path_as_plain_text(self):
        response = self.client.get('/')

        self.assertContains(response, 'data-admin-login-encoded=')
        self.assertNotContains(response, admin_path('login/'))


class FirebaseIdentityLinkTests(TestCase):
    def setUp(self):
        self.user = CustomUser.objects.create_user(
            username='firebase-link-user',
            email='user@example.com',
            password='legacy-password',
        )
        self.token = Token.objects.create(user=self.user)

    def _link(self, id_token='firebase-id-token', **claims):
        with patch(
            'news.views.verify_firebase_id_token',
            return_value={
                'uid': 'firebase-user-123',
                'email': 'user@example.com',
                'email_verified': True,
                **claims,
            },
        ):
            return self.client.post(
                '/api/firebase/link/',
                json.dumps({'id_token': id_token}),
                content_type='application/json',
                HTTP_AUTHORIZATION=f'Token {self.token.key}',
            )

    @patch('news.firebase_auth.firebase_admin.get_app', side_effect=ValueError)
    @patch('news.firebase_auth.firebase_admin.initialize_app')
    def test_local_auth_emulator_initializes_without_service_account(
        self,
        initialize_app,
        _get_app,
    ):
        emulator_app = SimpleNamespace(project_id='ven-app-eefd2')
        initialize_app.return_value = emulator_app

        with patch.dict(
            'os.environ',
            {
                'FIREBASE_AUTH_EMULATOR_HOST': '127.0.0.1:9099',
                'FIREBASE_PROJECT_ID': 'ven-app-eefd2',
            },
            clear=False,
        ):
            self.assertIs(_firebase_app(), emulator_app)

        initialize_app.assert_called_once_with(
            options={'projectId': 'ven-app-eefd2'},
            name='ven-auth-emulator',
        )

    @patch('news.firebase_auth.firebase_admin.get_app')
    def test_local_auth_emulator_rejects_non_loopback_host(self, get_app):
        with patch.dict(
            'os.environ',
            {
                'FIREBASE_AUTH_EMULATOR_HOST': 'firebase.google.com:9099',
                'FIREBASE_PROJECT_ID': 'ven-app-eefd2',
            },
            clear=False,
        ):
            with self.assertRaises(FirebaseConfigurationError):
                _firebase_app()

        get_app.assert_not_called()

    @patch('news.firebase_auth.firebase_admin.get_app')
    def test_local_auth_emulator_rejects_unexpected_project_id(self, get_app):
        with patch.dict(
            'os.environ',
            {
                'FIREBASE_AUTH_EMULATOR_HOST': '127.0.0.1:9099',
                'FIREBASE_PROJECT_ID': 'another-project',
            },
            clear=False,
        ):
            with self.assertRaises(FirebaseConfigurationError):
                _firebase_app()

        get_app.assert_not_called()

    def test_firebase_link_requires_existing_django_authentication(self):
        response = self.client.post(
            '/api/firebase/link/',
            json.dumps({'id_token': 'firebase-id-token'}),
            content_type='application/json',
        )

        self.assertEqual(response.status_code, 403)
        self.assertIsNone(self.user.firebase_uid)

    def test_links_only_a_revocation_checked_verified_matching_identity(self):
        response = self._link()

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {'linked': True})
        self.user.refresh_from_db()
        self.assertEqual(self.user.firebase_uid, 'firebase-user-123')

    def test_link_preserves_existing_user_id_role_and_permissions(self):
        self.user.role = CustomUser.ROLE_EDITOR
        self.user.save()
        user_id = self.user.pk
        role = self.user.role
        is_staff = self.user.is_staff
        is_superuser = self.user.is_superuser
        permissions = set(
            self.user.user_permissions.values_list('pk', flat=True),
        )

        response = self._link()

        self.assertEqual(response.status_code, 200)
        self.user.refresh_from_db()
        self.assertEqual(self.user.pk, user_id)
        self.assertEqual(self.user.role, role)
        self.assertEqual(self.user.is_staff, is_staff)
        self.assertEqual(self.user.is_superuser, is_superuser)
        self.assertEqual(
            set(self.user.user_permissions.values_list('pk', flat=True)),
            permissions,
        )
        self.assertEqual(self.user.firebase_uid, 'firebase-user-123')

    def test_link_is_idempotent_for_the_same_firebase_uid(self):
        self.user.firebase_uid = 'firebase-user-123'
        self.user.save(update_fields=['firebase_uid'])

        response = self._link()

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {'linked': True})

    def test_unverified_firebase_email_is_rejected(self):
        response = self._link(email_verified=False)

        self.assertEqual(response.status_code, 403)
        self.user.refresh_from_db()
        self.assertIsNone(self.user.firebase_uid)

    def test_firebase_email_must_match_existing_account(self):
        response = self._link(email='different@example.com')

        self.assertEqual(response.status_code, 409)
        self.user.refresh_from_db()
        self.assertIsNone(self.user.firebase_uid)

    def test_firebase_uid_cannot_be_claimed_by_another_django_user(self):
        other_user = CustomUser.objects.create_user(
            username='firebase-link-other',
            email='other@example.com',
            password='legacy-password',
            firebase_uid='firebase-user-123',
        )

        response = self._link()

        self.assertEqual(response.status_code, 409)
        self.user.refresh_from_db()
        other_user.refresh_from_db()
        self.assertIsNone(self.user.firebase_uid)
        self.assertEqual(other_user.firebase_uid, 'firebase-user-123')

    def test_account_cannot_be_relinked_to_a_different_firebase_uid(self):
        self.user.firebase_uid = 'previous-firebase-user'
        self.user.save(update_fields=['firebase_uid'])

        response = self._link()

        self.assertEqual(response.status_code, 409)
        self.user.refresh_from_db()
        self.assertEqual(self.user.firebase_uid, 'previous-firebase-user')

    @patch(
        'news.views.verify_firebase_id_token',
        side_effect=firebase_auth.InvalidIdTokenError('invalid token'),
    )
    def test_invalid_firebase_id_token_is_rejected(self, _verify_token):
        response = self.client.post(
            '/api/firebase/link/',
            json.dumps({'id_token': 'invalid-token'}),
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {self.token.key}',
        )

        self.assertEqual(response.status_code, 401)
        self.user.refresh_from_db()
        self.assertIsNone(self.user.firebase_uid)

    def test_expired_and_revoked_firebase_id_tokens_are_rejected(self):
        token_errors = (
            firebase_auth.ExpiredIdTokenError('expired token', Exception()),
            firebase_auth.RevokedIdTokenError('revoked token'),
        )
        for error in token_errors:
            with self.subTest(error=type(error).__name__):
                with patch(
                    'news.views.verify_firebase_id_token',
                    side_effect=error,
                ):
                    response = self.client.post(
                        '/api/firebase/link/',
                        json.dumps({'id_token': 'expired-or-revoked-token'}),
                        content_type='application/json',
                        HTTP_AUTHORIZATION=f'Token {self.token.key}',
                    )

                self.assertEqual(response.status_code, 401)
                self.user.refresh_from_db()
                self.assertIsNone(self.user.firebase_uid)

    @patch(
        'news.views.verify_firebase_id_token',
        side_effect=FirebaseConfigurationError('Firebase not configured'),
    )
    def test_missing_firebase_admin_configuration_is_reported_as_unavailable(
        self,
        _verify_token,
    ):
        response = self.client.post(
            '/api/firebase/link/',
            json.dumps({'id_token': 'firebase-id-token'}),
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {self.token.key}',
        )

        self.assertEqual(response.status_code, 503)
        self.user.refresh_from_db()
        self.assertIsNone(self.user.firebase_uid)

    def test_rejects_empty_or_non_string_firebase_id_tokens(self):
        for id_token in ('', 42):
            with self.subTest(id_token=id_token):
                response = self.client.post(
                    '/api/firebase/link/',
                    json.dumps({'id_token': id_token}),
                    content_type='application/json',
                    HTTP_AUTHORIZATION=f'Token {self.token.key}',
                )
                self.assertEqual(response.status_code, 400)

        response = self.client.post(
            '/api/firebase/link/',
            json.dumps(['not', 'an', 'object']),
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {self.token.key}',
        )
        self.assertEqual(response.status_code, 400)

    @patch('news.firebase_auth._firebase_app', return_value=object())
    @patch('news.firebase_auth.firebase_auth.verify_id_token')
    def test_firebase_id_token_verification_checks_revocation(
        self,
        verify_token,
        firebase_app,
    ):
        verify_token.return_value = {'uid': 'firebase-user-123'}

        claims = verify_firebase_id_token('firebase-id-token')

        self.assertEqual(claims['uid'], 'firebase-user-123')
        verify_token.assert_called_once_with(
            'firebase-id-token',
            app=firebase_app.return_value,
            check_revoked=True,
        )


class CSRFSecurityTests(TestCase):
    def setUp(self):
        self.editor = CustomUser.objects.create_user(
            username='csrf-editor',
            password='secret123',
            role=CustomUser.ROLE_EDITOR,
        )

    def test_public_mutation_apis_reject_form_encoded_requests(self):
        for path in ('/api/login/', '/api/register/', '/api/feedback/'):
            with self.subTest(path=path):
                response = self.client.post(path, {'username': 'attacker', 'message': 'spam'})
                self.assertEqual(response.status_code, 415)

    def test_session_authenticated_api_mutation_requires_csrf_token(self):
        client = Client(enforce_csrf_checks=True)
        client.force_login(self.editor)
        payload = json.dumps({'name': 'Session category'})

        rejected = client.post('/api/categories/', payload, content_type='application/json')
        self.assertEqual(rejected.status_code, 403)

        csrf_token = 'a' * 32
        client.cookies['csrftoken'] = csrf_token
        accepted = client.post(
            '/api/categories/',
            payload,
            content_type='application/json',
            HTTP_X_CSRFTOKEN=csrf_token,
        )
        self.assertEqual(accepted.status_code, 201, accepted.content)

    def test_token_authenticated_api_mutation_uses_authorization_header(self):
        token, _ = Token.objects.get_or_create(user=self.editor)
        client = Client(enforce_csrf_checks=True)

        response = client.post(
            '/api/categories/',
            json.dumps({'name': 'Token category'}),
            content_type='application/json',
            HTTP_AUTHORIZATION=f'Token {token.key}',
        )

        self.assertEqual(response.status_code, 201, response.content)


class XSSAndSecurityHeadersTests(TestCase):
    def setUp(self):
        self.category = Category.objects.create(name='XSS checks')

    def test_response_security_headers_and_matching_csp_nonce(self):
        response = self.client.get('/')
        content = response.content.decode()
        content_security_policy = response['Content-Security-Policy']
        nonce_match = re.search(r'<script nonce="([^"]+)"', content)

        self.assertEqual(response['X-XSS-Protection'], '0')
        self.assertEqual(response['X-Content-Type-Options'], 'nosniff')
        self.assertEqual(response['X-Frame-Options'], 'DENY')
        self.assertEqual(response['Referrer-Policy'], 'same-origin')
        self.assertIsNotNone(nonce_match)
        self.assertIn(f"'nonce-{nonce_match.group(1)}'", content_security_policy)
        self.assertNotIn("'unsafe-inline'", content_security_policy.split('script-src', 1)[1].split(';', 1)[0])

    def test_hsts_is_sent_for_https_responses(self):
        with override_settings(
            SECURE_HSTS_SECONDS=3600,
            SECURE_HSTS_INCLUDE_SUBDOMAINS=True,
            SECURE_HSTS_PRELOAD=True,
        ):
            response = self.client.get('/', secure=True)

        self.assertIn('max-age=3600', response['Strict-Transport-Security'])
        self.assertIn('includeSubDomains', response['Strict-Transport-Security'])
        self.assertIn('preload', response['Strict-Transport-Security'])

    def test_session_and_csrf_cookie_security_settings(self):
        self.assertTrue(django_settings.SESSION_COOKIE_HTTPONLY)
        self.assertTrue(django_settings.CSRF_COOKIE_HTTPONLY)
        self.assertEqual(django_settings.SESSION_COOKIE_SAMESITE, 'Lax')
        self.assertEqual(django_settings.CSRF_COOKIE_SAMESITE, 'Lax')
        self.assertEqual(django_settings.SESSION_COOKIE_SECURE, django_settings.SECURE_MODE)
        self.assertEqual(django_settings.CSRF_COOKIE_SECURE, django_settings.SECURE_MODE)

    def test_admin_and_analytics_inline_blocks_receive_csp_nonces(self):
        admin_user = CustomUser.objects.create_user(
            username='csp-admin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        admin_response = self.client.get(admin_path())
        admin_content = admin_response.content.decode()
        self.assertEqual(admin_response.status_code, 200)
        self.assertRegex(admin_content, r'<style nonce="[^"]+">')
        self.assertRegex(admin_content, r'<script nonce="[^"]+">\s*const dashboardData')

        analytics_response = self.client.get('/api/admin/analytics/', HTTP_ACCEPT='text/html')
        analytics_content = analytics_response.content.decode()
        self.assertEqual(analytics_response.status_code, 200)
        self.assertRegex(analytics_content, r'<script nonce="[^"]+">\s*const data')
        self.assertContains(analytics_response, 'createElementNS')
        self.assertNotContains(analytics_response, 'points.innerHTML')

    def test_unsafe_configured_navigation_url_falls_back_to_safe_url(self):
        settings = SystemSetting.get_instance()
        settings.ui_buttons = {
            **SystemSetting.DEFAULT_UI_BUTTONS,
            'home': {'label': 'Home', 'url': 'javascript:alert(1)'},
        }
        settings.save()

        response = self.client.get('/')

        self.assertEqual(response.status_code, 200)
        self.assertNotContains(response, 'href="javascript:')
        self.assertContains(response, 'href="/"')

    def test_unsafe_stored_rich_text_is_sanitized_before_render(self):
        article = Article.objects.create(
            title='Unsafe stored article',
            content='Safe placeholder',
            category=self.category,
            status=Article.STATUS_PUBLISHED,
        )
        Article.objects.filter(pk=article.pk).update(
            content='<p>Safe content</p><img src="x" onerror="alert(1)"><script>alert(1)</script>',
        )
        SystemSetting.get_instance()
        SystemSetting.objects.filter(pk=1).update(
            about_content='<p>Safe policy</p><img src="x" onerror="alert(1)">',
        )

        response = self.client.get(f'/article/{article.slug}/')

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, '<p>Safe content</p>')
        self.assertContains(response, '<p>Safe policy</p>')
        self.assertNotContains(response, 'onerror=')
        self.assertNotContains(response, '<script>alert(1)</script>')


class EndpointRateLimitMiddlewareTests(TestCase):
    def setUp(self):
        cache.clear()
        self.forwarded_requests = 0
        self.middleware = EndpointRateLimitMiddleware(self._get_response)
        self.request_factory = RequestFactory()

    def _get_response(self, request):
        self.forwarded_requests += 1
        return HttpResponse(status=204)

    @override_settings(APPLICATION_RATE_LIMITS={'admin_login': {'limit': 1, 'period': 60}})
    def test_admin_login_returns_429_with_retry_after(self):
        first_response = self.middleware(self.request_factory.post(admin_path('login/')))
        limited_response = self.middleware(self.request_factory.post(admin_path('login/')))

        self.assertEqual(first_response.status_code, 204)
        self.assertEqual(limited_response.status_code, 429)
        self.assertIn('Retry-After', limited_response)
        self.assertEqual(self.forwarded_requests, 1)

    @override_settings(APPLICATION_RATE_LIMITS={'admin_login': {'limit': 1, 'period': 60}})
    def test_mobile_admin_login_limit_does_not_throttle_user_login_or_browsing(self):
        first_response = self.middleware(
            self.request_factory.post('/api/admin/login/'),
        )
        limited_response = self.middleware(
            self.request_factory.post('/api/admin/login/'),
        )
        ordinary_login = self.middleware(self.request_factory.post('/api/login/'))
        public_articles = self.middleware(self.request_factory.get('/api/articles/'))

        self.assertEqual(first_response.status_code, 204)
        self.assertEqual(limited_response.status_code, 429)
        self.assertEqual(ordinary_login.status_code, 204)
        self.assertEqual(public_articles.status_code, 204)
        self.assertEqual(self.forwarded_requests, 3)

    @override_settings(APPLICATION_RATE_LIMITS={'web_search': {'limit': 1, 'period': 60}})
    def test_search_returns_429_after_configured_limit(self):
        first_response = self.middleware(self.request_factory.get('/?search=security'))
        limited_response = self.middleware(self.request_factory.get('/?search=security'))

        self.assertEqual(first_response.status_code, 204)
        self.assertEqual(limited_response.status_code, 429)
        self.assertEqual(self.forwarded_requests, 1)

    @override_settings(APPLICATION_RATE_LIMITS={'public_home': {'limit': 1, 'period': 60}})
    def test_homepage_returns_429_after_configured_limit(self):
        first_response = self.middleware(self.request_factory.get('/'))
        limited_response = self.middleware(self.request_factory.get('/'))

        self.assertEqual(first_response.status_code, 204)
        self.assertEqual(limited_response.status_code, 429)
        self.assertEqual(self.forwarded_requests, 1)

    @override_settings(
        REST_FRAMEWORK={'NUM_PROXIES': 2},
        APPLICATION_RATE_LIMITS={'public_home': {'limit': 1, 'period': 60}},
    )
    def test_forwarded_clients_have_separate_rate_limit_buckets(self):
        first_client = self.request_factory.get(
            '/', HTTP_X_FORWARDED_FOR='198.51.100.1, 10.0.0.1', REMOTE_ADDR='10.0.0.2',
        )
        second_client = self.request_factory.get(
            '/', HTTP_X_FORWARDED_FOR='198.51.100.2, 10.0.0.1', REMOTE_ADDR='10.0.0.2',
        )
        repeated_client = self.request_factory.get(
            '/', HTTP_X_FORWARDED_FOR='198.51.100.1, 10.0.0.1', REMOTE_ADDR='10.0.0.2',
        )

        self.assertEqual(self.middleware(first_client).status_code, 204)
        self.assertEqual(self.middleware(second_client).status_code, 204)
        self.assertEqual(self.middleware(repeated_client).status_code, 429)

    @override_settings(APPLICATION_RATE_LIMITS={'article_notification': {'limit': 1, 'period': 60}})
    def test_api_rate_limit_response_is_json(self):
        self.middleware(self.request_factory.get('/api/article-notifications/1/'))
        limited_response = self.middleware(self.request_factory.get('/api/article-notifications/1/'))

        self.assertEqual(limited_response.status_code, 429)
        self.assertEqual(
            json.loads(limited_response.content)['detail'],
            'Too many requests. Please try again later.',
        )


class LoginLockoutTests(TestCase):
    def setUp(self):
        cache.clear()
        self.client_ip = '198.51.100.91'
        self.user = CustomUser.objects.create_user(
            username='lockout-user',
            password='StrongSecureExample2026!',
            role=CustomUser.ROLE_SUBSCRIBER,
        )

    def _record_failed_login(self, path):
        request = RequestFactory().post(path, REMOTE_ADDR=self.client_ip)
        user_login_failed.send(
            sender='login-lockout-test',
            credentials={'username': self.user.username},
            request=request,
        )

    def test_five_failed_attempts_temporarily_block_both_login_endpoints(self):
        self.client.defaults['REMOTE_ADDR'] = self.client_ip
        failed_paths = ('/api/login/', admin_path('login/')) * 2 + ('/api/login/',)
        for path in failed_paths:
            credentials = {'username': self.user.username, 'password': 'incorrect'}
            if path.startswith('/api/'):
                response = self.client.post(path, credentials, content_type='application/json')
            else:
                response = self.client.post(path, credentials)
            self.assertEqual(response.status_code, 400 if path.startswith('/api/') else 200)

        failure_key, _ = login_failure_cache_keys(self.client_ip)
        self.assertEqual(cache.get(failure_key), 5)
        api_response = self.client.post(
            '/api/login/',
            {'username': self.user.username, 'password': 'incorrect'},
            content_type='application/json',
        )
        admin_response = self.client.post(
            admin_path('login/'),
            {'username': self.user.username, 'password': 'incorrect'},
        )

        self.assertEqual(api_response.status_code, 429)
        self.assertEqual(admin_response.status_code, 429)
        self.assertEqual(api_response['Retry-After'], '900')

    def test_successful_api_login_resets_failure_streak(self):
        for _ in range(4):
            self._record_failed_login('/api/login/')
        failure_key, block_key = login_failure_cache_keys(self.client_ip)
        self.assertEqual(cache.get(failure_key), 4)
        self.client.defaults['REMOTE_ADDR'] = self.client_ip

        response = self.client.post(
            '/api/login/',
            {'username': self.user.username, 'password': 'StrongSecureExample2026!'},
            content_type='application/json',
        )

        self.assertEqual(response.status_code, 200)
        self.assertIsNone(cache.get(failure_key))
        self.assertIsNone(cache.get(block_key))

    def test_admin_login_lockout_is_separate_from_user_login_and_browsing(self):
        self.client.defaults['REMOTE_ADDR'] = self.client_ip
        for _ in range(5):
            response = self.client.post(
                '/api/admin/login/',
                {'username': self.user.username, 'password': 'incorrect'},
                content_type='application/json',
            )
            self.assertEqual(response.status_code, 401)
            self.assertEqual(response.json(), {'detail': 'Invalid credentials.'})

        blocked_admin = self.client.post(
            '/api/admin/login/',
            {'username': self.user.username, 'password': 'incorrect'},
            content_type='application/json',
        )
        self.assertEqual(blocked_admin.status_code, 429)

        ordinary_login = self.client.post(
            '/api/login/',
            {'username': self.user.username, 'password': 'StrongSecureExample2026!'},
            content_type='application/json',
        )
        public_articles = self.client.get('/api/articles/')

        self.assertEqual(ordinary_login.status_code, 200)
        self.assertEqual(public_articles.status_code, 200)

    @override_settings(REST_FRAMEWORK={'NUM_PROXIES': 2})
    def test_forwarded_clients_have_separate_login_failure_buckets(self):
        first_request = RequestFactory().post(
            '/api/login/',
            HTTP_X_FORWARDED_FOR='198.51.100.1, 10.0.0.1',
            REMOTE_ADDR='10.0.0.2',
        )
        second_request = RequestFactory().post(
            '/api/login/',
            HTTP_X_FORWARDED_FOR='198.51.100.2, 10.0.0.1',
            REMOTE_ADDR='10.0.0.2',
        )

        user_login_failed.send(sender='login-lockout-test', credentials={}, request=first_request)
        user_login_failed.send(sender='login-lockout-test', credentials={}, request=second_request)

        first_failure_key, _ = login_failure_cache_keys('198.51.100.1')
        second_failure_key, _ = login_failure_cache_keys('198.51.100.2')
        self.assertEqual(cache.get(first_failure_key), 1)
        self.assertEqual(cache.get(second_failure_key), 1)


class UserRoleAccessControlTests(TestCase):
    def setUp(self):
        self.category = Category.objects.create(name='World News')
        self.superadmin = CustomUser.objects.create_user(
            username='superadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.editor = CustomUser.objects.create_user(
            username='editor',
            password='secret123',
            role=CustomUser.ROLE_EDITOR,
        )
        self.author = CustomUser.objects.create_user(
            username='author',
            password='secret123',
            role=CustomUser.ROLE_AUTHOR,
        )
        self.subscriber = CustomUser.objects.create_user(
            username='subscriber',
            password='secret123',
            role=CustomUser.ROLE_SUBSCRIBER,
        )

    def test_role_flags_are_correct(self):
        self.assertTrue(self.superadmin.is_superadmin)
        self.assertTrue(self.editor.is_editor)
        self.assertTrue(self.author.is_author)
        self.assertTrue(self.subscriber.is_subscriber)

    def test_author_can_manage_only_own_article(self):
        article = Article.objects.create(
            title='My Draft Article',
            summary='Summary',
            content='Body content',
            category=self.category,
            author=self.author,
            status=Article.STATUS_DRAFT,
        )

        self.assertTrue(self.author.can_manage_article(article))
        self.assertTrue(self.superadmin.can_manage_article(article))
        self.assertTrue(self.editor.can_manage_article(article))
        self.assertFalse(self.subscriber.can_manage_article(article))

    def test_superadmin_and_editor_can_manage_any_article(self):
        article = Article.objects.create(
            title='Another Article',
            summary='Summary',
            content='Body content',
            category=self.category,
            author=self.author,
            status=Article.STATUS_UNDER_REVIEW,
        )

        self.assertTrue(self.superadmin.can_manage_article(article))
        self.assertTrue(self.editor.can_manage_article(article))
        self.assertFalse(self.subscriber.can_manage_article(article))

    def test_staff_roles_have_admin_module_access(self):
        self.assertTrue(self.superadmin.has_module_perms('news'))
        self.assertTrue(self.editor.has_module_perms('news'))
        self.assertTrue(self.author.has_module_perms('news'))
        self.assertFalse(self.subscriber.has_module_perms('news'))

    def test_role_based_permissions_are_restricted_to_their_scope(self):
        self.assertTrue(self.superadmin.has_perm('news.change_article'))
        self.assertTrue(self.superadmin.has_perm('news.delete_article'))

        self.assertTrue(self.editor.has_perm('news.change_article'))
        self.assertTrue(self.editor.has_perm('news.view_article'))
        self.assertTrue(self.editor.has_perm('news.change_comment'))
        self.assertTrue(self.editor.has_perm('news.change_userreport'))
        self.assertTrue(self.editor.has_perm('news.view_pushnotification'))
        self.assertTrue(self.editor.has_perm('news.add_pushnotification'))
        self.assertTrue(self.editor.has_perm('news.change_pushnotification'))
        self.assertFalse(self.editor.has_perm('auth.delete_user'))

        self.assertTrue(self.author.has_perm('news.add_article'))
        self.assertTrue(self.author.has_perm('news.change_article'))
        self.assertFalse(self.author.has_perm('news.delete_article'))
        self.assertFalse(self.author.has_perm('news.change_comment'))
        self.assertFalse(self.subscriber.has_perm('news.change_article'))

    def test_admin_can_keep_manually_assigned_user_permission(self):
        permission = Permission.objects.get(codename='delete_article')
        self.editor.user_permissions.add(permission)
        self.editor.save()
        self.editor.refresh_from_db()

        self.assertTrue(self.editor.has_perm('news.delete_article'))

    def test_role_demotion_revokes_permissions_granted_by_previous_role(self):
        self.assertTrue(self.superadmin.has_perm('auth.delete_user'))

        self.superadmin.role = CustomUser.ROLE_EDITOR
        self.superadmin.is_superuser = False
        self.superadmin.save()
        self.superadmin.refresh_from_db()

        self.assertTrue(self.superadmin.has_perm('news.change_article'))
        self.assertFalse(self.superadmin.has_perm('auth.delete_user'))


class EngagementModerationTests(TestCase):
    def setUp(self):
        self.category = Category.objects.create(name='Tech')
        self.article = Article.objects.create(
            title='Featured Story',
            summary='Summary',
            content='Body text',
            category=self.category,
            status=Article.STATUS_PUBLISHED,
        )
        self.editor = CustomUser.objects.create_user(
            username='moderator',
            password='secret123',
            role=CustomUser.ROLE_EDITOR,
        )
        self.user = CustomUser.objects.create_user(
            username='reader',
            password='secret123',
            role=CustomUser.ROLE_SUBSCRIBER,
        )

    def test_comment_thread_and_status_lifecycle_are_supported(self):
        parent = Comment.objects.create(
            article=self.article,
            user=self.user,
            content='Original comment',
            status=Comment.STATUS_PENDING,
        )
        reply = Comment.objects.create(
            article=self.article,
            user=self.user,
            parent=parent,
            content='Reply to the original comment',
            status=Comment.STATUS_APPROVED,
        )

        self.assertIsNotNone(parent)
        self.assertEqual(reply.parent_id, parent.id)
        self.assertEqual(parent.replies.count(), 1)
        self.assertEqual(parent.status, Comment.STATUS_PENDING)
        self.assertEqual(reply.status, Comment.STATUS_APPROVED)

    def test_like_bookmark_and_report_tracking_model_is_available(self):
        ArticleLike.objects.create(article=self.article, user=self.user)
        ArticleBookmark.objects.create(article=self.article, user=self.user)

        report = UserReport.objects.create(
            reporter=self.user,
            article=self.article,
            reason='Inappropriate article content',
            status=UserReport.STATUS_PENDING,
        )

        self.assertEqual(self.article.likes.count(), 1)
        self.assertEqual(self.article.bookmarks.count(), 1)
        self.assertEqual(report.status, UserReport.STATUS_PENDING)
        self.assertEqual(report.article_id, self.article.id)


class AuditLogAdminTests(TestCase):
    def test_admin_article_creation_is_logged_with_user_and_ip(self):
        admin_user = CustomUser.objects.create_user(
            username='auditadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        category = Category.objects.create(name='Environment')
        request = RequestFactory().post(admin_path('news/article/add/'))
        request.user = admin_user
        request.META['REMOTE_ADDR'] = '127.0.0.1'
        request.META['HTTP_USER_AGENT'] = 'AuditTestAgent'

        article = Article(
            title='Audit logged article',
            slug='audit-logged-article',
            summary='Summary',
            content='Body content',
            category=category,
            status=Article.STATUS_DRAFT,
            author=admin_user,
            views_count=0,
            read_time_minutes=3,
        )

        admin_model = admin.site._registry[Article]
        admin_model.save_model(request, article, admin_model.form(), False)

        self.assertTrue(Article.objects.filter(title='Audit logged article').exists())
        audit_log = AuditLog.objects.get(model_name='article', action='create')
        self.assertTrue(AuditLog.objects.filter(model_name='article', ip_address='127.0.0.1').exists())
        self.assertEqual(audit_log.user_agent, '')
        self.assertNotIn('Body content', json.dumps({
            'object_repr': audit_log.object_repr,
            'changes': audit_log.changes,
            'user_agent': audit_log.user_agent,
        }))

    def test_audit_log_api_is_restricted_to_active_superadmins(self):
        superadmin = CustomUser.objects.create_user(
            username='audit-superadmin',
            password='strong-test-password',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        editor = CustomUser.objects.create_user(
            username='audit-editor',
            password='strong-test-password',
            role=CustomUser.ROLE_EDITOR,
        )
        AuditLog.objects.create(
            user=superadmin,
            action='update',
            model_name='article',
            object_repr='Public title',
            changes={'changed_fields': ['title']},
            ip_address='192.0.2.10',
            user_agent='historical-agent',
        )
        editor_client = Client()
        superadmin_client = Client()
        editor_client.force_login(editor)
        superadmin_client.force_login(superadmin)

        self.assertEqual(editor_client.get('/api/audit-logs/').status_code, 403)
        response = superadmin_client.get('/api/audit-logs/')
        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(response.json()['results']), 1)

    def test_admin_article_update_logs_changed_field_names(self):
        admin_user = CustomUser.objects.create_user(
            username='auditupdateadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        category = Category.objects.create(name='Environment')
        article = Article.objects.create(
            title='Original title',
            content='Body content',
            category=category,
            status=Article.STATUS_DRAFT,
        )
        request = RequestFactory().post(admin_path(f'news/article/{article.pk}/change/'))
        request.user = admin_user
        request.META['REMOTE_ADDR'] = '127.0.0.1'
        request.META['HTTP_USER_AGENT'] = 'AuditUpdateTestAgent'

        form = admin.site._registry[Article].form({'title': 'Updated title', 'content': article.content, 'category': category.pk, 'status': article.status}, instance=article)
        article.title = 'Updated title'
        admin_model = admin.site._registry[Article]
        admin_model.save_model(request, article, form, True)

        audit_log = AuditLog.objects.filter(model_name='article', action='update').latest('created_at')
        self.assertIn('title', audit_log.changes['changed_fields'])


class HomepageRouteTests(TestCase):
    def test_root_url_serves_homepage_without_redirecting_to_admin(self):
        response = self.client.get('/')
        self.assertEqual(response.status_code, 200)
        self.assertTemplateUsed(response, 'home.html')

    def test_home_alias_route_serves_homepage_without_redirecting_to_admin(self):
        response = self.client.get('/home/')
        self.assertEqual(response.status_code, 200)
        self.assertTemplateUsed(response, 'home.html')

    def test_articles_have_clickable_links_to_read_full_story(self):
        category = Category.objects.create(name='Technology')
        article = Article.objects.create(
            title='AI Startup Funding Surges',
            summary='A short summary for the homepage.',
            content='The full article body is here for reading.',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )

        response = self.client.get('/')

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, f'href="/article/{article.slug}/"')

    def test_homepage_lists_published_articles_by_publish_time(self):
        category = Category.objects.create(name='Technology')
        older = Article.objects.create(
            title='Older story',
            content='Older content',
            category=category,
            status=Article.STATUS_PUBLISHED,
            published_at=timezone.now() - timezone.timedelta(days=2),
        )
        newer = Article.objects.create(
            title='Newer story',
            content='Newer content',
            category=category,
            status=Article.STATUS_PUBLISHED,
            published_at=timezone.now() - timezone.timedelta(days=1),
        )

        response = self.client.get('/')

        self.assertEqual(response.status_code, 200)
        self.assertLess(response.content.decode().find(newer.title), response.content.decode().find(older.title))

    def test_homepage_article_summary_hides_rich_text_markup(self):
        category = Category.objects.create(name='Technology')
        article = Article.objects.create(
            title='Readable card summary',
            summary='<p><strong>Important update</strong></p>',
            content='Article content',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )
        Article.objects.create(
            title='Featured lead story',
            content='Featured content',
            category=category,
            status=Article.STATUS_PUBLISHED,
            is_featured=True,
        )

        response = self.client.get('/')

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'Important update')
        self.assertNotContains(response, '&lt;p&gt;')
        self.assertNotContains(response, '&lt;strong&gt;')

    def test_api_lists_articles_by_publish_time(self):
        category = Category.objects.create(name='Technology')
        Article.objects.create(
            title='Older API story',
            content='Older content',
            category=category,
            status=Article.STATUS_PUBLISHED,
            published_at=timezone.now() - timezone.timedelta(days=2),
        )
        newer = Article.objects.create(
            title='Newer API story',
            content='Newer content',
            category=category,
            status=Article.STATUS_PUBLISHED,
            published_at=timezone.now() - timezone.timedelta(days=1),
        )

        response = self.client.get('/api/articles/')

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()[0]['id'], newer.id)

    def test_public_article_api_excludes_drafts(self):
        category = Category.objects.create(name='Public feed')
        published = Article.objects.create(
            title='Published story',
            content='Public content',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )
        Article.objects.create(
            title='Private draft',
            content='Admin-only draft',
            category=category,
            status=Article.STATUS_DRAFT,
        )

        response = self.client.get('/api/v1/articles/')

        self.assertEqual(response.status_code, 200)
        self.assertEqual([item['id'] for item in response.json()], [published.id])

    def test_policy_content_is_available_from_settings(self):
        settings = SystemSetting.get_instance()
        settings.about_content = '<h1>About us</h1>'
        settings.contact_content = '<p>Contact us</p>'
        settings.terms_content = '<p>Terms and Conditions</p>'
        settings.privacy_policy_content = '<p>Privacy Policy</p>'
        settings.save()

        response = self.client.get('/')
        self.assertEqual(response.status_code, 200)

        html = response.content.decode()
        self.assertIn('About us', html)
        self.assertIn('Contact us', html)
        self.assertIn('Terms and Conditions', html)
        self.assertIn('Privacy Policy', html)


class PolicyContentAPITests(TestCase):
    def test_system_settings_expose_policy_content_text_in_api_response(self):
        settings = SystemSetting.get_instance()
        settings.about_content = '<h1>About us</h1><p>We publish daily news.</p>'
        settings.contact_content = '<p>Email us at hello@example.com</p>'
        settings.terms_content = '<h2>Terms</h2><p>Use this app responsibly.</p>'
        settings.privacy_policy_content = '<h2>Privacy</h2><p>We protect your data.</p>'
        settings.save()

        payload = SystemSettingSerializer(settings).data

        self.assertIn('about_content', payload)
        self.assertIn('contact_content', payload)
        self.assertIn('terms_content', payload)
        self.assertIn('privacy_policy_content', payload)
        self.assertNotIn('about_url', payload)
        self.assertNotIn('contact_url', payload)
        self.assertIn('About us', payload['about_content'])
        self.assertIn('hello@example.com', payload['contact_content'])


class AdminLoginPageTests(TestCase):
    def test_admin_urls_keep_the_original_reverse_and_expose_custom_alias(self):
        self.assertEqual(reverse('admin:index'), '/admin/')
        self.assertEqual(reverse('custom_admin:index'), admin_path())

    def test_admin_login_page_loads_without_recursion(self):
        response = self.client.get(admin_path('login/'))
        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'name="username"')
        self.assertContains(response, 'name="password"')
        self.assertContains(response, 'Log in')

    def test_legacy_admin_login_url_remains_available(self):
        response = self.client.get('/admin/login/')

        self.assertEqual(response.status_code, 200)

    def test_legacy_admin_index_remains_available(self):
        admin_user = CustomUser.objects.create_user(
            username='legacy-route-admin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get('/admin/')

        self.assertEqual(response.status_code, 200)

    @override_settings(MEDIA_ROOT=Path(tempfile.gettempdir()) / 'ven-app-test-media')
    def test_admin_login_page_displays_app_logo_and_name(self):
        settings_obj = SystemSetting.get_instance()
        settings_obj.app_name = 'VEN APP'
        settings_obj.logo = valid_png_upload('logo.png')
        settings_obj.save()

        response = self.client.get(admin_path('login/'))

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'VEN APP')
        self.assertContains(response, '/media/branding/')
        self.assertContains(response, 'logo')

    @override_settings(MEDIA_ROOT=Path(tempfile.gettempdir()) / 'ven-app-test-media')
    def test_system_setting_logo_save_and_clear_actions_work(self):
        admin_user = CustomUser.objects.create_user(
            username='logoadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        settings_obj = SystemSetting.get_instance()
        settings_obj.app_name = 'Old Brand'
        settings_obj.logo = None
        settings_obj.save()

        app_name_response = self.client.post(
            admin_path('news/systemsetting/1/change/'),
            {
                'app_name': 'Updated Brand',
                '_save_app_name': 'Save app name',
            },
            follow=False,
        )

        self.assertIn(app_name_response.status_code, (200, 302))
        settings_obj.refresh_from_db()
        self.assertEqual(settings_obj.app_name, 'Updated Brand')

        first_logo = valid_png_upload('new-logo.png')
        logo_response = self.client.post(
            admin_path('news/systemsetting/1/change/'),
            {
                'app_name': 'Updated Brand',
                'logo': first_logo,
                '_save_logo': 'Save logo',
            },
            follow=False,
        )

        self.assertIn(logo_response.status_code, (200, 302))
        settings_obj.refresh_from_db()
        self.assertTrue(settings_obj.logo and 'new-logo' in settings_obj.logo.name)

        clear_response = self.client.post(
            admin_path('news/systemsetting/1/change/'),
            {
                'app_name': 'Updated Brand',
                'logo-clear': 'on',
                '_save_logo': 'Save logo',
            },
            follow=False,
        )

        self.assertIn(clear_response.status_code, (200, 302))
        settings_obj.refresh_from_db()
        self.assertFalse(bool(settings_obj.logo))


class ArticleSearchTests(TestCase):
    def setUp(self):
        category = Category.objects.create(name='Technology')
        self.article = Article.objects.create(
            title='Searchable Product Name',
            content='Article body',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )

    def test_home_search_matches_article_name(self):
        response = self.client.get('/', {'search': 'Product Name'})

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, self.article.title)

    def test_api_search_matches_article_slug_and_numeric_code(self):
        for search_value in (self.article.slug, str(self.article.pk)):
            response = self.client.get('/api/articles/', {'search': search_value})

            self.assertEqual(response.status_code, 200)
            payload = response.json()
            self.assertEqual(len(payload), 1)
            self.assertEqual(payload[0]['id'], self.article.pk)

    def test_api_returns_article_author_display_name_when_available(self):
        author = CustomUser.objects.create_user(
            username='article-reporter',
            password='strong-test-password',
        )
        self.article.author = author
        self.article.publisher = 'VEN News'
        self.article.save(update_fields=('author', 'publisher'))

        response = self.client.get(
            '/api/articles/',
            {'search': str(self.article.pk)},
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()[0]['author_name'], author.username)
        self.assertEqual(response.json()[0]['publisher'], 'VEN News')

    def test_public_article_pages_show_article_notification_bells(self):
        home_response = self.client.get('/')
        detail_response = self.client.get(f'/article/{self.article.slug}/')

        self.assertContains(home_response, f'data-article-id="{self.article.pk}"')
        self.assertContains(home_response, 'class="notification-bell"')
        self.assertContains(detail_response, f'data-article-id="{self.article.pk}"')
        self.assertContains(detail_response, 'class="notification-bell"')

    def test_article_notification_status_is_connected_by_article_id(self):
        notification = PushNotification.objects.get(article_id=self.article.pk)
        notification.is_sent = True
        notification.sent_at = timezone.now()
        notification.save(update_fields=('is_sent', 'sent_at'))

        response = self.client.get(f'/api/article-notifications/{self.article.pk}/')

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()['article_id'], self.article.pk)
        self.assertTrue(response.json()['is_sent'])

    def test_article_notification_status_hides_unpublished_articles(self):
        self.article.status = Article.STATUS_DRAFT
        self.article.save(update_fields=('status',))

        response = self.client.get(f'/api/article-notifications/{self.article.pk}/')

        self.assertEqual(response.status_code, 404)


class AdminRichTextEditorTests(TestCase):
    def test_shared_admin_base_loads_editor_assets(self):
        admin_user = CustomUser.objects.create_user(
            username='globaleditoradmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get(admin_path())

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'tinymce@7/tinymce.min.js')
        self.assertContains(response, 'news/admin_rich_text_editor.js?v=3')

    def test_admin_editor_script_is_served_as_javascript(self):
        response = self.client.get('/static/news/admin_rich_text_editor.js?v=3')
        content = b''.join(response.streaming_content)

        self.assertEqual(response.status_code, 200)
        self.assertIn('javascript', response.headers.get('Content-Type', ''))
        self.assertIn(b'tinymce.init', content)

    def test_all_rich_text_admin_forms_use_the_shared_editor_widget(self):
        form_fields = (
            (SystemSettingAdminForm, 'maintenance_message'),
            (SystemSettingAdminForm, 'about_content'),
            (ArticleAdminForm, 'content'),
            (ArticleAdminForm, 'summary'),
            (FeedbackAdminForm, 'message'),
            (CommentAdminForm, 'content'),
            (UserReportAdminForm, 'reason'),
            (PushNotificationAdminForm, 'body'),
            (NewsletterBroadcastAdminForm, 'content'),
        )

        for form_class, field_name in form_fields:
            with self.subTest(form=form_class.__name__, field=field_name):
                field = form_class().fields[field_name]
                self.assertIn('rich-text-editor', field.widget.attrs.get('class', ''))

    def test_rich_text_admin_form_sanitizes_submitted_html(self):
        form = FeedbackAdminForm(data={
            'category': 'bug',
            'message': '<p>Safe message</p><script>alert(1)</script>',
            'message_text_size': 16,
        })

        self.assertTrue(form.is_valid(), form.errors)
        self.assertEqual(form.cleaned_data['message'], '<p>Safe message</p>alert(1)')

    def test_article_admin_uses_rich_text_editor_for_writable_content_fields(self):
        admin_user = CustomUser.objects.create_user(
            username='richtextadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get(admin_path('news/article/add/'))

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'tinymce')
        self.assertContains(response, 'rich-text-editor')

    def test_article_admin_uses_builtin_editor_style_controls(self):
        admin_user = CustomUser.objects.create_user(
            username='articlestyleadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get(admin_path('news/article/add/'))

        self.assertEqual(response.status_code, 200)
        self.assertNotContains(response, 'name="content_text_size"')
        self.assertNotContains(response, 'name="content_text_color"')
        self.assertNotContains(response, 'name="content_background_color"')
        self.assertContains(response, 'admin_rich_text_editor.js')

    def test_article_detail_renders_rich_text_content_as_html(self):
        category = Category.objects.create(name='Technology')
        article = Article.objects.create(
            title='Formatted article',
            content='<p><strong>Important update</strong></p>',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )

        response = self.client.get(f'/article/{article.slug}/')

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, '<p><strong>Important update</strong></p>', html=False)
        self.assertNotContains(response, '&lt;p&gt;')

    def test_created_article_gets_article_linked_notification(self):
        category = Category.objects.create(name='Notifications')
        article = Article.objects.create(
            title='Notify readers',
            summary='Short update',
            content='Full article body',
            category=category,
        )

        notification = PushNotification.objects.get(article_id=article.pk)

        self.assertEqual(notification.target_type, PushNotification.TARGET_ARTICLE)
        self.assertEqual(notification.title, article.title)
        self.assertEqual(notification.body, article.summary)
        self.assertFalse(notification.is_sent)

    def test_article_admin_action_does_not_fake_notification_delivery(self):
        admin_user = CustomUser.objects.create_user(
            username='notificationadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        category = Category.objects.create(name='Send Notifications')
        article = Article.objects.create(
            title='Send this update',
            content='Notification body',
            category=category,
        )
        notification = PushNotification.objects.get(article_id=article.pk)
        request = RequestFactory().post(admin_path('news/article/'))
        request.user = admin_user
        SessionMiddleware(lambda request: None).process_request(request)
        request._messages = FallbackStorage(request)

        ArticleAdmin(Article, admin.site).send_article_notifications(
            request,
            Article.objects.filter(pk=article.pk),
        )
        notification.refresh_from_db()

        self.assertFalse(notification.is_sent)
        self.assertIsNone(notification.sent_by_id)
        self.assertIsNone(notification.sent_at)
        self.assertEqual(notification.article_id, article.pk)
        self.assertIn(
            'no notifications were sent.',
            str(list(request._messages)[0]),
        )

    def test_push_notification_admin_action_does_not_fake_delivery(self):
        admin_user = CustomUser.objects.create_user(
            username='pushnotificationadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        notification = PushNotification.objects.create(
            title='Test announcement',
            body='Test body',
        )
        request = RequestFactory().post(admin_path('news/pushnotification/'))
        request.user = admin_user
        SessionMiddleware(lambda request: None).process_request(request)
        request._messages = FallbackStorage(request)

        PushNotificationAdmin(PushNotification, admin.site).send_selected_push_notifications(
            request,
            PushNotification.objects.filter(pk=notification.pk),
        )
        notification.refresh_from_db()

        self.assertFalse(notification.is_sent)
        self.assertIsNone(notification.sent_at)
        self.assertIn(
            'no notifications were sent.',
            str(list(request._messages)[0]),
        )

class FirebaseNotificationServiceTests(TestCase):
    def setUp(self):
        self.sender = CustomUser.objects.create_user(
            username='fcmsender',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.recipient = CustomUser.objects.create_user(
            username='fcmrecipient',
            password='secret123',
        )
        self.other_user = CustomUser.objects.create_user(
            username='fcmother',
            password='secret123',
        )

    @patch('news.firebase_notifications._firebase_app', return_value=object())
    @patch('news.firebase_notifications.messaging.send_each_for_multicast')
    def test_user_notification_only_sends_to_its_target_devices(
        self,
        send_each,
        _firebase_app,
    ):
        recipient_device = PushDevice.objects.create(
            user=self.recipient,
            token='recipient-fcm-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )
        PushDevice.objects.create(
            user=self.other_user,
            token='other-user-fcm-token',
            platform=PushDevice.PLATFORM_IOS,
        )
        notification = PushNotification.objects.create(
            title='Private update',
            body='Recipient-only content',
            target_type=PushNotification.TARGET_USER,
            target_user=self.recipient,
        )
        send_each.return_value = SimpleNamespace(
            responses=[SimpleNamespace(success=True, message_id='fcm-message-id')],
        )

        result = send_notification(notification, self.sender)

        sent_message = send_each.call_args.args[0]
        self.assertEqual(sent_message.tokens, [recipient_device.token])
        self.assertEqual(result, {'sent': 1, 'failed': 0})
        self.assertTrue(
            NotificationReceipt.objects.filter(
                notification=notification,
                user=self.recipient,
            ).exists(),
        )
        self.assertFalse(
            NotificationReceipt.objects.filter(
                notification=notification,
                user=self.other_user,
            ).exists(),
        )
        self.assertEqual(
            PushDelivery.objects.get(notification=notification).message_id,
            'fcm-message-id',
        )

    @patch('news.firebase_notifications._firebase_app', return_value=object())
    @patch('news.firebase_notifications.messaging.send_each_for_multicast')
    def test_disabled_notification_preferences_exclude_targeted_user(
        self,
        send_each,
        _firebase_app,
    ):
        device = PushDevice.objects.create(
            user=self.recipient,
            token='opted-out-device-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )
        NotificationPreference.objects.create(
            user=self.recipient,
            enabled=False,
        )
        notification = PushNotification.objects.create(
            title='Private update',
            body='Recipient-only content',
            target_type=PushNotification.TARGET_USER,
            target_user=self.recipient,
        )

        result = send_notification(notification, self.sender)

        self.assertEqual(result['error'], 'no_active_devices')
        send_each.assert_not_called()
        self.assertFalse(
            NotificationReceipt.objects.filter(
                notification=notification,
                user=self.recipient,
            ).exists(),
        )
        self.assertTrue(PushDevice.objects.filter(pk=device.pk, active=True).exists())

    @patch('news.firebase_notifications._firebase_app', return_value=object())
    @patch('news.firebase_notifications.messaging.send_each_for_multicast')
    def test_topic_delivery_excludes_users_who_disabled_notifications(
        self,
        send_each,
        _firebase_app,
    ):
        subscribed = PushDevice.objects.create(
            user=self.recipient,
            token='topic-subscribed-device-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )
        PushDevice.objects.create(
            user=self.other_user,
            token='topic-opted-out-device-token',
            platform=PushDevice.PLATFORM_IOS,
        )
        NotificationTopicSubscription.objects.create(
            user=self.recipient,
            topic='technology',
        )
        NotificationTopicSubscription.objects.create(
            user=self.other_user,
            topic='technology',
        )
        NotificationPreference.objects.create(
            user=self.other_user,
            enabled=False,
        )
        notification = PushNotification.objects.create(
            title='Technology update',
            body='Topic update',
            target_type=PushNotification.TARGET_TOPIC,
            topic='technology',
        )
        send_each.return_value = SimpleNamespace(
            responses=[SimpleNamespace(success=True, message_id='fcm-message-id')],
        )

        result = send_notification(notification, self.sender)

        self.assertEqual(result, {'sent': 1, 'failed': 0})
        self.assertEqual(send_each.call_args.args[0].tokens, [subscribed.token])

    @patch('news.firebase_notifications._firebase_app', return_value=object())
    @patch(
        'news.firebase_notifications.messaging.send_each_for_multicast',
        side_effect=FirebaseError('unavailable', 'provider unavailable'),
    )
    def test_provider_batch_failure_is_recorded_without_creating_inbox_receipt(
        self,
        _send_each,
        _firebase_app,
    ):
        PushDevice.objects.create(
            user=self.recipient,
            token='provider-failure-device-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )
        notification = PushNotification.objects.create(
            title='Announcement',
            body='Test body',
        )

        result = send_notification(notification, self.sender)

        self.assertEqual(result, {'sent': 0, 'failed': 1})
        notification.refresh_from_db()
        self.assertEqual(
            notification.delivery_status,
            PushNotification.DELIVERY_FAILED,
        )
        delivery = PushDelivery.objects.get(notification=notification)
        self.assertEqual(delivery.status, PushDelivery.STATUS_FAILED)
        self.assertEqual(
            delivery.error_message,
            'Firebase rejected the notification batch.',
        )
        self.assertFalse(
            NotificationReceipt.objects.filter(
                notification=notification,
                user=self.recipient,
            ).exists(),
        )

    @patch('news.firebase_notifications._firebase_app', return_value=object())
    @patch('news.firebase_notifications.messaging.send_each_for_multicast')
    def test_active_delivery_claim_prevents_duplicate_concurrent_send(
        self,
        send_each,
        _firebase_app,
    ):
        PushDevice.objects.create(
            user=self.recipient,
            token='single-delivery-device-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )
        notification = PushNotification.objects.create(
            title='Announcement',
            body='Test body',
        )
        nested_results = []

        def send_once(message, app):
            nested_results.append(send_notification(notification, self.sender))
            return SimpleNamespace(
                responses=[SimpleNamespace(success=True, message_id='fcm-message-id')],
            )

        send_each.side_effect = send_once

        result = send_notification(notification, self.sender)

        self.assertEqual(result, {'sent': 1, 'failed': 0})
        self.assertEqual(nested_results, [{'sent': 0, 'failed': 0, 'in_progress': True}])
        send_each.assert_called_once()

    @patch(
        'news.firebase_notifications._firebase_app',
        side_effect=FirebaseConfigurationError('not configured'),
    )
    def test_missing_server_credentials_fail_delivery_without_leaking_token(self, _firebase_app):
        device = PushDevice.objects.create(
            user=self.recipient,
            token='private-fcm-device-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )
        notification = PushNotification.objects.create(
            title='Announcement',
            body='Test body',
        )

        result = send_notification(notification, self.sender)

        notification.refresh_from_db()
        delivery = PushDelivery.objects.get(notification=notification)
        self.assertEqual(result['error'], 'firebase_not_configured')
        self.assertEqual(notification.delivery_status, PushNotification.DELIVERY_FAILED)
        self.assertFalse(notification.is_sent)
        self.assertEqual(delivery.error_code, 'firebase_not_configured')
        self.assertNotIn(device.token, delivery.error_message)
        self.assertTrue(PushDevice.objects.filter(pk=device.pk, active=True).exists())
        self.assertFalse(
            NotificationReceipt.objects.filter(
                notification=notification,
                user=self.recipient,
            ).exists(),
        )

    @patch('news.firebase_notifications._firebase_app', return_value=object())
    @patch('news.firebase_notifications.messaging.send_each_for_multicast')
    def test_unregistered_fcm_token_is_removed(self, send_each, _firebase_app):
        device = PushDevice.objects.create(
            user=self.recipient,
            token='expired-fcm-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )
        notification = PushNotification.objects.create(
            title='Announcement',
            body='Test body',
        )
        send_each.return_value = SimpleNamespace(
            responses=[
                SimpleNamespace(
                    success=False,
                    exception=messaging.UnregisteredError('unregistered'),
                ),
            ],
        )

        result = send_notification(notification, self.sender)

        self.assertEqual(result, {'sent': 0, 'failed': 1})
        self.assertFalse(PushDevice.objects.filter(pk=device.pk).exists())
        delivery = PushDelivery.objects.get(notification=notification)
        self.assertEqual(delivery.status, PushDelivery.STATUS_FAILED)
        self.assertIsNone(delivery.device_id)


class EnterpriseTaxonomyAPITests(TestCase):
    def setUp(self):
        self.superadmin = CustomUser.objects.create_user(
            username='taxonomyadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.parent_category = Category.objects.create(name='Business', slug='business')
        self.child_category = Category.objects.create(name='Finance', slug='finance', parent=self.parent_category)

    def test_category_hierarchy_is_exposed_by_the_api(self):
        response = self.client.get('/api/categories/')
        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertGreater(len(payload), 0)
        category = next(item for item in payload if item['id'] == self.parent_category.id)
        self.assertEqual(category['parent'], None)
        self.assertIn('children', category)

    def test_admin_can_create_category_and_tag_via_api(self):
        self.client.force_login(self.superadmin)

        post_category = self.client.post('/api/categories/', {'name': 'Sports', 'parent': self.parent_category.id}, content_type='application/json')
        self.assertEqual(post_category.status_code, 201, post_category.content)

        post_tag = self.client.post('/api/tags/', {'name': 'Breaking'}, content_type='application/json')
        self.assertEqual(post_tag.status_code, 201, post_tag.content)
        self.assertEqual(post_tag.json()['name'], 'Breaking')

    def test_admin_can_create_article_with_publisher_and_image_url(self):
        self.client.force_login(self.superadmin)

        response = self.client.post(
            '/api/articles/',
            {
                'title': 'Publisher compatible article',
                'slug': 'publisher-compatible-article',
                'content': '<p>Actual article text</p>',
                'category': self.parent_category.id,
                'status': Article.STATUS_PUBLISHED,
                'publisher': 'VEN News',
                'image_url': 'https://images.example.test/story.jpg',
            },
            content_type='application/json',
        )

        self.assertEqual(response.status_code, 201, response.content)
        self.assertEqual(response.json()['publisher'], 'VEN News')
        self.assertEqual(
            response.json()['image_url'],
            'https://images.example.test/story.jpg',
        )

    def test_admin_article_form_includes_enterprise_management_fields(self):
        self.client.force_login(self.superadmin)
        response = self.client.get(admin_path('news/article/add/'))
        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'name="status"')
        self.assertContains(response, 'name="is_featured"')
        self.assertContains(response, 'name="is_breaking"')
        self.assertContains(response, 'name="published_at_0"')
        self.assertContains(response, 'name="published_at_1"')
        self.assertContains(response, 'name="views_count"')
        self.assertContains(response, 'name="read_time_minutes"')
        self.assertContains(response, 'name="cover_image"')
        self.assertContains(response, 'name="publisher"')
        self.assertContains(response, 'name="video_url"')


class AdminMobileAPITests(TestCase):
    def setUp(self):
        cache.clear()
        self.superadmin = CustomUser.objects.create_user(
            username='mobile-superadmin',
            email='mobile-superadmin@example.test',
            password='strong-test-password',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.editor = CustomUser.objects.create_user(
            username='mobile-editor',
            email='mobile-editor@example.test',
            password='strong-test-password',
            role=CustomUser.ROLE_EDITOR,
        )
        self.author = CustomUser.objects.create_user(
            username='mobile-author',
            email='mobile-author@example.test',
            password='strong-test-password',
            role=CustomUser.ROLE_AUTHOR,
        )
        self.subscriber = CustomUser.objects.create_user(
            username='mobile-subscriber',
            email='mobile-subscriber@example.test',
            password='strong-test-password',
            role=CustomUser.ROLE_SUBSCRIBER,
        )

    def _login(self, username, password='strong-test-password'):
        return self.client.post(
            '/api/admin/login/',
            json.dumps({'username': username, 'password': password}),
            content_type='application/json',
        )

    def _get_admin_dashboard(self, token):
        return self.client.get(
            '/api/admin/dashboard/',
            HTTP_AUTHORIZATION=f'Token {token}',
        )

    def _create_admin_session(self, user, token='test-admin-session'):
        session = AdminMobileSession.objects.create(
            key_hash=hashlib.sha256(token.encode()).hexdigest(),
            user=user,
            expires_at=timezone.now() + ADMIN_MOBILE_SESSION_DURATION,
        )
        return token, session

    def test_superadmin_can_log_in_with_username_and_access_mobile_dashboard(self):
        ordinary_token = Token.objects.create(user=self.superadmin)
        response = self._login(self.superadmin.username)

        self.assertEqual(response.status_code, 200, response.content)
        self.assertEqual(response.json()['role'], CustomUser.ROLE_SUPERADMIN)
        self.assertEqual(response.json()['username'], self.superadmin.username)
        self.assertIn('expires_at', response.json())

        dashboard = self._get_admin_dashboard(response.json()['token'])
        self.assertEqual(dashboard.status_code, 200, dashboard.content)
        self.assertIn('total_articles', dashboard.json())
        self.assertTrue(Token.objects.filter(pk=ordinary_token.pk).exists())

    def test_editor_is_not_granted_mobile_admin_access(self):
        response = self._login(self.editor.email.upper())

        self.assertEqual(response.status_code, 401, response.content)
        self.assertEqual(response.json(), {'detail': 'Invalid credentials.'})
        self.assertFalse(
            AdminMobileSession.objects.filter(user=self.editor).exists(),
        )

    def test_invalid_credentials_are_rejected(self):
        response = self._login(self.superadmin.username, 'incorrect-password')
        unknown_user = self._login('unknown-account')

        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.json(), {'detail': 'Invalid credentials.'})
        self.assertEqual(unknown_user.status_code, response.status_code)
        self.assertEqual(unknown_user.json(), response.json())
        self.assertFalse(AdminMobileSession.objects.filter(user=self.superadmin).exists())

    def test_author_and_subscriber_credentials_do_not_grant_admin_access(self):
        for user in (self.author, self.subscriber):
            with self.subTest(role=user.role):
                response = self._login(user.username)

                self.assertEqual(response.status_code, 401)
                self.assertEqual(response.json(), {'detail': 'Invalid credentials.'})
                self.assertFalse(AdminMobileSession.objects.filter(user=user).exists())

    def test_direct_admin_dashboard_navigation_requires_authorized_token(self):
        self.assertEqual(self.client.get('/api/admin/dashboard/').status_code, 401)

        regular_token = Token.objects.create(user=self.superadmin)
        self.assertEqual(
            self._get_admin_dashboard(regular_token.key).status_code,
            401,
        )

        for user in (self.editor, self.author, self.subscriber):
            token, _ = self._create_admin_session(user)
            with self.subTest(role=user.role):
                self.assertEqual(self._get_admin_dashboard(token).status_code, 401)

    @patch('news.views._firebase_notifications_app')
    @patch('news.views.firestore.client')
    @patch('news.views.verify_firebase_id_token')
    def test_firebase_dashboard_returns_metrics_for_verified_superadmin(
        self,
        verify_id_token,
        firestore_client,
        firebase_app,
    ):
        verify_id_token.return_value = {
            'uid': 'firebase-superadmin-uid',
            'email_verified': True,
            'role': 'superadmin',
        }
        firestore_client.return_value.collection.return_value.document.return_value.get.return_value = (
            SimpleNamespace(
                exists=True,
                to_dict=lambda: {'role': 'superadmin'},
            )
        )

        response = self.client.get(
            '/api/v1/admin/firebase-dashboard/',
            HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
        )

        self.assertEqual(response.status_code, 200, response.content)
        self.assertEqual(response.json()['total_articles'], Article.objects.count())
        for field in (
            'total_articles',
            'daily_views',
            'published_articles',
            'draft_articles',
            'pending_moderations',
            'active_users',
            'new_users_today',
            'notifications_sent',
            'feedback_received',
        ):
            self.assertIn(field, response.json())
        self.assertIsInstance(response.json()['top_categories'], list)
        verify_id_token.assert_called_once_with('test-firebase-id-token')

    @patch('news.views._firebase_notifications_app')
    @patch('news.views.firestore.client')
    @patch('news.views.verify_firebase_id_token')
    def test_admin_content_collection_reads_are_superadmin_protected(
        self,
        verify_id_token,
        firestore_client,
        firebase_app,
    ):
        verify_id_token.return_value = {
            'uid': 'firebase-superadmin-uid',
            'email_verified': True,
            'role': 'superadmin',
        }
        firestore_client.return_value.collection.return_value.document.return_value.get.return_value = (
            SimpleNamespace(
                exists=True,
                to_dict=lambda: {'role': 'superadmin'},
            )
        )
        category = Category.objects.create(name='Admin API category')
        article = Article.objects.create(
            title='Admin API draft',
            slug='admin-api-draft',
            content='Draft content remains visible to authorized editors.',
            category=category,
            status=Article.STATUS_DRAFT,
        )

        unauthenticated = self.client.get('/api/v1/admin/categories/')
        self.assertEqual(unauthenticated.status_code, 401)

        headers = {'HTTP_AUTHORIZATION': 'Bearer test-firebase-id-token'}
        categories_response = self.client.get(
            '/api/v1/admin/categories/',
            **headers,
        )
        articles_response = self.client.get(
            '/api/v1/admin/firebase-articles/',
            **headers,
        )

        self.assertEqual(categories_response.status_code, 200)
        self.assertEqual(
            [item['id'] for item in categories_response.json()],
            [category.id],
        )
        self.assertEqual(articles_response.status_code, 200)
        self.assertEqual(
            [item['slug'] for item in articles_response.json()],
            [article.slug],
        )

    def test_feedback_and_notification_contracts_require_firebase_superadmin(self):
        open_feedback = Feedback.objects.create(
            name='Reader',
            email='reader@example.test',
            category=Feedback.CATEGORY_SUGGESTION,
            message='Add a category filter.',
        )
        Feedback.objects.create(
            name='Other reader',
            category=Feedback.CATEGORY_QUESTION,
            message='A previously reviewed item.',
            status=Feedback.STATUS_REVIEWED,
        )
        claims = {
            'uid': 'firebase-superadmin-uid',
            'email_verified': True,
            'role': 'superadmin',
        }

        with (
            patch('news.views.verify_firebase_id_token', return_value=claims),
            patch('news.views._firebase_notifications_app', return_value=object()),
            patch('news.views.firestore.client') as firestore_client,
            patch(
                'news.views.send_firebase_topic_notification',
                return_value='mock-message-id',
            ) as send_notification,
        ):
            firestore_client.return_value.collection.return_value.document.return_value.get.return_value = (
                SimpleNamespace(
                    exists=True,
                    to_dict=lambda: {'role': 'superadmin'},
                )
            )
            feedback_response = self.client.get(
                '/api/v1/admin/feedback/',
                {'status': 'open'},
                HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
            )
            self.assertEqual(feedback_response.status_code, 200)
            self.assertEqual(
                [item['id'] for item in feedback_response.json()],
                [open_feedback.id],
            )

            moderation_response = self.client.patch(
                f'/api/v1/admin/feedback/{open_feedback.id}/',
                json.dumps({'status': 'resolved'}),
                content_type='application/json',
                HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
            )
            self.assertEqual(moderation_response.status_code, 200)
            self.assertEqual(moderation_response.json()['status'], 'resolved')

            history_response = self.client.get(
                '/api/v1/admin/notifications/',
                HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
            )
            self.assertEqual(history_response.status_code, 200)
            self.assertEqual(history_response.json(), [])

            send_response = self.client.post(
                '/api/v1/admin/notifications/',
                json.dumps({'title': 'Mock title', 'body': 'Mock body'}),
                content_type='application/json',
                HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
            )
            self.assertEqual(send_response.status_code, 201, send_response.content)
            self.assertEqual(send_response.json()['delivery_status'], 'sent')
            send_notification.assert_called_once()
            notification = PushNotification.objects.get(title='Mock title')
            self.assertEqual(notification.body, 'Mock body')
            self.assertTrue(notification.is_sent)

            method_error = self.client.put(
                '/api/v1/admin/notifications/',
                data='{}',
                content_type='application/json',
                HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
            )
            self.assertEqual(method_error.status_code, 405)

        unauthenticated = self.client.get('/api/v1/admin/feedback/')
        self.assertEqual(unauthenticated.status_code, 401)

    @patch('news.views.verify_firebase_id_token')
    def test_firebase_dashboard_rejects_non_superadmin_identity(self, verify_id_token):
        verify_id_token.return_value = {
            'uid': 'firebase-editor-uid',
            'email_verified': True,
            'role': 'editor',
        }

        response = self.client.get(
            '/api/v1/admin/firebase-dashboard/',
            HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
        )

        self.assertEqual(response.status_code, 401)
        verify_id_token.assert_called_once_with('test-firebase-id-token')

    @patch('news.views._firebase_notifications_app')
    @patch('news.views._firebase_firestore_client')
    @patch('news.views.firestore.client')
    @patch('news.views.verify_firebase_id_token')
    def test_firebase_superadmin_can_publish_public_announcement(
        self,
        verify_id_token,
        firestore_client,
        firebase_database,
        firebase_app,
    ):
        created_payloads = {}
        creation_count = 0

        def make_document(document_id):
            created_payload = created_payloads.setdefault(document_id, {})

            def create_document(data):
                nonlocal creation_count
                creation_count += 1
                created_payload.update(data)

            document = SimpleNamespace(
                id=document_id,
                create=create_document,
                update=lambda updates: created_payload.update(updates),
                get=lambda: SimpleNamespace(
                    exists=bool(created_payload),
                    to_dict=lambda: created_payload,
                ),
            )
            return document

        published_article = SimpleNamespace(
            exists=True,
            to_dict=lambda: {'status': 'published'},
        )
        announcement_collection = SimpleNamespace(
            document=make_document,
        )
        firebase_database.return_value.collection.side_effect = lambda name: (
            SimpleNamespace(
                document=lambda article_id: SimpleNamespace(
                    get=lambda: published_article,
                ),
            )
            if name == 'news'
            else announcement_collection
        )
        verify_id_token.return_value = {
            'uid': 'firebase-superadmin-uid',
            'email_verified': True,
            'role': 'superadmin',
        }
        role_document = SimpleNamespace(
            exists=True,
            to_dict=lambda: {'role': 'superadmin'},
        )
        firestore_client.return_value.collection.return_value.document.return_value.get.return_value = role_document
        announcement_payload = {
            'title': 'Public update',
            'body': 'Published to everyone.',
            'articleId': 42,
            'imageUrl': 'https://cdn.example.test/announcement.jpg',
        }
        request_headers = {
            'content_type': 'application/json',
            'HTTP_AUTHORIZATION': 'Bearer test-firebase-id-token',
            'HTTP_IDEMPOTENCY_KEY': '0123456789abcdef0123456789abcdef',
        }
        with patch(
            'news.views.send_firebase_topic_notification',
            return_value='fcm-message-id',
        ) as send_push:
            response = self.client.post(
                '/api/v1/admin/announcements/',
                json.dumps(announcement_payload),
                **request_headers,
            )

        self.assertEqual(response.status_code, 201, response.content)
        self.assertEqual(response.json()['id'], '0123456789abcdef0123456789abcdef')
        created_payload = created_payloads[response.json()['id']]
        self.assertEqual(created_payload['title'], 'Public update')
        self.assertEqual(created_payload['body'], 'Published to everyone.')
        self.assertEqual(created_payload['status'], 'published')
        self.assertEqual(created_payload['articleId'], '42')
        self.assertEqual(created_payload['imageUrl'], 'https://cdn.example.test/announcement.jpg')
        self.assertEqual(created_payload['pushDeliveryStatus'], 'sent')
        self.assertEqual(created_payload['pushMessageId'], 'fcm-message-id')
        verify_id_token.assert_called_once_with('test-firebase-id-token')

        with patch(
            'news.views.send_firebase_topic_notification',
            return_value='duplicate-message-id',
        ) as duplicate_push:
            retry = self.client.post(
                '/api/v1/admin/announcements/',
                json.dumps(announcement_payload),
                **request_headers,
            )
        self.assertEqual(retry.status_code, 200, retry.content)
        self.assertEqual(retry.json()['id'], response.json()['id'])
        self.assertEqual(creation_count, 1)
        send_push.assert_called_once()
        duplicate_push.assert_not_called()

        unpublished_key = 'abcdef0123456789abcdef0123456789'
        unpublished_headers = {
            **request_headers,
            'HTTP_IDEMPOTENCY_KEY': unpublished_key,
        }
        unpublished_response = self.client.post(
            '/api/v1/admin/announcements/',
            json.dumps({
                'title': 'Draft update',
                'body': 'This is not public yet.',
                'status': 'unpublished',
            }),
            **unpublished_headers,
        )
        self.assertEqual(unpublished_response.status_code, 201, unpublished_response.content)
        unpublished_payload = created_payloads[unpublished_key]
        self.assertEqual(unpublished_payload['status'], 'unpublished')
        self.assertNotIn('publishedAt', unpublished_payload)
        self.assertEqual(creation_count, 2)

    @patch('news.views.verify_firebase_id_token')
    def test_announcement_api_rejects_missing_or_non_superadmin_firebase_identity(
        self,
        verify_id_token,
    ):
        missing_token = self.client.post(
            '/api/v1/admin/announcements/',
            json.dumps({'title': 'Update', 'body': 'Text'}),
            content_type='application/json',
        )
        self.assertEqual(missing_token.status_code, 401)
        verify_id_token.assert_not_called()

        verify_id_token.return_value = {
            'uid': 'firebase-user-uid',
            'email_verified': True,
            'role': 'subscriber',
        }
        non_admin = self.client.post(
            '/api/v1/admin/announcements/',
            json.dumps({'title': 'Update', 'body': 'Text'}),
            content_type='application/json',
            HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
        )
        self.assertEqual(non_admin.status_code, 401)

        verify_id_token.side_effect = firebase_auth.UserDisabledError(
            'Firebase account is disabled.',
        )
        disabled_account = self.client.post(
            '/api/v1/admin/announcements/',
            json.dumps({'title': 'Update', 'body': 'Text'}),
            content_type='application/json',
            HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
        )
        self.assertEqual(disabled_account.status_code, 401)

    @patch('news.views._firebase_notifications_app')
    @patch('news.views._firebase_firestore_client')
    @patch('news.views.firestore.client')
    @patch('news.views.verify_firebase_id_token')
    def test_announcement_api_rejects_invalid_or_unpublished_article_ids(
        self,
        verify_id_token,
        firestore_client,
        firebase_database,
        firebase_app,
    ):
        verify_id_token.return_value = {
            'uid': 'firebase-superadmin-uid',
            'email_verified': True,
            'role': 'superadmin',
        }
        role_document = SimpleNamespace(
            exists=True,
            to_dict=lambda: {'role': 'superadmin'},
        )
        firestore_client.return_value.collection.return_value.document.return_value.get.return_value = role_document
        unpublished_article = SimpleNamespace(
            exists=True,
            to_dict=lambda: {'status': 'draft'},
        )
        firebase_database.return_value.collection.return_value.document.return_value.get.return_value = unpublished_article

        invalid_id = self.client.post(
            '/api/v1/admin/announcements/',
            json.dumps({'title': 'Update', 'body': 'Text', 'articleId': 0}),
            content_type='application/json',
            HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
        )
        self.assertEqual(invalid_id.status_code, 400)

        fractional_id = self.client.post(
            '/api/v1/admin/announcements/',
            json.dumps({'title': 'Update', 'body': 'Text', 'articleId': 1.5}),
            content_type='application/json',
            HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
        )
        self.assertEqual(fractional_id.status_code, 400)

        malformed_image_url = self.client.post(
            '/api/v1/admin/announcements/',
            json.dumps({
                'title': 'Update',
                'body': 'Text',
                'imageUrl': 'https://[invalid',
            }),
            content_type='application/json',
            HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
        )
        self.assertEqual(malformed_image_url.status_code, 400)

        unpublished_article = self.client.post(
            '/api/v1/admin/announcements/',
            json.dumps({
                'title': 'Update',
                'body': 'Text',
                'articleId': 89,
            }),
            content_type='application/json',
            HTTP_AUTHORIZATION='Bearer test-firebase-id-token',
            HTTP_IDEMPOTENCY_KEY='0123456789abcdef0123456789abcdef',
        )
        self.assertEqual(unpublished_article.status_code, 404)

    @patch.object(
        AdminMobileLoginRateThrottle,
        'THROTTLE_RATES',
        {'admin_mobile_login': '1/hour'},
    )
    def test_admin_login_throttle_isolated_from_ordinary_login_and_browsing(self):
        first = self._login(self.superadmin.username, 'incorrect-password')
        limited = self._login(self.superadmin.username, 'incorrect-password')

        self.assertEqual(first.status_code, 401)
        self.assertEqual(limited.status_code, 429)
        self.assertIn('Retry-After', limited)

        ordinary_login = self.client.post(
            '/api/login/',
            {
                'username': self.subscriber.username,
                'password': 'strong-test-password',
            },
            content_type='application/json',
        )
        public_articles = self.client.get('/api/articles/')

        self.assertEqual(ordinary_login.status_code, 200)
        self.assertEqual(public_articles.status_code, 200)

    def test_inactive_superadmin_cannot_log_in_or_use_an_existing_session(self):
        token, session = self._create_admin_session(self.superadmin)
        CustomUser.objects.filter(pk=self.superadmin.pk).update(is_active=False)

        login = self._login(self.superadmin.username)
        dashboard = self._get_admin_dashboard(token)

        self.assertEqual(login.status_code, 401)
        self.assertEqual(login.json(), {'detail': 'Invalid credentials.'})
        self.assertEqual(dashboard.status_code, 401)
        self.assertFalse(AdminMobileSession.objects.filter(pk=session.pk).exists())

    def test_guest_can_browse_public_articles_without_authentication(self):
        category = Category.objects.create(name='Guest browsing')
        article = Article.objects.create(
            title='Public story',
            content='Public article content.',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )

        response = self.client.get('/api/articles/')

        self.assertEqual(response.status_code, 200)
        self.assertIn(article.pk, {item['id'] for item in response.json()})

    def test_admin_session_endpoint_rechecks_role(self):
        token, _ = self._create_admin_session(self.superadmin)
        response = self.client.get(
            '/api/admin/session/',
            HTTP_AUTHORIZATION=f'Token {token}',
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()['role'], CustomUser.ROLE_SUPERADMIN)

        self.superadmin.is_superuser = False
        self.superadmin.role = CustomUser.ROLE_EDITOR
        self.superadmin.save()
        denied = self.client.get(
            '/api/admin/session/',
            HTTP_AUTHORIZATION=f'Token {token}',
        )
        self.assertEqual(denied.status_code, 401)
        self.assertFalse(
            AdminMobileSession.objects.filter(
                key_hash=hashlib.sha256(token.encode()).hexdigest(),
            ).exists(),
        )

    def test_mobile_admin_token_is_rejected_by_management_apis(self):
        token, _ = self._create_admin_session(self.superadmin)
        authorization = {'HTTP_AUTHORIZATION': f'Token {token}'}

        session_response = self.client.get(
            '/api/admin/session/',
            **authorization,
        )
        category_response = self.client.post(
            '/api/categories/',
            json.dumps({'name': 'Should not be created'}),
            content_type='application/json',
            **authorization,
        )
        widget_response = self.client.get(
            '/api/dashboard/widgets/',
            **authorization,
        )
        audit_response = self.client.get('/api/audit-logs/', **authorization)

        self.assertEqual(session_response.status_code, 200)
        self.assertIn(category_response.status_code, (401, 403))
        self.assertIn(widget_response.status_code, (401, 403))
        self.assertIn(audit_response.status_code, (401, 403))

    def test_expired_admin_token_is_rejected_and_revoked(self):
        token, session = self._create_admin_session(self.superadmin)
        AdminMobileSession.objects.filter(pk=session.pk).update(
            expires_at=timezone.now() - timedelta(seconds=1),
        )

        response = self._get_admin_dashboard(token)

        self.assertEqual(response.status_code, 401)
        self.assertFalse(AdminMobileSession.objects.filter(pk=session.pk).exists())

    def test_admin_logout_endpoint_revokes_only_admin_session_token(self):
        token, session = self._create_admin_session(self.superadmin)
        ordinary_token = Token.objects.create(user=self.superadmin)
        response = self.client.post(
            '/api/admin/logout/',
            HTTP_AUTHORIZATION=f'Token {token}',
        )

        self.assertEqual(response.status_code, 204)
        self.assertFalse(AdminMobileSession.objects.filter(pk=session.pk).exists())
        self.assertTrue(Token.objects.filter(pk=ordinary_token.pk).exists())
        self.assertEqual(self._get_admin_dashboard(token).status_code, 401)

    def test_successful_admin_login_stores_only_a_hash_and_clears_failure_streak(self):
        client_ip = '198.51.100.92'
        self.client.defaults['REMOTE_ADDR'] = client_ip
        request = RequestFactory().post(
            '/api/admin/login/',
            REMOTE_ADDR=client_ip,
        )
        for _ in range(3):
            user_login_failed.send(
                sender='admin-login-test',
                credentials={'username': self.superadmin.username},
                request=request,
            )

        response = self._login(self.superadmin.username)
        token = response.json()['token']
        stored_session = AdminMobileSession.objects.get(user=self.superadmin)

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            stored_session.key_hash,
            hashlib.sha256(token.encode()).hexdigest(),
        )
        self.assertEqual(len(token), 43)
        self.assertNotEqual(stored_session.key_hash, token)
        failure_key, block_key = login_failure_cache_keys(client_ip, 'admin')
        self.assertIsNone(cache.get(failure_key))
        self.assertIsNone(cache.get(block_key))

class AdminAnnouncementCRUDTests(SimpleTestCase):
    headers = {
        'HTTP_AUTHORIZATION': 'Bearer test-firebase-id-token',
        'HTTP_IDEMPOTENCY_KEY': '0123456789abcdef0123456789abcdef',
    }

    class FakeFirestore:
        def __init__(self):
            self.roles = {'superadmin-uid': {'role': 'superadmin'}}
            self.articles = {'42': {'status': 'published'}}
            self.announcements = {}
            self.announcement_failures = {}

        class Document:
            def __init__(self, document_id, store, failures=None):
                self.id = document_id
                self.store = store
                self.failures = failures or {}

            def get(self):
                failure = self.failures.get('get')
                if failure:
                    raise failure
                value = self.store.get(self.id)
                return SimpleNamespace(
                    id=self.id,
                    exists=value is not None,
                    to_dict=lambda: value,
                )

            def create(self, data):
                failure = self.failures.get('create')
                if failure:
                    raise failure
                if self.id in self.store:
                    raise AssertionError('The test attempted to create a duplicate document.')
                saved = dict(data)
                if saved.get('publishedAt') is firestore.SERVER_TIMESTAMP:
                    saved['publishedAt'] = timezone.now()
                self.store[self.id] = saved

            def update(self, updates):
                failure = self.failures.get('update')
                if failure:
                    raise failure
                value = self.store[self.id]
                for field, update in updates.items():
                    if update is firestore.DELETE_FIELD:
                        value.pop(field, None)
                    elif update is firestore.SERVER_TIMESTAMP:
                        value[field] = timezone.now()
                    else:
                        value[field] = update

            def delete(self):
                failure = self.failures.get('delete')
                if failure:
                    raise failure
                self.store.pop(self.id, None)

        class Collection:
            def __init__(self, store, failures=None):
                self.store = store
                self.failures = failures or {}

            def document(self, document_id):
                return AdminAnnouncementCRUDTests.FakeFirestore.Document(
                    document_id,
                    self.store,
                    self.failures,
                )

            def order_by(self, *args, **kwargs):
                return self

            def limit(self, count):
                return self

            def stream(self):
                failure = self.failures.get('stream')
                if failure:
                    raise failure
                return [
                    SimpleNamespace(
                        id=document_id,
                        to_dict=lambda value=value: value,
                    )
                    for document_id, value in self.store.items()
                ]

        def collection(self, name):
            if name == 'adminRoles':
                return self.Collection(self.roles)
            if name == 'news':
                return self.Collection(self.articles)
            if name == 'publicAnnouncements':
                return self.Collection(
                    self.announcements,
                    self.announcement_failures,
                )
            raise AssertionError(f'Unexpected Firestore collection: {name}')

    def setUp(self):
        self.firestore = self.FakeFirestore()
        self.verify_id_token_patch = patch(
            'news.views.verify_firebase_id_token',
            return_value={
                'uid': 'superadmin-uid',
                'email_verified': True,
                'role': 'superadmin',
            },
        )
        self.firebase_app_patch = patch(
            'news.views._firebase_notifications_app',
            return_value=object(),
        )
        self.firestore_client_patch = patch(
            'news.views.firestore.client',
            return_value=self.firestore,
        )
        self.push_delivery_patch = patch(
            'news.views.send_firebase_topic_notification',
            return_value='fcm-message-id',
        )
        for patcher in (
            self.verify_id_token_patch,
            self.firebase_app_patch,
            self.firestore_client_patch,
            self.push_delivery_patch,
        ):
            self.addCleanup(patcher.stop)
        self.verify_id_token = self.verify_id_token_patch.start()
        self.firebase_app_patch.start()
        self.firestore_client_patch.start()
        self.push_delivery_patch.start()

    def _request(self, method, path, payload=None, headers=None):
        kwargs = dict(self.headers if headers is None else headers)
        if payload is not None:
            kwargs['content_type'] = 'application/json'
            payload = json.dumps(payload)
        return getattr(self.client, method)(path, payload, **kwargs)

    def _create(self, payload=None):
        return self._request(
            'post',
            '/api/v1/admin/announcements/',
            payload if payload is not None else {'title': 'Update', 'body': 'Message'},
        )

    def test_missing_and_invalid_tokens_are_rejected_for_all_announcement_operations(self):
        self.verify_id_token.side_effect = firebase_auth.InvalidIdTokenError('invalid')
        operations = (
            ('get', '/api/v1/admin/announcements/', None),
            ('post', '/api/v1/admin/announcements/', {'title': 'Update', 'body': 'Message'}),
            ('get', '/api/v1/admin/announcements/item-1/', None),
            ('patch', '/api/v1/admin/announcements/item-1/', {'title': 'Updated'}),
            ('delete', '/api/v1/admin/announcements/item-1/', None),
        )
        for headers in ({}, self.headers):
            for method, path, payload in operations:
                with self.subTest(headers=bool(headers), method=method, path=path):
                    response = self._request(method, path, payload, headers=headers)
                    self.assertEqual(response.status_code, 401)

    def test_ordinary_firebase_user_cannot_access_or_mutate_announcements(self):
        self.verify_id_token.return_value = {
            'uid': 'ordinary-user',
            'email_verified': True,
            'role': 'subscriber',
        }
        self.firestore.announcements['item-1'] = {
            'title': 'Existing',
            'body': 'Existing announcement.',
        }
        operations = (
            ('get', '/api/v1/admin/announcements/', None),
            ('post', '/api/v1/admin/announcements/', {'title': 'Update', 'body': 'Message'}),
            ('get', '/api/v1/admin/announcements/item-1/', None),
            ('patch', '/api/v1/admin/announcements/item-1/', {'title': 'Updated'}),
            ('delete', '/api/v1/admin/announcements/item-1/', None),
        )
        for method, path, payload in operations:
            with self.subTest(method=method, path=path):
                response = self._request(method, path, payload)
                self.assertEqual(response.status_code, 401)
        self.assertEqual(self.firestore.announcements['item-1']['title'], 'Existing')

    def test_superadmin_claim_without_active_firestore_role_is_denied(self):
        self.firestore.roles['superadmin-uid'] = {'role': 'editor'}

        response = self._create()

        self.assertEqual(response.status_code, 401)
        self.assertFalse(self.firestore.announcements)

    def test_superadmin_can_list_create_read_update_and_delete(self):
        self.firestore.announcements['existing'] = {
            'title': 'Existing',
            'body': 'Existing announcement.',
            'audience': 'all',
            'status': 'published',
            'publishedBy': 'superadmin-uid',
            'publishedAt': timezone.now(),
        }

        listing = self._request('get', '/api/v1/admin/announcements/')
        self.assertEqual(listing.status_code, 200, listing.content)
        self.assertEqual([item['id'] for item in listing.json()], ['existing'])

        created = self._create({
            'title': '  New update  ',
            'body': '  New announcement.  ',
            'articleId': 42,
            'imageUrl': 'https://cdn.example.test/update.jpg',
        })
        self.assertEqual(created.status_code, 201, created.content)
        announcement_id = created.json()['id']
        saved = self.firestore.announcements[announcement_id]
        self.assertEqual(saved['title'], 'New update')
        self.assertEqual(saved['body'], 'New announcement.')
        self.assertEqual(saved['articleId'], '42')
        self.assertEqual(saved['imageUrl'], 'https://cdn.example.test/update.jpg')
        self.assertEqual(saved['audience'], 'all')
        self.assertEqual(saved['publishedBy'], 'superadmin-uid')

        detail_path = f'/api/v1/admin/announcements/{announcement_id}/'
        detail = self._request('get', detail_path)
        self.assertEqual(detail.status_code, 200, detail.content)
        self.assertEqual(detail.json()['id'], announcement_id)
        self.assertEqual(detail.json()['title'], 'New update')

        updated = self._request('patch', detail_path, {'title': 'Updated'})
        self.assertEqual(updated.status_code, 200, updated.content)
        self.assertTrue(updated.json()['updated'])
        self.assertEqual(self.firestore.announcements[announcement_id]['title'], 'Updated')

        deleted = self._request('delete', detail_path)
        self.assertEqual(deleted.status_code, 204)
        self.assertNotIn(announcement_id, self.firestore.announcements)

    def test_invalid_and_missing_create_fields_and_invalid_update_payload_are_rejected(self):
        for payload in (
            {},
            {'title': 'Title only'},
            {'body': 'Body only'},
            {'title': ' ', 'body': 'Message'},
            {'title': 'Update', 'body': ' '},
            {'title': 'Update', 'body': 'Message', 'unexpected': True},
        ):
            with self.subTest(payload=payload):
                response = self._create(payload)
                self.assertEqual(response.status_code, 400)
        self.assertFalse(self.firestore.announcements)

        self.firestore.announcements['item-1'] = {'title': 'Existing', 'body': 'Message'}
        update_path = '/api/v1/admin/announcements/item-1/'
        for payload in ({}, {'title': ''}, {'unsupported': 'value'}):
            with self.subTest(update_payload=payload):
                response = self._request('patch', update_path, payload)
                self.assertEqual(response.status_code, 400)
        self.assertEqual(self.firestore.announcements['item-1']['title'], 'Existing')

    def test_authorized_user_cannot_access_a_nonexistent_announcement(self):
        path = '/api/v1/admin/announcements/not-present/'
        self.assertEqual(self._request('get', path).status_code, 404)
        self.assertEqual(self._request('patch', path, {'title': 'Updated'}).status_code, 404)
        self.assertEqual(self._request('delete', path).status_code, 404)

    def test_firestore_failures_return_service_unavailable_for_read_and_mutation_paths(self):
        failure = GoogleAPICallError('Firestore unavailable')
        self.firestore.announcement_failures['stream'] = failure
        self.assertEqual(
            self._request('get', '/api/v1/admin/announcements/').status_code,
            503,
        )
        self.firestore.announcement_failures.clear()

        self.firestore.announcement_failures['create'] = failure
        self.assertEqual(self._create().status_code, 503)
        self.firestore.announcement_failures.clear()

        self.firestore.announcements['item-1'] = {'title': 'Existing', 'body': 'Message'}
        detail_path = '/api/v1/admin/announcements/item-1/'
        self.firestore.announcement_failures['get'] = failure
        self.assertEqual(self._request('get', detail_path).status_code, 503)
        self.assertEqual(self._request('patch', detail_path, {'title': 'Updated'}).status_code, 503)
        self.assertEqual(self._request('delete', detail_path).status_code, 503)
        self.firestore.announcement_failures.clear()

        self.firestore.announcement_failures['update'] = failure
        self.assertEqual(self._request('patch', detail_path, {'title': 'Updated'}).status_code, 503)
        self.firestore.announcement_failures.clear()

        self.firestore.announcement_failures['delete'] = failure
        self.assertEqual(self._request('delete', detail_path).status_code, 503)


class FirebaseArticleImageFirebaseAppTests(SimpleTestCase):
    def test_service_account_initializes_a_named_image_api_app(self):
        project_id = 'ven-app-eefd2'
        with (
            patch.dict(
                os.environ,
                {
                    'FIREBASE_PROJECT_ID': project_id,
                    'FIREBASE_SERVICE_ACCOUNT_JSON': json.dumps({
                        'project_id': project_id,
                    }),
                },
                clear=True,
            ),
            patch(
                'news.firebase_article_images.firebase_admin.get_app',
                side_effect=ValueError,
            ),
            patch(
                'news.firebase_article_images.credentials.Certificate',
                return_value='test-certificate',
            ),
            patch(
                'news.firebase_article_images.firebase_admin.initialize_app',
                return_value=SimpleNamespace(project_id=project_id),
            ) as initialize_app,
        ):
            app = firebase_article_images._firebase_app()

        self.assertEqual(app.project_id, project_id)
        initialize_app.assert_called_once_with(
            'test-certificate',
            {'projectId': project_id},
            name='ven-article-image-api',
        )

    def test_missing_firebase_credentials_are_reported_without_initializing(self):
        with patch.dict(os.environ, {}, clear=True):
            with self.assertRaises(
                firebase_article_images.FirebaseArticleImageConfigurationError,
            ):
                firebase_article_images._firebase_app()


class FirebaseArticleImageAPITests(TestCase):
    class FakeFirestore:
        def __init__(self):
            self.articles = {
                '42': {
                    'status': 'published',
                    'imageUrl': 'https://legacy.example.test/old.jpg',
                    'imageStoragePath': 'legacy/old.jpg',
                },
                'draft-article': {'status': 'draft'},
            }
            self.roles = {'superadmin-uid': {'role': 'superadmin'}}
            self.images = {}
            self.commit_error = None

        class Collection:
            def __init__(self, store, name, parent_id=None):
                self.store = store
                self.name = name
                self.parent_id = parent_id

            def document(self, document_id):
                return FirebaseArticleImageAPITests.FakeFirestore.Document(
                    self.store,
                    self.name,
                    document_id,
                    self.parent_id,
                )

        class Document:
            def __init__(self, store, collection, document_id, parent_id=None):
                self.store = store
                self.collection_name = collection
                self.id = document_id
                self.parent_id = parent_id

            def collection(self, name):
                return FirebaseArticleImageAPITests.FakeFirestore.Collection(
                    self.store,
                    name,
                    self.id,
                )

            def get(self):
                if self.collection_name == 'news':
                    value = self.store.articles.get(self.id)
                elif self.collection_name == 'adminRoles':
                    value = self.store.roles.get(self.id)
                else:
                    value = self.store.images.get((self.parent_id, self.id))
                return SimpleNamespace(
                    exists=value is not None,
                    to_dict=lambda: value,
                )

        class Batch:
            def __init__(self, store):
                self.store = store
                self.operations = []

            def set(self, reference, data, merge=False):
                self.operations.append(('set', reference, data))

            def update(self, reference, data):
                self.operations.append(('update', reference, data))

            def delete(self, reference):
                self.operations.append(('delete', reference, None))

            def commit(self):
                if self.store.commit_error is not None:
                    raise self.store.commit_error
                for operation, reference, data in self.operations:
                    image_key = (reference.parent_id, reference.id)
                    if operation == 'set':
                        if reference.collection_name == 'news':
                            article = self.store.articles[reference.id]
                            for key, value in data.items():
                                if value is firestore.DELETE_FIELD:
                                    article.pop(key, None)
                                else:
                                    article[key] = value
                        else:
                            self.store.images[image_key] = data
                    elif operation == 'delete':
                        self.store.images.pop(image_key, None)
                    else:
                        article = self.store.articles[reference.id]
                        for key, value in data.items():
                            if value is firestore.DELETE_FIELD:
                                article.pop(key, None)
                            else:
                                article[key] = value

        def collection(self, name):
            return self.Collection(self, name)

        def batch(self):
            return self.Batch(self)

    def setUp(self):
        # Article image persistence and visibility are Firestore-canonical;
        # this endpoint must not depend on a transient Django SQL row.
        self.firestore = self.FakeFirestore()
        self.verify_id_token = patch(
            'news.firebase_article_images._verify_firebase_id_token',
            return_value={
                'uid': 'superadmin-uid',
                'email_verified': True,
                'role': 'superadmin',
            },
        )
        self.firebase_app = patch(
            'news.firebase_article_images._firebase_app',
            return_value=object(),
        )
        self.firestore_client = patch(
            'news.firebase_article_images.firestore.client',
            return_value=self.firestore,
        )
        self.verify_id_token_mock = self.verify_id_token.start()
        for patcher in (self.firebase_app, self.firestore_client):
            patcher.start()
            self.addCleanup(patcher.stop)
        self.addCleanup(self.verify_id_token.stop)

    def _headers(self):
        return {'HTTP_AUTHORIZATION': 'Bearer test-firebase-id-token'}

    def _upload(self, article_id='42', image=None):
        body = encode_multipart(
            BOUNDARY,
            {'image': image or valid_png_upload()},
        )
        return self.client.put(
            f'/api/v1/articles/{article_id}/image/',
            body,
            content_type=f'multipart/form-data; boundary={BOUNDARY}',
            **self._headers(),
        )

    def test_image_endpoint_uses_firestore_without_a_django_article_row(self):
        self.assertFalse(Article.objects.exists())
        response = self._upload()
        self.assertEqual(response.status_code, 200, response.content)
        self.assertIn(('42', 'cover'), self.firestore.images)
        public_image = self.client.get('/api/v1/articles/42/image/')
        self.assertEqual(public_image.status_code, 200)

    def test_superadmin_can_upload_retrieve_replace_and_delete_image_bytes(self):
        first_upload = valid_png_upload()
        first_bytes = first_upload.read()
        first_upload.seek(0)
        response = self._upload(image=first_upload)
        self.assertEqual(response.status_code, 200, response.content)
        self.assertEqual(response.json()['imageContentType'], 'image/png')

        stored = self.firestore.images[('42', 'cover')]
        self.assertIsInstance(stored['data'], bytes)
        self.assertEqual(stored['data'], first_bytes)
        self.assertIsInstance(stored['contentType'], str)
        self.assertEqual(stored['contentType'], 'image/png')
        self.assertIs(stored['updatedAt'], firestore.SERVER_TIMESTAMP)
        article = self.firestore.articles['42']
        self.assertEqual(article['imageContentType'], 'image/png')
        self.assertIs(
            article['imageUpdatedAt'],
            firestore.SERVER_TIMESTAMP,
        )
        self.assertEqual(article['imageUrl'], response.json()['imageUrl'])
        self.assertTrue(article['imageUrl'].startswith('https://testserver/'))
        self.assertNotIn('imageStoragePath', article)

        public_image = self.client.get('/api/v1/articles/42/image/')
        self.assertEqual(public_image.status_code, 200)
        self.assertEqual(public_image.content, stored['data'])
        self.assertEqual(public_image['Content-Type'], 'image/png')
        self.assertEqual(
            public_image['Cache-Control'],
            'public, max-age=31536000, immutable',
        )

        replacement = valid_png_upload()
        replacement_bytes = replacement.read()
        replacement.seek(0)
        updated = self._upload(image=replacement)
        self.assertEqual(updated.status_code, 200, updated.content)
        self.assertEqual(
            self.firestore.images[('42', 'cover')]['data'],
            replacement_bytes,
        )

        deleted = self.client.delete(
            '/api/v1/articles/42/image/',
            **self._headers(),
        )
        self.assertEqual(deleted.status_code, 204)
        self.assertNotIn(('42', 'cover'), self.firestore.images)
        self.assertNotIn('imageContentType', self.firestore.articles['42'])
        self.assertNotIn('imageUrl', self.firestore.articles['42'])
        self.assertEqual(
            self.client.get('/api/v1/articles/42/image/').status_code,
            404,
        )

    def test_public_reads_hide_drafts_but_superadmin_can_preview_them(self):
        self.firestore.images[('draft-article', 'cover')] = {
            'data': valid_png_upload().read(),
            'contentType': 'image/png',
        }
        public = self.client.get('/api/v1/articles/draft-article/image/')
        self.assertEqual(public.status_code, 404)

        admin = self.client.get(
            '/api/v1/articles/draft-article/image/',
            **self._headers(),
        )
        self.assertEqual(admin.status_code, 200)
        self.assertEqual(admin['Cache-Control'], 'private, no-store')

        self.verify_id_token_mock.return_value = {
            'uid': 'subscriber-uid',
            'email_verified': True,
            'role': 'subscriber',
        }
        unauthorized = self.client.get(
            '/api/v1/articles/draft-article/image/',
            **self._headers(),
        )
        self.assertEqual(unauthorized.status_code, 401)

    def test_image_endpoint_has_a_standalone_urlconf(self):
        match = resolve(
            '/articles/42/image/',
            urlconf='news.article_image_urls',
        )

        self.assertEqual(match.url_name, 'firebase-article-image')
        self.assertEqual(
            match.func.view_class.__module__,
            'news.firebase_article_images',
        )

    def test_exact_firestore_image_payload_limit_is_stored_and_served_intact(self):
        image_bytes = valid_png_upload().read()
        image_bytes += b'\x00' * (MAX_FIRESTORE_IMAGE_BYTES - len(image_bytes))

        response = self._upload(
            image=SimpleUploadedFile(
                'maximum.png',
                image_bytes,
                content_type='image/png',
            ),
        )

        self.assertEqual(response.status_code, 200, response.content)
        stored = self.firestore.images[('42', 'cover')]
        self.assertEqual(len(stored['data']), MAX_FIRESTORE_IMAGE_BYTES)
        self.assertEqual(stored['data'], image_bytes)

        retrieved = self.client.get('/api/v1/articles/42/image/')
        self.assertEqual(retrieved.status_code, 200)
        self.assertEqual(retrieved['Content-Type'], 'image/png')
        self.assertEqual(retrieved.content, image_bytes)

    def test_ordinary_firebase_users_cannot_upload_replace_or_delete_images(self):
        stored_bytes = valid_png_upload().read()
        stored_image = {
            'data': stored_bytes,
            'contentType': 'image/png',
        }
        self.firestore.images[('42', 'cover')] = stored_image
        self.firestore.articles['42']['imageContentType'] = 'image/png'
        self.verify_id_token_mock.return_value = {
            'uid': 'subscriber-uid',
            'email_verified': True,
            'role': 'subscriber',
        }

        upload = self._upload()
        delete = self.client.delete(
            '/api/v1/articles/42/image/',
            **self._headers(),
        )

        self.assertEqual(upload.status_code, 401)
        self.assertEqual(delete.status_code, 401)
        self.assertEqual(self.firestore.images[('42', 'cover')], stored_image)
        self.assertEqual(
            self.firestore.articles['42']['imageContentType'],
            'image/png',
        )

    def test_image_writes_require_verified_superadmin_token_claims(self):
        for claims in (
            {
                'uid': 'superadmin-uid',
                'email_verified': False,
                'role': 'superadmin',
            },
            {
                'uid': 'superadmin-uid',
                'email_verified': True,
                'role': 'editor',
            },
        ):
            with self.subTest(claims=claims):
                self.verify_id_token_mock.return_value = claims
                response = self._upload()
                self.assertEqual(response.status_code, 401)
                self.assertFalse(self.firestore.images)

    def test_upload_rejects_missing_auth_and_oversized_images(self):
        unauthenticated = self.client.put(
            '/api/v1/articles/42/image/',
            encode_multipart(BOUNDARY, {'image': valid_png_upload()}),
            content_type=f'multipart/form-data; boundary={BOUNDARY}',
        )
        self.assertEqual(unauthenticated.status_code, 401)

        too_large = SimpleUploadedFile(
            'large.png',
            b'x' * (1_047_552 + 1),
            content_type='image/png',
        )
        response = self._upload(image=too_large)
        self.assertEqual(response.status_code, 413)
        self.assertIn('Firestore document size', response.json()['detail'])

    def test_inactive_role_and_mismatched_image_content_are_rejected(self):
        self.firestore.roles['superadmin-uid'] = {'role': 'editor'}
        inactive_admin = self._upload()
        self.assertEqual(inactive_admin.status_code, 401)
        self.assertFalse(self.firestore.images)

        self.firestore.roles['superadmin-uid'] = {'role': 'superadmin'}
        mismatched = self._upload(
            image=SimpleUploadedFile(
                'cover.jpg',
                valid_png_upload().read(),
                content_type='image/jpeg',
            ),
        )
        self.assertEqual(mismatched.status_code, 400)
        self.assertFalse(self.firestore.images)

    def test_public_read_rejects_corrupted_stored_image(self):
        self.firestore.images[('42', 'cover')] = {
            'data': b'not-an-image',
            'contentType': 'image/png',
        }
        response = self.client.get('/api/v1/articles/42/image/')
        self.assertEqual(response.status_code, 503)

    def test_firestore_document_limit_failures_are_reported_without_success(self):
        self.firestore.commit_error = InvalidArgument('document too large')
        response = self._upload()
        self.assertEqual(response.status_code, 413)
        self.assertIn('1 MiB', response.json()['detail'])
        self.assertFalse(self.firestore.images)


class AdminDashboardWidgetTests(TestCase):
    def test_admin_control_cards_use_live_news_and_ad_metrics(self):
        admin_user = CustomUser.objects.create_user(
            username='controlmetricsadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        category = Category.objects.create(name='Dashboard')
        Article.objects.create(
            title='Published story',
            content='Story body',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )
        Article.objects.create(
            title='Draft story',
            content='Draft body',
            category=category,
            status=Article.STATUS_DRAFT,
        )
        AdSenseReport.objects.create(impressions=73, clicks=9, earnings='18.25')
        self.client.force_login(admin_user)

        response = self.client.get(admin_path())
        content = response.content.decode()
        payload_script = content.split('id="dashboard-data" type="application/json">', 1)[1].split('</script>', 1)[0]
        dashboard_data = json.loads(payload_script)

        self.assertEqual(response.status_code, 200)
        self.assertEqual(dashboard_data['summary_metrics']['total_articles'], 2)
        self.assertEqual(dashboard_data['summary_metrics']['published_articles'], 1)
        self.assertEqual(dashboard_data['summary_metrics']['draft_articles'], 1)
        self.assertEqual(dashboard_data['ad_metrics']['total_ad_views'], 73)
        self.assertEqual(dashboard_data['ad_metrics']['total_ad_clicks'], 9)
        self.assertEqual(dashboard_data['ad_metrics']['ad_revenue'], 18.25)
        self.assertContains(response, 'data-metric="published-articles"')
        self.assertContains(response, 'data-metric="ad-revenue"')

    def test_admin_dashboard_has_add_button(self):
        admin_user = CustomUser.objects.create_user(
            username='dashboardadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get(admin_path())

        self.assertEqual(response.status_code, 200)
        self.assertContains(response, 'Add')

    def test_admin_dashboard_uses_safe_json_payload_instead_of_raw_script_literals(self):
        admin_user = CustomUser.objects.create_user(
            username='dashboardjsonadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get(admin_path())
        content = response.content.decode()

        self.assertEqual(response.status_code, 200)
        self.assertIn('id="dashboard-data"', content)
        self.assertNotIn('const categoryBreakdown = {{', content)
        self.assertNotIn('const initialAdMetrics = {{', content)
        self.assertIn('JSON.parse(document.getElementById(\'dashboard-data\')', content)

    def test_dashboard_widget_endpoint_persists_widget_in_session(self):
        admin_user = CustomUser.objects.create_user(
            username='widgetadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.post('/api/dashboard/widgets/', {'widget_type': 'metric'}, content_type='application/json')

        self.assertEqual(response.status_code, 201)
        self.assertIn('dashboard_widgets', self.client.session)
        self.assertGreaterEqual(len(self.client.session['dashboard_widgets']), 1)

    def test_dashboard_widget_endpoint_updates_and_removes_widget_from_session(self):
        admin_user = CustomUser.objects.create_user(
            username='widgetcrud',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        create_response = self.client.post('/api/dashboard/widgets/', {'widget_type': 'chart'}, content_type='application/json')
        widget = create_response.json()['widgets'][-1]
        widget_id = widget['widget_id']

        patch_response = self.client.patch(
            '/api/dashboard/widgets/',
            {'widget_id': widget_id, 'title': 'Updated chart'},
            content_type='application/json',
        )
        self.assertEqual(patch_response.status_code, 200)
        self.assertEqual(patch_response.json()['widgets'][-1]['title'], 'Updated chart')

        delete_response = self.client.delete(
            '/api/dashboard/widgets/',
            {'widget_id': widget_id},
            content_type='application/json',
        )
        self.assertEqual(delete_response.status_code, 200)
        self.assertNotIn(widget_id, [item.get('widget_id') for item in self.client.session['dashboard_widgets']])

    def test_dashboard_widget_persists_to_database(self):
        admin_user = CustomUser.objects.create_user(
            username='widgetdb',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.post('/api/dashboard/widgets/', {'widget_type': 'metric'}, content_type='application/json')
        self.assertEqual(response.status_code, 201)
        self.assertEqual(DashboardWidgetConfig.objects.count(), 1)

        widget = DashboardWidgetConfig.objects.get()
        self.assertEqual(widget.widget_type, 'metric')
        self.assertTrue(widget.title)

        patched = self.client.patch(
            '/api/dashboard/widgets/',
            {'widget_id': widget.widget_id, 'title': 'Live metric'},
            content_type='application/json',
        )
        self.assertEqual(patched.status_code, 200)
        widget.refresh_from_db()
        self.assertEqual(widget.title, 'Live metric')

        deleted = self.client.delete(
            '/api/dashboard/widgets/',
            {'widget_id': widget.widget_id},
            content_type='application/json',
        )
        self.assertEqual(deleted.status_code, 200)
        self.assertEqual(DashboardWidgetConfig.objects.count(), 0)

    def test_widget_preferences_are_isolated_and_inherit_legacy_defaults(self):
        legacy_widget = DashboardWidgetConfig.objects.create(
            widget_id='legacy-global-widget',
            widget_type='metric',
            title='Legacy default',
            source='daily_views',
        )
        first_admin = CustomUser.objects.create_user(
            username='widget-admin-one',
            password='strong-test-password',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        second_admin = CustomUser.objects.create_user(
            username='widget-admin-two',
            password='strong-test-password',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        first_client = Client()
        second_client = Client()
        first_client.force_login(first_admin)
        second_client.force_login(second_admin)

        first_initial = first_client.get('/api/dashboard/widgets/').json()['widgets']
        second_initial = second_client.get('/api/dashboard/widgets/').json()['widgets']

        self.assertEqual(first_initial[0]['title'], 'Legacy default')
        self.assertEqual(second_initial[0]['title'], 'Legacy default')
        self.assertNotEqual(first_initial[0]['widget_id'], legacy_widget.widget_id)
        self.assertNotEqual(
            first_initial[0]['widget_id'],
            second_initial[0]['widget_id'],
        )
        self.assertTrue(
            DashboardWidgetConfig.objects.filter(
                pk=legacy_widget.pk,
                user__isnull=True,
            ).exists(),
        )

        first_client.patch(
            '/api/dashboard/widgets/',
            {'widget_id': first_initial[0]['widget_id'], 'title': 'First admin'},
            content_type='application/json',
        )
        first_client.delete(
            '/api/dashboard/widgets/',
            {'widget_id': first_initial[0]['widget_id']},
            content_type='application/json',
        )

        first_new_session = Client()
        first_new_session.force_login(first_admin)
        self.assertEqual(
            first_new_session.get('/api/dashboard/widgets/').json()['widgets'],
            [],
        )

        second_after = second_client.get('/api/dashboard/widgets/').json()['widgets']
        self.assertEqual(second_after[0]['title'], 'Legacy default')
        self.assertTrue(
            DashboardWidgetConfig.objects.filter(
                user=second_admin,
                widget_id=second_initial[0]['widget_id'],
            ).exists(),
        )


class DashboardWidgetOwnershipMigrationTests(TransactionTestCase):
    def test_existing_widget_rows_remain_as_global_defaults(self):
        migration_executor = MigrationExecutor(connection)
        old_migration = [('news', '0024_adminmobilesession')]
        new_migration = [('news', '0025_dashboardwidgetconfig_user')]
        migration_executor.migrate(old_migration)
        old_apps = migration_executor.loader.project_state(old_migration).apps
        old_widget_model = old_apps.get_model('news', 'DashboardWidgetConfig')
        old_widget = old_widget_model.objects.create(
            widget_id='migration-legacy-widget',
            widget_type='chart',
            title='Preserved layout',
            source='engagement_volume',
        )

        try:
            migration_executor = MigrationExecutor(connection)
            migration_executor.migrate(new_migration)
            new_apps = migration_executor.loader.project_state(new_migration).apps
            new_widget_model = new_apps.get_model('news', 'DashboardWidgetConfig')
            migrated_widget = new_widget_model.objects.get(pk=old_widget.pk)
            self.assertIsNone(migrated_widget.user_id)
            self.assertEqual(migrated_widget.title, 'Preserved layout')
        finally:
            migration_executor = MigrationExecutor(connection)
            migration_executor.migrate(
                migration_executor.loader.graph.leaf_nodes(),
            )


@override_settings(MEDIA_ROOT=Path(tempfile.gettempdir()) / 'ven-app-upload-tests')
class ImageUploadValidationTests(TestCase):
    def setUp(self):
        self.editor = CustomUser.objects.create_user(
            username='upload-editor',
            password='strong-test-password',
            role=CustomUser.ROLE_EDITOR,
        )
        self.category = Category.objects.create(name='Upload category')
        self.client.force_login(self.editor)

    def _post_article(self, upload):
        return self.client.post(
            '/api/articles/',
            {
                'title': 'Uploaded article',
                'content': 'Article content',
                'category': str(self.category.pk),
                'cover_image': upload,
            },
        )

    def test_valid_image_upload_remains_supported(self):
        response = self._post_article(valid_png_upload())

        self.assertEqual(response.status_code, 201, response.content)
        self.assertTrue(Article.objects.get().cover_image)

    @override_settings(MAX_IMAGE_UPLOAD_SIZE_BYTES=1)
    def test_oversized_image_upload_is_rejected(self):
        response = self._post_article(valid_png_upload())

        self.assertEqual(response.status_code, 400)
        self.assertFalse(Article.objects.exists())

    def test_malformed_image_upload_is_rejected(self):
        response = self._post_article(
            SimpleUploadedFile(
                'broken.png',
                b'not-an-image',
                content_type='image/png',
            ),
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn('cover_image', response.json())
        self.assertFalse(Article.objects.exists())

    def test_image_with_excessive_pixel_dimensions_is_rejected(self):
        oversized_image = bytearray(valid_png_upload().read())
        oversized_image[16:20] = (100_000).to_bytes(4, 'big')
        oversized_image[20:24] = (100_000).to_bytes(4, 'big')
        response = self._post_article(
            SimpleUploadedFile(
                'large-dimensions.png',
                bytes(oversized_image),
                content_type='image/png',
            ),
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn('cover_image', response.json())
        self.assertFalse(Article.objects.exists())

    def test_unsupported_image_extension_is_rejected(self):
        response = self._post_article(valid_png_upload('image.txt'))

        self.assertEqual(response.status_code, 400)
        self.assertIn('cover_image', response.json())

    def test_gallery_form_rejects_malformed_image(self):
        article = Article.objects.create(
            title='Gallery parent',
            content='Article content',
            category=self.category,
        )
        form = ArticleGalleryAdminForm(
            data={'article': article.pk},
            files={
                'image': SimpleUploadedFile(
                    'broken.png',
                    b'not-an-image',
                    content_type='image/png',
                ),
            },
        )

        self.assertFalse(form.is_valid())
        self.assertIn('image', form.errors)

    def test_custom_logo_save_rejects_malformed_image_without_saving_it(self):
        settings_obj = SystemSetting.get_instance()
        response = self.client.post(
            admin_path('news/systemsetting/1/change/'),
            {
                'app_name': settings_obj.app_name,
                'logo': SimpleUploadedFile(
                    'broken.png',
                    b'not-an-image',
                    content_type='image/png',
                ),
                '_save_logo': 'Save logo',
            },
            follow=False,
        )

        self.assertEqual(response.status_code, 302)
        settings_obj.refresh_from_db()
        self.assertFalse(settings_obj.logo)


class ProductionDatabaseSettingsTests(SimpleTestCase):
    def test_production_requires_a_database_url(self):
        with self.assertRaisesRegex(RuntimeError, 'DATABASE_URL must be set'):
            load_settings_with_environment({
                'DJANGO_ENV': 'production',
                'DJANGO_SECRET_KEY': 'test-only-key',
                'DJANGO_ALLOWED_HOSTS': 'api.example.test',
            })

    def test_production_rejects_an_explicit_sqlite_database(self):
        with self.assertRaisesRegex(RuntimeError, 'non-SQLite database'):
            load_settings_with_environment({
                'DJANGO_ENV': 'production',
                'DJANGO_SECRET_KEY': 'test-only-key',
                'DJANGO_ALLOWED_HOSTS': 'api.example.test',
                'DATABASE_URL': 'sqlite:///local.sqlite3',
            })

    def test_development_keeps_the_local_sqlite_fallback(self):
        settings_module = load_settings_with_environment({
            'DJANGO_ENV': 'development',
            'DJANGO_SECRET_KEY': 'test-only-key',
            'DJANGO_ALLOWED_HOSTS': 'localhost',
        })

        self.assertFalse(settings_module.IS_PRODUCTION)
        self.assertEqual(
            settings_module.DATABASES['default']['ENGINE'],
            'django.db.backends.sqlite3',
        )

    def test_production_does_not_require_media_root_for_firestore_images(self):
        settings_module = load_settings_with_environment({
            'DJANGO_ENV': 'production',
            'DJANGO_SECRET_KEY': 'test-only-key',
            'DJANGO_ALLOWED_HOSTS': 'api.example.test',
            'DATABASE_URL': 'postgresql://localhost/ven_test',
        })

        self.assertEqual(
            settings_module.MEDIA_ROOT,
            settings_module.BASE_DIR / 'media',
        )

    def test_production_uses_only_configured_hosts_and_rejects_render_hosts(self):
        production_environment = {
            'DJANGO_ENV': 'production',
            'DJANGO_SECRET_KEY': 'test-only-key',
            'DJANGO_ALLOWED_HOSTS': 'api.example.test',
            'DATABASE_URL': 'postgresql://localhost/ven_test',
            'DJANGO_MEDIA_ROOT': '/srv/ven-app/shared/media',
            'RENDER_EXTERNAL_HOSTNAME': 'ven-app-4g3p.onrender.com',
            'RENDER_SERVICE_NAME': 'ven-app',
        }
        settings_module = load_settings_with_environment(production_environment)
        self.assertEqual(settings_module.ALLOWED_HOSTS, ['api.example.test'])

        render_settings = load_settings_with_environment({
            **production_environment,
            'DJANGO_ALLOWED_HOSTS': 'ven-app-4g3p.onrender.com',
        })
        self.assertEqual(
            render_settings.ALLOWED_HOSTS,
            ['ven-app-4g3p.onrender.com'],
        )

        with self.assertRaisesRegex(RuntimeError, 'Render preview hosts'):
            load_settings_with_environment({
                **production_environment,
                'DJANGO_ALLOWED_HOSTS': 'ven-app-preview.onrender.com',
            })

    def test_production_rejects_relative_media_roots_and_url_like_hosts(self):
        production_environment = {
            'DJANGO_ENV': 'production',
            'DJANGO_SECRET_KEY': 'test-only-key',
            'DJANGO_ALLOWED_HOSTS': 'api.example.test',
            'DATABASE_URL': 'postgresql://localhost/ven_test',
            'DJANGO_MEDIA_ROOT': '/srv/ven-app/shared/media',
        }
        with self.assertRaisesRegex(RuntimeError, 'must be an absolute path'):
            load_settings_with_environment({
                **production_environment,
                'DJANGO_MEDIA_ROOT': 'media',
            })

        for invalid_host in (
            'https://api.example.test',
            'api.example.test/unexpected-path',
        ):
            with self.subTest(host=invalid_host):
                with self.assertRaisesRegex(RuntimeError, 'hostnames only'):
                    load_settings_with_environment({
                        **production_environment,
                        'DJANGO_ALLOWED_HOSTS': invalid_host,
                    })

    def test_production_proxy_trust_is_explicitly_configured(self):
        production_environment = {
            'DJANGO_ENV': 'production',
            'DJANGO_SECRET_KEY': 'test-only-key',
            'DJANGO_ALLOWED_HOSTS': 'api.example.test',
            'DATABASE_URL': 'postgresql://localhost/ven_test',
            'DJANGO_MEDIA_ROOT': '/srv/ven-app/shared/media',
        }
        untrusted_proxy_settings = load_settings_with_environment(
            production_environment,
        )
        self.assertTrue(untrusted_proxy_settings.SECURE_SSL_REDIRECT)
        self.assertIn(
            'https://api.example.test',
            untrusted_proxy_settings.CSRF_TRUSTED_ORIGINS,
        )
        self.assertNotIn(
            'http://api.example.test',
            untrusted_proxy_settings.CSRF_TRUSTED_ORIGINS,
        )
        self.assertFalse(
            hasattr(untrusted_proxy_settings, 'SECURE_PROXY_SSL_HEADER'),
        )

        trusted_proxy_settings = load_settings_with_environment({
            **production_environment,
            'DJANGO_TRUST_X_FORWARDED_PROTO': 'true',
        })
        self.assertEqual(
            trusted_proxy_settings.SECURE_PROXY_SSL_HEADER,
            ('HTTP_X_FORWARDED_PROTO', 'https'),
        )

    def test_production_rejects_insecure_or_malformed_allowed_origins(self):
        production_environment = {
            'DJANGO_ENV': 'production',
            'DJANGO_SECRET_KEY': 'test-only-key',
            'DJANGO_ALLOWED_HOSTS': 'api.example.test',
            'DATABASE_URL': 'postgresql://localhost/ven_test',
            'DJANGO_MEDIA_ROOT': '/srv/ven-app/shared/media',
        }
        for setting_name in (
            'DJANGO_CORS_ALLOWED_ORIGINS',
            'DJANGO_CSRF_TRUSTED_ORIGINS',
        ):
            for origin in (
                'http://api.example.test',
                'https://api.example.test/unexpected-path',
            ):
                with self.subTest(setting=setting_name, origin=origin):
                    with self.assertRaisesRegex(
                        RuntimeError,
                        'must contain only HTTPS origins',
                    ):
                        load_settings_with_environment({
                            **production_environment,
                            setting_name: origin,
                        })

    def test_production_uses_info_level_console_logging(self):
        settings_module = load_settings_with_environment({
            'DJANGO_ENV': 'production',
            'DJANGO_SECRET_KEY': 'test-only-key',
            'DJANGO_ALLOWED_HOSTS': 'api.example.test',
            'DATABASE_URL': 'postgresql://localhost/ven_test',
            'DJANGO_MEDIA_ROOT': '/srv/ven-app/shared/media',
        })

        self.assertEqual(settings_module.LOGGING['root']['level'], 'INFO')
        self.assertEqual(
            settings_module.LOGGING['root']['handlers'],
            ['console'],
        )

    def test_production_rejects_debug_logging(self):
        with self.assertRaisesRegex(RuntimeError, 'DEBUG logging is not allowed'):
            load_settings_with_environment({
                'DJANGO_ENV': 'production',
                'DJANGO_SECRET_KEY': 'test-only-key',
                'DJANGO_ALLOWED_HOSTS': 'api.example.test',
                'DATABASE_URL': 'postgresql://localhost/ven_test',
                'DJANGO_MEDIA_ROOT': '/srv/ven-app/shared/media',
                'DJANGO_LOG_LEVEL': 'DEBUG',
            })


class HealthCheckTests(TestCase):
    def test_health_check_reports_ready_when_database_is_available(self):
        response = self.client.get('/healthz/')

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {'status': 'ok', 'service': 'myapp'})

    @patch('myapp.urls.connection.cursor', side_effect=DatabaseError)
    def test_health_check_returns_generic_unavailable_response_on_database_error(
        self,
        _cursor,
    ):
        response = self.client.get('/healthz/')

        self.assertEqual(response.status_code, 503)
        self.assertEqual(
            response.json(),
            {'status': 'error', 'service': 'myapp'},
        )


class FeedbackAPITests(TestCase):
    def test_feedback_endpoint_accepts_submissions(self):
        payload = {
            'name': 'Ada',
            'email': 'ada@example.com',
            'category': 'bug',
            'message': 'The article page crashes when opened on low network.',
        }

        response = self.client.post('/api/feedback/', payload, content_type='application/json')

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.json()['status'], 'success')
        self.assertEqual(response.json()['data']['category'], 'bug')

    def test_feedback_api_sanitizes_submitted_html(self):
        response = self.client.post(
            '/api/feedback/',
            {
                'name': 'Ada',
                'email': 'ada@example.com',
                'category': 'bug',
                'message': '<p>Safe feedback</p><img src=x onerror=alert(1)>',
            },
            content_type='application/json',
        )

        self.assertEqual(response.status_code, 201, response.content)
        self.assertEqual(Feedback.objects.get().message, '<p>Safe feedback</p><img src="x">')

    def test_register_endpoint_creates_custom_user(self):
        payload = {
            'username': 'newuser',
            'email': 'newuser@example.com',
            'password': 'StrongPass123!',
            'password2': 'StrongPass123!',
        }

        response = self.client.post('/api/register/', payload, content_type='application/json')

        self.assertEqual(response.status_code, 201)
        self.assertTrue(CustomUser.objects.filter(username='newuser').exists())
        self.assertEqual(response.json()['user']['email'], 'newuser@example.com')

    def test_registration_rejects_short_and_numeric_passwords(self):
        self.client.defaults['REMOTE_ADDR'] = '192.0.2.84'
        for username, password in (
            ('short-password-user', 'Short123!'),
            ('numeric-password-user', '123456789012'),
        ):
            response = self.client.post(
                '/api/register/',
                {
                    'username': username,
                    'email': f'{username}@example.com',
                    'password': password,
                    'password2': password,
                },
                content_type='application/json',
            )
            self.assertEqual(response.status_code, 400)
            self.assertIn('password', response.json())

    def test_registration_uses_common_password_validator(self):
        serializer = RegisterSerializer()

        with self.assertRaises(ValidationError) as raised:
            serializer.validate({
                'username': 'unrelated-user',
                'email': '',
                'password': 'password',
                'password2': 'password',
            })

        self.assertTrue(
            any('too common' in str(message).lower() for message in raised.exception.detail['password'])
        )


class AnalyticsDashboardTests(TestCase):
    def test_ad_metrics_use_ad_reports_not_news_views(self):
        category = Category.objects.create(name='Advertising')
        article = Article.objects.create(
            title='Tracked story',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
            views_count=1000,
        )
        AnalyticsEvent.objects.create(
            article=article,
            category=category,
            event_type=AnalyticsEvent.EVENT_VIEW,
            event_value=1000,
            created_at=timezone.now(),
        )
        AdSenseReport.objects.create(impressions=42, clicks=7, earnings='12.50')

        payload = DashboardAnalyticsService.build_dashboard_payload(days=7)

        self.assertEqual(payload['ad_metrics']['total_ad_views'], 42)
        self.assertEqual(payload['ad_metrics']['total_ad_clicks'], 7)
        self.assertEqual(payload['ad_metrics']['ad_revenue'], 12.5)
        self.assertEqual(payload['ad_revenue_trend'][0]['ad_views'], 42)
        self.assertEqual(payload['ad_revenue_trend'][0]['revenue'], 12.5)
        self.assertEqual(payload['daily_activity'][0]['read_count'], 1000)

    def test_dashboard_service_builds_chart_ready_analytics(self):
        category = Category.objects.create(name='Business')
        article = Article.objects.create(
            title='Market Report',
            summary='Summary',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )
        author = CustomUser.objects.create_user(username='writer', password='secret123', role=CustomUser.ROLE_AUTHOR)

        AnalyticsEvent.objects.create(article=article, category=category, user=author, event_type=AnalyticsEvent.EVENT_VIEW, event_value=8, created_at=timezone.now())
        AnalyticsEvent.objects.create(article=article, category=category, user=author, event_type=AnalyticsEvent.EVENT_VIEW, event_value=7, created_at=timezone.now())
        AnalyticsEvent.objects.create(article=article, category=category, user=author, event_type=AnalyticsEvent.EVENT_SHARE, event_value=3, created_at=timezone.now())
        AnalyticsEvent.objects.create(article=article, category=category, user=author, event_type=AnalyticsEvent.EVENT_SEARCH, query_text='market report', created_at=timezone.now())
        AnalyticsEvent.objects.create(article=article, category=category, user=author, event_type=AnalyticsEvent.EVENT_PUBLISHED, created_at=timezone.now())

        payload = DashboardAnalyticsService.build_dashboard_payload(days=7)

        self.assertIn('daily_activity', payload)
        self.assertIn('category_breakdown', payload)
        self.assertIn('release_trends', payload)
        self.assertIn('most_shared_articles', payload)
        self.assertIn('top_search_terms', payload)
        self.assertGreaterEqual(payload['daily_activity'][0]['read_count'], 15)
        self.assertGreaterEqual(payload['most_shared_articles'][0]['share_count'], 3)
        self.assertGreaterEqual(len(payload['top_search_terms']), 1)

    def test_admin_analytics_endpoint_returns_aggregated_metrics(self):
        admin_user = CustomUser.objects.create_user(
            username='analyticsadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get('/api/admin/analytics/')

        self.assertEqual(response.status_code, 200)
        self.assertIn('daily_activity', response.json())
        self.assertIn('category_breakdown', response.json())
        self.assertIn('release_trends', response.json())
        self.assertIn('most_shared_articles', response.json())
        self.assertIn('top_search_terms', response.json())

    def test_admin_analytics_endpoint_supports_timeframe_filtering(self):
        admin_user = CustomUser.objects.create_user(
            username='analyticsfilter',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get('/api/admin/analytics/?timeframe=weekly')

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()['timeframe'], 'weekly')
        self.assertIn('daily_activity', response.json())
        self.assertTrue(len(response.json()['daily_activity']) >= 1)

        all_response = self.client.get('/api/admin/analytics/?timeframe=all')

        self.assertEqual(all_response.status_code, 200)
        self.assertEqual(all_response.json()['timeframe'], 'all')
        self.assertIn('daily_activity', all_response.json())
        self.assertTrue(len(all_response.json()['daily_activity']) >= 1)

    def test_admin_dashboard_metrics_endpoint_returns_real_values(self):
        admin_user = CustomUser.objects.create_user(
            username='metricsadmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        category = Category.objects.create(name='Business')
        article = Article.objects.create(
            title='Metrics Story',
            summary='Summary',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
            views_count=120,
        )
        AnalyticsEvent.objects.create(
            article=article,
            category=category,
            user=admin_user,
            event_type=AnalyticsEvent.EVENT_VIEW,
            event_value=120,
            created_at=timezone.now(),
        )

        response = self.client.get('/api/dashboard-metrics/')

        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertIn('active_readers', payload)
        self.assertIn('total_news', payload)
        self.assertIn('daily_ad_views', payload)
        self.assertIn('ad_revenue', payload)
        self.assertIn('ctr', payload)
        self.assertIn('cpm', payload)
        self.assertGreaterEqual(payload['total_news'], 1)

    def test_dashboard_service_builds_product_and_revenue_breakdown_data(self):
        category = Category.objects.create(name='Business')
        article_one = Article.objects.create(
            title='Alpha Report',
            summary='Summary',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
            views_count=120,
        )
        article_two = Article.objects.create(
            title='Beta Report',
            summary='Summary',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
            views_count=90,
        )
        article_three = Article.objects.create(
            title='Gamma Report',
            summary='Summary',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
            views_count=60,
        )

        AnalyticsEvent.objects.create(article=article_one, category=category, user=article_one.author, event_type=AnalyticsEvent.EVENT_VIEW, event_value=120, created_at=timezone.now())
        AnalyticsEvent.objects.create(article=article_two, category=category, user=article_two.author, event_type=AnalyticsEvent.EVENT_VIEW, event_value=90, created_at=timezone.now())
        AnalyticsEvent.objects.create(article=article_three, category=category, user=article_three.author, event_type=AnalyticsEvent.EVENT_VIEW, event_value=60, created_at=timezone.now())

        payload = DashboardAnalyticsService.build_dashboard_payload(days=30)

        self.assertIn('top_products', payload)
        self.assertIn('revenue_breakdown', payload)
        self.assertTrue(len(payload['top_products']) >= 3)
        self.assertGreater(payload['top_products'][0]['percent'], 0)
        self.assertGreater(len(payload['revenue_breakdown']), 0)

    def test_dashboard_service_builds_system_architecture_statuses(self):
        category = Category.objects.create(name='Business')
        article = Article.objects.create(
            title='System Overview',
            summary='Summary',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
            views_count=75,
        )
        AnalyticsEvent.objects.create(article=article, category=category, event_type=AnalyticsEvent.EVENT_VIEW, event_value=75, created_at=timezone.now())

        payload = DashboardAnalyticsService.build_dashboard_payload(days=7)

        self.assertIn('system_architecture', payload)
        self.assertTrue(any(node['name'] == 'Web' for node in payload['system_architecture']['nodes']))
        self.assertTrue(any(node['name'] == 'Mobile' for node in payload['system_architecture']['nodes']))
        self.assertTrue(any(node['name'] == 'API' for node in payload['system_architecture']['nodes']))
        self.assertTrue(any(node['name'] == 'POS' for node in payload['system_architecture']['nodes']))
        self.assertTrue(any(node['name'] == 'Inventory' for node in payload['system_architecture']['nodes']))
        self.assertTrue(any(node['name'] == 'Marketing' for node in payload['system_architecture']['nodes']))
        self.assertIn(payload['system_architecture']['nodes'][0]['status'], {'healthy', 'degraded'})

    def test_admin_dashboard_includes_ad_tracking_metrics(self):
        admin_user = CustomUser.objects.create_user(
            username='adtracker',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        payload = DashboardAnalyticsService.build_dashboard_payload(days=7)
        self.assertIn('ad_metrics', payload)
        self.assertIn('ad_revenue_trend', payload)
        self.assertGreaterEqual(payload['ad_metrics']['total_ad_views'], 0)

        response = self.client.get(admin_path())
        self.assertContains(response, 'News views')
        self.assertContains(response, 'Ad revenue')

    def test_dashboard_service_builds_live_customer_insights_and_news_labels(self):
        category = Category.objects.create(name='Business')
        article = Article.objects.create(
            title='Live Metrics Story',
            summary='Summary',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
            views_count=150,
        )
        user_one = CustomUser.objects.create_user(username='reader1', password='secret123', role=CustomUser.ROLE_SUBSCRIBER)
        user_two = CustomUser.objects.create_user(username='reader2', password='secret123', role=CustomUser.ROLE_SUBSCRIBER)
        AnalyticsEvent.objects.create(article=article, category=category, user=user_one, event_type=AnalyticsEvent.EVENT_VIEW, event_value=75, created_at=timezone.now())
        AnalyticsEvent.objects.create(article=article, category=category, user=user_two, event_type=AnalyticsEvent.EVENT_VIEW, event_value=75, created_at=timezone.now())
        AnalyticsEvent.objects.create(article=article, category=category, user=user_one, event_type=AnalyticsEvent.EVENT_SHARE, event_value=4, created_at=timezone.now())

        payload = DashboardAnalyticsService.build_dashboard_payload(days=7)

        self.assertIn('customer_insights', payload)
        self.assertIn('top_articles', payload)
        self.assertIn('readership_breakdown', payload)
        self.assertGreaterEqual(payload['customer_insights']['returning_users'], 0)
        self.assertGreaterEqual(payload['customer_insights']['avg_views_per_user'], 0)

        admin_user = CustomUser.objects.create_user(
            username='labeladmin',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.client.force_login(admin_user)

        response = self.client.get(admin_path())
        self.assertContains(response, 'Advertising tracking')
        self.assertContains(response, 'Top Stories')
        self.assertContains(response, 'Traffic / Readership Breakdown')

    def test_article_retrieval_tracks_live_view_event(self):
        category = Category.objects.create(name='Technology')
        article = Article.objects.create(
            title='Live view article',
            summary='Summary',
            content='Body',
            category=category,
            status=Article.STATUS_PUBLISHED,
            views_count=12,
        )

        response = self.client.get(f'/api/articles/{article.id}/')

        self.assertEqual(response.status_code, 200)
        article.refresh_from_db()
        self.assertGreater(article.views_count, 12)
        self.assertTrue(
            AnalyticsEvent.objects.filter(
                article=article,
                event_type=AnalyticsEvent.EVENT_VIEW,
            ).exists()
        )
