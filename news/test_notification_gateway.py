from types import SimpleNamespace
from unittest.mock import MagicMock, patch

from django.test import SimpleTestCase
from django.urls import resolve
from rest_framework.test import APIRequestFactory, force_authenticate

from .notification_gateway import NotificationGatewayView


class NotificationGatewayChannelTests(SimpleTestCase):
    def test_mobile_notification_route_resolves_to_stateless_gateway(self):
        match = resolve('/api/v1/admin/notifications/')

        self.assertIs(match.func.view_class, NotificationGatewayView)

    @patch('news.notification_gateway.messaging.send', return_value='message-id')
    @patch('news.notification_gateway.firebase_app', return_value=object())
    @patch('news.notification_gateway._claim_rate_limit', return_value=True)
    @patch('news.notification_gateway._claim_campaign', return_value='claimed')
    @patch('news.notification_gateway.firestore_client')
    def test_push_uses_audible_high_importance_android_channel(
        self,
        firestore_client,
        _claim_campaign,
        _claim_rate_limit,
        _firebase_app,
        send,
    ):
        factory = APIRequestFactory()
        request = factory.post(
            '/api/v1/admin/notifications/',
            {
                'title': 'New announcement',
                'body': 'A new update is available.',
                'link_url': 'https://example.com/news',
                'idempotency_key': 'a' * 32,
            },
            format='json',
        )
        force_authenticate(
            request,
            user=SimpleNamespace(
                uid='superadmin-1',
                pk='superadmin-1',
                is_authenticated=True,
            ),
        )
        firestore_client.return_value = MagicMock()

        response = NotificationGatewayView.as_view()(request)

        self.assertEqual(response.status_code, 201)
        message = send.call_args.args[0]
        self.assertEqual(message.notification.title, 'New announcement')
        self.assertEqual(message.notification.body, 'A new update is available.')
        self.assertEqual(message.data['link_url'], 'https://example.com/news')
        self.assertEqual(message.android.priority, 'high')
        self.assertEqual(message.android.notification.channel_id, 'news_updates_v2')
        self.assertEqual(message.android.notification.sound, 'default')
        self.assertEqual(message.apns.headers['apns-priority'], '10')
        self.assertEqual(message.apns.payload.aps.sound, 'default')

    def test_push_rejects_non_https_tap_through_links(self):
        request = APIRequestFactory().post(
            '/api/v1/admin/notifications/',
            {
                'title': 'New announcement',
                'body': 'A new update is available.',
                'link_url': 'javascript:alert(1)',
                'idempotency_key': 'b' * 32,
            },
            format='json',
        )
        force_authenticate(
            request,
            user=SimpleNamespace(
                uid='superadmin-1',
                pk='superadmin-1',
                is_authenticated=True,
            ),
        )

        response = NotificationGatewayView.as_view()(request)

        self.assertEqual(response.status_code, 400)
        self.assertIn('link_url', response.data)

    @patch('news.notification_gateway.firestore_client')
    def test_delete_clears_only_completed_history(self, firestore_client):
        sent = MagicMock(reference='sent-reference')
        sent.to_dict.return_value = {'status': 'sent'}
        failed = MagicMock(reference='failed-reference')
        failed.to_dict.return_value = {'status': 'failed'}
        sending = MagicMock(reference='sending-reference')
        sending.to_dict.return_value = {'status': 'sending'}
        pending = MagicMock(reference='pending-reference')
        pending.to_dict.return_value = {'status': 'pending'}

        db = MagicMock()
        collection = db.collection.return_value
        collection.stream.return_value = [sent, failed, sending, pending]
        batch = db.batch.return_value
        firestore_client.return_value = db

        request = APIRequestFactory().delete('/api/v1/admin/notifications/')
        force_authenticate(
            request,
            user=SimpleNamespace(
                uid='superadmin-1',
                pk='superadmin-1',
                is_authenticated=True,
            ),
        )

        response = NotificationGatewayView.as_view()(request)

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, {'deleted_count': 2})
        self.assertEqual(
            [call.args[0] for call in batch.delete.call_args_list],
            ['sent-reference', 'failed-reference'],
        )
        batch.commit.assert_called_once_with()
