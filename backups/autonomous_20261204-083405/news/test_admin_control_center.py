import json
from types import SimpleNamespace
from unittest.mock import patch

from django.test import TestCase

from .models import Article, Category, Feedback, SystemSetting


class FirebaseAdminControlCenterTests(TestCase):
    def setUp(self):
        self.category = Category.objects.create(name='World', is_active=True)
        self.principal = SimpleNamespace(
            uid='test-superadmin',
            pk='test-superadmin',
            username='test-superadmin',
            is_authenticated=True,
            is_active=True,
            is_superadmin=True,
        )

    def authorize(self):
        return patch(
            'news.views.FirebaseSuperAdminAuthentication.authenticate',
            return_value=(self.principal, {'uid': 'test-superadmin'}),
        )

    def test_article_create_and_publish_uses_canonical_sql_article(self):
        with self.authorize():
            response = self.client.post(
                '/api/v1/admin/firebase-articles/',
                data=json.dumps({
                    'title': 'Admin story',
                    'summary': 'Summary',
                    'content': '<p>Body</p>',
                    'categoryId': self.category.id,
                    'status': 'published',
                }),
                content_type='application/json',
                HTTP_AUTHORIZATION='Bearer test-token',
            )

        self.assertEqual(response.status_code, 201)
        article_id = int(response.json()['id'])
        article = Article.objects.get(pk=article_id)
        self.assertEqual(article.status, Article.STATUS_PUBLISHED)
        self.assertEqual(article.category, self.category)

    def test_category_delete_is_blocked_when_articles_exist(self):
        Article.objects.create(
            title='Existing',
            slug='existing',
            summary='Summary',
            content='Body',
            category=self.category,
        )
        with self.authorize():
            response = self.client.delete(
                f'/api/v1/admin/categories/{self.category.id}/',
                HTTP_AUTHORIZATION='Bearer test-token',
            )
        self.assertEqual(response.status_code, 409)
        self.assertTrue(Category.objects.filter(pk=self.category.id).exists())

    def test_feedback_moderation_persists_status(self):
        feedback = Feedback.objects.create(
            name='Reader',
            email='reader@example.com',
            category=Feedback.CATEGORY_BUG,
            message='Broken link',
        )
        with self.authorize():
            response = self.client.patch(
                f'/api/v1/admin/feedback/{feedback.id}/',
                data=json.dumps({'status': Feedback.STATUS_RESOLVED}),
                content_type='application/json',
                HTTP_AUTHORIZATION='Bearer test-token',
            )
        self.assertEqual(response.status_code, 200)
        feedback.refresh_from_db()
        self.assertEqual(feedback.status, Feedback.STATUS_RESOLVED)
        self.assertIsNotNone(feedback.resolved_at)


    def test_firebase_superadmin_can_read_admob_configuration(self):
        setting = SystemSetting.get_instance()
        setting.admob_app_id = 'ca-app-pub-1234567890123456~1234567890'
        setting.banner_ad_unit_id = 'ca-app-pub-1234567890123456/1234567890'
        setting.save()

        with self.authorize():
            response = self.client.get(
                '/api/v1/admin/settings/',
                HTTP_AUTHORIZATION='Bearer test-token',
            )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()['admob_app_id'], setting.admob_app_id)
        self.assertEqual(response.json()['banner_ad_unit_id'], setting.banner_ad_unit_id)

    def test_firebase_superadmin_can_update_admob_placement_ids(self):
        payload = {
            'ads_enabled': True,
            'banner_ad_unit_id': 'ca-app-pub-1234567890123456/1234567890',
            'native_ad_unit_id': 'ca-app-pub-1234567890123456/1234567891',
        }
        with self.authorize():
            response = self.client.patch(
                '/api/v1/admin/settings/',
                data=json.dumps(payload),
                content_type='application/json',
                HTTP_AUTHORIZATION='Bearer test-token',
            )

        self.assertEqual(response.status_code, 200)
        setting = SystemSetting.get_instance()
        self.assertTrue(setting.ads_enabled)
        self.assertEqual(setting.banner_ad_unit_id, payload['banner_ad_unit_id'])
        self.assertEqual(setting.native_ad_unit_id, payload['native_ad_unit_id'])

    def test_admin_article_endpoint_rejects_missing_authorization(self):
        response = self.client.post(
            '/api/v1/admin/firebase-articles/',
            data=json.dumps({
                'title': 'Unauthorized',
                'summary': 'Summary',
                'content': 'Body',
                'categoryId': self.category.id,
            }),
            content_type='application/json',
        )
        self.assertIn(response.status_code, (401, 403))
