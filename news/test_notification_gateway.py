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
        self.assertEqual(message.android.priority, 'high')
        self.assertEqual(message.android.notification.channel_id, 'news_updates_v2')
        self.assertEqual(message.android.notification.sound, 'default')
        self.assertEqual(message.apns.headers['apns-priority'], '10')
        self.assertEqual(message.apns.payload.aps.sound, 'default')
