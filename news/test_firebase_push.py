from types import SimpleNamespace
from unittest.mock import patch

from django.test import TestCase

from accounts.models import CustomUser
from .admin import send_admin_notification
from .firebase_notifications import send_notification
from .firebase_push import send_public_topic_notification
from .models import Article, Category, PushDevice, PushNotification


class FirebasePushImageTests(TestCase):
    def setUp(self):
        self.sender = CustomUser.objects.create_user(
            username='pushimagesender',
            password='secret123',
            role=CustomUser.ROLE_SUPERADMIN,
        )
        self.recipient = CustomUser.objects.create_user(
            username='pushimagerecipient',
            password='secret123',
        )
        category = Category.objects.create(name='Push image tests')
        self.article = Article.objects.create(
            title='Published image article',
            content='Article content',
            category=category,
            status=Article.STATUS_PUBLISHED,
        )
        self.image_url = (
            'https://ven-app-4g3p.onrender.com/api/v1/articles/'
            f'{self.article.pk}/image/?v=release-image'
        )

    @patch('news.firebase_push._firebase_app', return_value=object())
    @patch('news.firebase_push.messaging.send', return_value='topic-message-id')
    def test_public_article_topic_includes_image_and_article_navigation(
        self,
        send,
        _firebase_app,
    ):
        notification = PushNotification.objects.create(
            title='New article',
            body='Read the story.',
            target_type=PushNotification.TARGET_ARTICLE,
            article_id=self.article.pk,
            image_url=self.image_url,
        )

        message_id = send_public_topic_notification(notification)

        message = send.call_args.args[0]
        self.assertEqual(message_id, 'topic-message-id')
        self.assertEqual(message.topic, 'all')
        self.assertEqual(message.notification.title, 'New article')
        self.assertEqual(message.notification.body, 'Read the story.')
        self.assertEqual(message.notification.image, self.image_url)
        self.assertEqual(message.data['article_id'], str(self.article.pk))
        self.assertEqual(message.android.priority, 'high')
        self.assertEqual(
            message.android.notification.channel_id,
            'news_updates_v2',
        )
        self.assertEqual(message.android.notification.sound, 'default')
        self.assertEqual(message.apns.headers['apns-priority'], '10')
        self.assertEqual(message.apns.payload.aps.sound, 'default')

    @patch('news.firebase_push._firebase_app', return_value=object())
    @patch('news.firebase_push.messaging.send')
    def test_public_push_rejects_non_https_image_before_sending(
        self,
        send,
        _firebase_app,
    ):
        notification = PushNotification.objects.create(
            title='New article',
            body='Read the story.',
            target_type=PushNotification.TARGET_ARTICLE,
            article_id=self.article.pk,
            image_url='http://images.example.test/article.jpg',
        )

        with self.assertRaises(ValueError):
            send_public_topic_notification(notification)

        send.assert_not_called()

    @patch('news.firebase_notifications._firebase_app', return_value=object())
    @patch('news.firebase_notifications.messaging.send_each_for_multicast')
    def test_registered_device_notification_includes_image(
        self,
        send_each,
        _firebase_app,
    ):
        PushDevice.objects.create(
            user=self.recipient,
            token='push-image-device-token',
            platform=PushDevice.PLATFORM_ANDROID,
        )
        notification = PushNotification.objects.create(
            title='Private update',
            body='Read the update.',
            target_type=PushNotification.TARGET_USER,
            target_user=self.recipient,
            image_url=self.image_url,
        )
        send_each.return_value = SimpleNamespace(
            responses=[SimpleNamespace(success=True, message_id='device-message-id')],
        )

        send_notification(notification, self.sender)

        message = send_each.call_args.args[0]
        self.assertEqual(message.notification.image, self.image_url)
        self.assertEqual(message.android.priority, 'high')
        self.assertEqual(
            message.android.notification.channel_id,
            'news_updates_v2',
        )
        self.assertEqual(message.android.notification.sound, 'default')
        self.assertEqual(message.apns.headers['apns-priority'], '10')
        self.assertEqual(message.apns.payload.aps.sound, 'default')

    @patch('news.admin.send_public_topic_notification', return_value='topic-id')
    @patch(
        'news.admin.send_notification',
        return_value={'sent': 0, 'failed': 0, 'error': 'no_active_devices'},
    )
    def test_admin_broadcast_succeeds_for_topic_subscribers_without_device_rows(
        self,
        _send_notification,
        send_topic,
    ):
        notification = PushNotification.objects.create(
            title='Public update',
            body='A new announcement.',
            target_type=PushNotification.TARGET_ALL,
            image_url=self.image_url,
        )

        result = send_admin_notification(notification, self.sender)

        notification.refresh_from_db()
        self.assertTrue(result['topic_sent'])
        self.assertEqual(notification.delivery_status, PushNotification.DELIVERY_SENT)
        self.assertIsNotNone(notification.topic_sent_at)
        send_topic.assert_called_once_with(notification)
