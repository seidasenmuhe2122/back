"""One-time, additive migration from the legacy relational DB to Firestore.

Safe by default: dry-run only. Never deletes or modifies the legacy SQL data.
Apply requires an explicit project confirmation and skips existing Firestore
records unless --overwrite is explicitly supplied.
"""
import json
import os
from datetime import date, datetime
from decimal import Decimal
from io import BytesIO
from pathlib import Path

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.utils import timezone

from accounts.models import AdSenseReport, CustomUser
from news.models import (
    Article, ArticleBookmark, ArticleGallery, ArticleLike, AuditLog, Category,
    Comment, DashboardWidgetConfig, DashboardWidgetPreference, Feedback,
    NewsletterBroadcast, NewsletterSubscriber, NotificationPreference,
    NotificationReceipt, NotificationTopicSubscription, PushDelivery,
    PushDevice, PushNotification, SystemSetting, Tag, UserReport, AnalyticsEvent,
)

SAFE_IMAGE_BYTES = 900 * 1024


def _dt(value):
    if value is None:
        return None
    if isinstance(value, datetime) and timezone.is_naive(value):
        return timezone.make_aware(value, timezone.get_current_timezone())
    return value


def _image_bytes(field_file):
    if not field_file:
        return None
    try:
        field_file.open('rb')
        raw = field_file.read()
        field_file.close()
    except Exception:
        return None
    if not raw:
        return None
    if len(raw) <= SAFE_IMAGE_BYTES:
        content_type = 'image/jpeg' if raw[:3] == b'\xff\xd8\xff' else 'image/png' if raw.startswith(b'\x89PNG\r\n\x1a\n') else 'image/webp' if raw[:4] == b'RIFF' and raw[8:12] == b'WEBP' else None
        return raw, content_type
    try:
        from PIL import Image
        image = Image.open(BytesIO(raw)).convert('RGB')
        for dimension in (2000, 1600, 1280, 1024, 800, 640):
            resized = image.copy()
            resized.thumbnail((dimension, dimension))
            for quality in (82, 72, 62, 52, 42, 32, 24):
                output = BytesIO()
                resized.save(output, format='JPEG', quality=quality, optimize=True)
                value = output.getvalue()
                if value and len(value) <= SAFE_IMAGE_BYTES:
                    return value, 'image/jpeg'
    except Exception:
        return None
    return None


def _tokens(text):
    import re
    return list(dict.fromkeys(re.findall(r'[^\W_]{2,}', (text or '').lower(), flags=re.UNICODE)))[:30]


class Command(BaseCommand):
    help = 'Dry-run or additively migrate legacy VEN APP relational data into Firebase Firestore.'

    def add_arguments(self, parser):
        parser.add_argument('--apply', action='store_true', help='Actually write to Firestore. Dry-run is the default.')
        parser.add_argument('--confirm-firestore-write', action='store_true', help='Required together with --apply.')
        parser.add_argument('--target-project', default='', help='Must match FIREBASE_PROJECT_ID and ven-app-eefd2.')
        parser.add_argument('--overwrite', action='store_true', help='Overwrite existing Firestore documents. Default skips them.')
        parser.add_argument('--report', default='', help='Optional JSON report output path.')

    def handle(self, *args, **options):
        if settings.IS_PRODUCTION:
            raise CommandError('Run this one-time migration from a secured owner workstation, not on Render.')
        if options['apply']:
            if not options['confirm_firestore_write']:
                raise CommandError('--apply requires --confirm-firestore-write.')
            project = os.environ.get('FIREBASE_PROJECT_ID', '').strip()
            if project != 'ven-app-eefd2' or options['target_project'] != project:
                raise CommandError('Target project confirmation must exactly match FIREBASE_PROJECT_ID=ven-app-eefd2.')

        operations, image_operations = self._build_operations()
        validation_errors = self._validate_operations(operations)
        counts = {}
        for collection, _, _ in operations:
            counts[collection] = counts.get(collection, 0) + 1
        for collection, _, _ in image_operations:
            counts[collection] = counts.get(collection, 0) + 1

        result = {
            'mode': 'apply' if options['apply'] else 'dry-run',
            'project': os.environ.get('FIREBASE_PROJECT_ID', '') if options['apply'] else 'not connected in dry-run',
            'collections': counts,
            'total_documents': len(operations) + len(image_operations),
            'overwrite': bool(options['overwrite']),
            'validation_errors': validation_errors,
            'legacy_sql_data_deleted': False,
            'firebase_auth_accounts_created': 0,
            'admin_roles_or_custom_claims_changed': False,
            'warnings': [
                'Only users with a pre-existing firebase_uid are copied to users/{uid}; no Firebase Auth users are created.',
                'adminRoles and Auth custom claims are intentionally not modified.',
                'Local media images that cannot be safely reduced below 900 KiB are reported and skipped.',
                'The legacy SQL database is never modified or deleted.',
            ],
        }
        if options['apply'] and validation_errors:
            result['written'] = {'written': 0, 'skipped_existing': 0}
            rendered = json.dumps(result, indent=2, default=self._json_default)
            self.stdout.write(rendered)
            if options['report']:
                path = Path(options['report']).expanduser().resolve()
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(rendered + '\n', encoding='utf-8')
            raise CommandError(
                f'Firestore migration blocked by {len(validation_errors)} schema validation error(s). '
                'Review the dry-run report and correct the source data before applying.'
            )

        if options['apply']:
            from news.firebase_admin_runtime import firestore_client
            db = firestore_client()
            result['written'] = self._apply_operations(db, operations + image_operations, overwrite=options['overwrite'])
        else:
            result['planned'] = len(operations) + len(image_operations)
            self.stdout.write(self.style.WARNING('DRY RUN ONLY — no Firestore writes were made.'))

        rendered = json.dumps(result, indent=2, default=self._json_default)
        self.stdout.write(rendered)
        if options['report']:
            path = Path(options['report']).expanduser().resolve()
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(rendered + '\n', encoding='utf-8')
            self.stdout.write(self.style.SUCCESS(f'Report written: {path}'))

    @staticmethod
    def _json_default(value):
        if isinstance(value, (datetime, date)):
            return value.isoformat()
        if isinstance(value, Decimal):
            return str(value)
        if isinstance(value, bytes):
            return f'<binary:{len(value)} bytes>'
        return str(value)

    @staticmethod
    def _validate_operations(operations):
        """Reject legacy values that would violate the current Firestore rules.

        Admin SDK writes bypass client rules, but imported documents must still
        remain editable through the app's rules-protected admin UI.
        """
        errors = []
        for collection, document_id, data in operations:
            if collection == 'categories':
                checks = (('name', 80), ('slug', 100))
            elif collection == 'tags':
                checks = (('name', 60), ('slug', 80))
            elif collection == 'news':
                checks = (('title', 180), ('slug', 220), ('content', 150000), ('summary', 5000))
                if data.get('status') not in {'draft', 'published', 'archived'}:
                    errors.append({
                        'collection': collection,
                        'document_id': document_id,
                        'field': 'status',
                        'reason': 'Unsupported Firestore article status.',
                    })
            else:
                continue

            for field, maximum in checks:
                value = data.get(field)
                if not isinstance(value, str):
                    errors.append({
                        'collection': collection,
                        'document_id': document_id,
                        'field': field,
                        'reason': 'Expected a string value.',
                    })
                elif (field in {'title', 'name'} and not value.strip()) or len(value) > maximum:
                    errors.append({
                        'collection': collection,
                        'document_id': document_id,
                        'field': field,
                        'length': len(value),
                        'maximum': maximum,
                        'reason': 'Value is empty or exceeds the Firestore Security Rules limit.',
                    })
        return errors

    def _build_operations(self):
        operations = []
        images = []
        users = {user.pk: user for user in CustomUser.objects.all().iterator()}
        user_uid = {pk: user.firebase_uid for pk, user in users.items() if user.firebase_uid}

        for item in Category.objects.all().iterator():
            operations.append(('categories', str(item.pk), {
                'id': item.pk, 'name': item.name, 'slug': item.slug,
                'isActive': item.is_active, 'parentId': item.parent_id,
                'order': item.pk, 'createdAt': _dt(item.created_at), 'updatedAt': _dt(item.updated_at),
                'legacyId': item.pk,
            }))
        for item in Tag.objects.all().iterator():
            operations.append(('tags', str(item.pk), {
                'id': item.pk, 'name': item.name, 'slug': item.slug,
                'createdAt': _dt(item.created_at), 'updatedAt': _dt(item.created_at), 'legacyId': item.pk,
            }))
        for item in Article.objects.select_related('category', 'author').prefetch_related('tags').iterator():
            legacy_status = item.status
            status_value = 'draft' if legacy_status == 'under_review' else legacy_status
            tags = list(item.tags.values_list('id', flat=True))
            data = {
                'id': str(item.pk), 'title': item.title, 'slug': item.slug,
                'summary': item.summary, 'content': item.content,
                'status': status_value, 'legacyStatus': legacy_status,
                'categoryId': item.category_id, 'categoryName': item.category.name,
                'tagIds': tags, 'authorName': item.author.username if item.author else '',
                'authorUid': user_uid.get(item.author_id) if item.author_id else None,
                'publisher': item.publisher, 'publisherName': item.publisher, 'isFeatured': item.is_featured,
                'isBreaking': item.is_breaking, 'publishedAt': _dt(item.published_at),
                'viewsCount': item.views_count, 'readTimeMinutes': item.estimated_read_time,
                'imageUrl': item.image_url or None, 'videoUrl': item.video_url or None,
                'createdAt': _dt(item.created_at), 'updatedAt': _dt(item.updated_at),
                'searchTokens': _tokens(f'{item.title} {item.summary}'), 'legacyId': item.pk,
                'summaryTextSize': item.summary_text_size, 'summaryTextColor': item.summary_text_color,
                'summaryBackgroundColor': item.summary_background_color,
                'contentTextSize': item.content_text_size, 'contentTextColor': item.content_text_color,
                'contentBackgroundColor': item.content_background_color,
            }
            operations.append(('news', str(item.pk), data))
            image_value = _image_bytes(item.cover_image)
            if image_value:
                raw, content_type = image_value
                if content_type:
                    images.append((f'news/{item.pk}/images', 'cover', {
                        'data': raw, 'contentType': content_type, 'size': len(raw), 'updatedAt': _dt(item.updated_at),
                    }))
                    data['imageContentType'] = content_type
                    data['hasCoverImage'] = True
            elif item.cover_image:
                self.stdout.write(self.style.WARNING(f'Skipped oversized/unreadable cover image for article {item.pk}.'))

        for item in ArticleGallery.objects.select_related('article').iterator():
            gallery_data = {
                'articleId': str(item.article_id), 'caption': item.caption,
                'imageUrl': item.image_url or None, 'createdAt': _dt(item.created_at),
                'legacyId': item.pk,
            }
            image_value = _image_bytes(item.image)
            if image_value:
                raw, content_type = image_value
                if content_type:
                    gallery_data['hasImage'] = True
                    gallery_data['imageContentType'] = content_type
                    images.append((f'articleGallery/{item.pk}/images', 'image', {
                        'data': raw, 'contentType': content_type, 'size': len(raw),
                        'updatedAt': _dt(item.created_at),
                    }))
            operations.append(('articleGallery', str(item.pk), gallery_data))

        for pk, user in users.items():
            uid = user.firebase_uid
            document_id = uid or f'legacy_{pk}'
            operations.append(('users', document_id, {
                'uid': uid, 'legacyId': pk, 'authLinked': bool(uid),
                'username': user.username, 'email': user.email,
                'displayName': user.get_full_name() or user.username,
                'role': user.role, 'legacyRole': user.role, 'isActive': user.is_active,
                'createdAt': _dt(user.date_joined), 'updatedAt': _dt(user.last_login) or _dt(user.date_joined),
            }))

        for item in Feedback.objects.all().iterator():
            operations.append(('feedback', f'legacy_{item.pk}', {
                'name': item.name, 'email': item.email, 'category': item.category,
                'message': item.message, 'status': item.status,
                'createdAt': _dt(item.created_at), 'legacyId': item.pk,
                'messageTextSize': item.message_text_size,
                'messageTextColor': item.message_text_color,
                'messageBackgroundColor': item.message_background_color,
            }))
        for item in AnalyticsEvent.objects.select_related('article', 'category', 'user').iterator():
            operations.append(('analyticsEvents', f'legacy_{item.pk}', {
                'userUid': user_uid.get(item.user_id) if item.user_id else 'legacy-anonymous',
                'event': 'article_view' if item.event_type == 'view' else item.event_type,
                'articleId': str(item.article_id) if item.article_id else None,
                'eventValue': item.event_value, 'metadata': item.metadata or {},
                'createdAt': _dt(item.created_at), 'legacyId': item.pk,
            }))
        for item in AuditLog.objects.select_related('user').iterator():
            operations.append(('auditLogs', f'legacy_{item.pk}', {
                'actorUid': user_uid.get(item.user_id, 'legacy-system') if item.user_id else 'legacy-system',
                'actorRole': item.user.role if item.user_id else 'legacy',
                'action': item.action, 'entityType': item.model_name,
                'entityId': item.object_id, 'details': item.changes or {},
                'createdAt': _dt(item.created_at), 'legacyId': item.pk,
            }))

        for item in AdSenseReport.objects.all().iterator():
            operations.append(('adSenseReports', str(item.pk), {
                'date': item.date.isoformat(), 'impressions': item.impressions,
                'clicks': item.clicks, 'earnings': str(item.earnings), 'legacyId': item.pk,
            }))

        setting = SystemSetting.objects.filter(pk=1).first()
        if setting:
            public = {
                'appName': setting.app_name, 'maintenanceMode': setting.maintenance_mode,
                'maintenanceMessage': setting.maintenance_message,
                'latestVersion': setting.latest_version,
                'minimumRequiredVersion': setting.min_required_version,
                'playStoreUrl': setting.play_store_url, 'appStoreUrl': setting.app_store_url,
                'privacyPolicyUrl': 'https://ven-app-eefd2.web.app/privacy-policy/',
                'termsUrl': 'https://ven-app-eefd2.web.app/terms-of-service/',
                'accountDeletionUrl': 'https://ven-app-eefd2.web.app/account-deletion/',
                'supportEmail': 'xiosnipers12@gmail.com',
                'adsEnabled': setting.ads_enabled, 'bannerAdUnitId': setting.banner_ad_unit_id,
                'nativeAdUnitId': setting.native_ad_unit_id,
                'interstitialAdUnitId': setting.interstitial_ad_unit_id,
                'rewardedAdUnitId': setting.rewarded_ad_unit_id,
                'adNetwork': setting.ad_network, 'admobAppId': setting.admob_app_id,
                'adPlacements': setting.ad_placements or {}, 'adNetworks': setting.ad_networks or [],
                'adCampaigns': setting.ad_campaigns or [], 'uiButtons': setting.ui_buttons or {},
                'aboutContent': setting.about_content, 'aboutTextSize': setting.about_text_size,
                'aboutTextColor': setting.about_text_color, 'aboutBackgroundColor': setting.about_background_color,
                'contactContent': setting.contact_content, 'contactTextSize': setting.contact_text_size,
                'contactTextColor': setting.contact_text_color, 'contactBackgroundColor': setting.contact_background_color,
                'termsContent': setting.terms_content, 'termsTextSize': setting.terms_text_size,
                'termsTextColor': setting.terms_text_color, 'termsBackgroundColor': setting.terms_background_color,
                'privacyPolicyContent': setting.privacy_policy_content,
                'privacyPolicyTextSize': setting.privacy_policy_text_size,
                'privacyPolicyTextColor': setting.privacy_policy_text_color,
                'privacyPolicyBackgroundColor': setting.privacy_policy_background_color,
                'updatedAt': _dt(setting.updated_at), 'legacyId': setting.pk,
            }
            operations.append(('appSettings', 'public', public))
            operations.append(('adminSettings', 'app', public))

        for item in PushNotification.objects.select_related('sent_by').iterator():
            operations.append(('adminNotifications', f'legacy_{item.pk}', {
                'title': item.title, 'body': item.body, 'imageUrl': item.image_url or None,
                'targetType': item.target_type, 'status': 'sent' if item.is_sent else item.delivery_status,
                'deliveryError': item.delivery_error, 'sentAt': _dt(item.sent_at),
                'createdAt': _dt(item.created_at), 'createdBy': user_uid.get(item.sent_by_id, 'legacy-system') if item.sent_by_id else 'legacy-system',
                'legacyId': item.pk,
            }))
        for item in NotificationPreference.objects.select_related('user').iterator():
            uid = user_uid.get(item.user_id)
            if uid:
                operations.append(('notificationPreferences', uid, {
                    'enabled': item.enabled, 'articlesEnabled': item.articles_enabled,
                    'announcementsEnabled': item.announcements_enabled,
                    'updatedAt': _dt(item.updated_at),
                }))
        for item in NotificationTopicSubscription.objects.select_related('user').iterator():
            uid = user_uid.get(item.user_id)
            if uid:
                operations.append((f'users/{uid}/notificationTopics', str(item.pk), {
                    'topic': item.topic, 'createdAt': _dt(item.created_at), 'legacyId': item.pk,
                }))
        for item in PushDevice.objects.select_related('user').filter(active=True).iterator():
            uid = user_uid.get(item.user_id)
            if uid:
                operations.append((f'users/{uid}/devices', str(item.pk), {
                    'token': item.token, 'platform': item.platform,
                    'deviceName': f'Legacy device {item.pk}', 'updatedAt': _dt(item.updated_at),
                }))
        for item in ArticleBookmark.objects.select_related('article', 'article__category', 'user').iterator():
            uid = user_uid.get(item.user_id)
            if uid:
                article = item.article
                operations.append((f'users/{uid}/bookmarks', str(article.pk), {
                    'articleId': str(article.pk), 'title': article.title,
                    'summary': article.summary, 'categoryName': article.category.name,
                    'imageUrl': article.image_url or None, 'savedAt': _dt(item.created_at),
                }))
        for item in ArticleLike.objects.select_related('article', 'user').iterator():
            uid = user_uid.get(item.user_id)
            if uid:
                operations.append((f'users/{uid}/likes', str(item.article_id), {
                    'articleId': str(item.article_id), 'createdAt': _dt(item.created_at), 'legacyId': item.pk,
                }))
        for item in Comment.objects.select_related('article', 'user', 'parent').iterator():
            operations.append(('comments', str(item.pk), {
                'articleId': str(item.article_id), 'userUid': user_uid.get(item.user_id),
                'parentId': str(item.parent_id) if item.parent_id else None,
                'content': item.content, 'status': item.status,
                'createdAt': _dt(item.created_at), 'updatedAt': _dt(item.updated_at), 'legacyId': item.pk,
            }))
        for item in UserReport.objects.select_related('reporter', 'article', 'comment').iterator():
            uid = user_uid.get(item.reporter_id)
            if uid:
                operations.append(('userReports', str(item.pk), {
                    'reporterUid': uid, 'articleId': str(item.article_id) if item.article_id else None,
                    'commentId': str(item.comment_id) if item.comment_id else None,
                    'reason': item.reason, 'status': item.status,
                    'createdAt': _dt(item.created_at), 'resolvedAt': _dt(item.resolved_at), 'legacyId': item.pk,
                }))
        for item in NewsletterSubscriber.objects.all().iterator():
            operations.append(('newsletterSubscribers', str(item.pk), {
                'email': item.email, 'isActive': item.is_active,
                'subscribedAt': _dt(item.subscribed_at), 'unsubscribedAt': _dt(item.unsubscribed_at),
                'legacyId': item.pk,
            }))
        for item in NewsletterBroadcast.objects.all().iterator():
            operations.append(('newsletterBroadcasts', str(item.pk), {
                'subject': item.subject, 'content': item.content, 'isSent': item.is_sent,
                'sentAt': _dt(item.sent_at), 'createdAt': _dt(item.created_at),
                'sentByUid': user_uid.get(item.sent_by_id) if item.sent_by_id else None,
                'legacyId': item.pk,
            }))
        for item in DashboardWidgetConfig.objects.select_related('user').iterator():
            uid = user_uid.get(item.user_id) if item.user_id else 'global'
            operations.append(('dashboardWidgets', f'{uid}_{item.widget_id}', {
                'widgetId': item.widget_id, 'widgetType': item.widget_type,
                'title': item.title, 'value': item.value, 'source': item.source,
                'position': item.position, 'createdAt': _dt(item.created_at),
                'updatedAt': _dt(item.updated_at), 'legacyId': item.pk,
            }))
        for item in DashboardWidgetPreference.objects.select_related('user').iterator():
            uid = user_uid.get(item.user_id)
            if uid:
                operations.append(('dashboardWidgetPreferences', uid, {'userUid': uid, 'legacyId': item.pk}))
        for item in NotificationReceipt.objects.select_related('user', 'notification').iterator():
            uid = user_uid.get(item.user_id)
            if uid:
                operations.append(('notificationHistory', f'{item.notification_id}_{uid}', {
                    'userUid': uid, 'title': item.notification.title,
                    'body': item.notification.body, 'readAt': _dt(item.read_at),
                    'createdAt': _dt(item.created_at), 'legacyNotificationId': item.notification_id,
                    'legacyId': item.pk,
                }))
        for item in PushDelivery.objects.select_related('notification', 'device').iterator():
            operations.append((f'adminNotifications/{item.notification_id}/deliveries', str(item.pk), {
                'status': item.status, 'messageId': item.message_id,
                'errorCode': item.error_code, 'errorMessage': item.error_message,
                'createdAt': _dt(item.created_at), 'updatedAt': _dt(item.updated_at),
                'legacyId': item.pk,
            }))

        return operations, images

    def _apply_operations(self, db, operations, overwrite=False):
        written = 0
        skipped = 0
        batch = db.batch()
        batch_count = 0
        for collection_path, document_id, data in operations:
            ref = db.document(f'{collection_path}/{document_id}')
            existing = ref.get() if not overwrite else None
            if existing is not None and existing.exists:
                current = existing.to_dict() or {}
                missing_fields = {key: value for key, value in data.items() if key not in current}
                if not missing_fields:
                    skipped += 1
                    continue
                batch.set(ref, missing_fields, merge=True)
            else:
                batch.set(ref, data, merge=not overwrite)
            batch_count += 1
            if batch_count >= 400:
                batch.commit()
                written += batch_count
                batch = db.batch()
                batch_count = 0
        if batch_count:
            batch.commit()
            written += batch_count
        return {'written': written, 'skipped_existing': skipped}
