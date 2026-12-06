import json
import os
from datetime import timedelta
from threading import Lock

import firebase_admin
from django.db import transaction
from django.utils import timezone
from firebase_admin import credentials, messaging
from firebase_admin.exceptions import FirebaseError

from .models import (
    NotificationPreference,
    NotificationReceipt,
    NotificationTopicSubscription,
    PushDelivery,
    PushDevice,
    PushNotification,
)


class FirebaseConfigurationError(Exception):
    pass


_firebase_lock = Lock()


def _firebase_app():
    project_id = os.environ.get('FIREBASE_PROJECT_ID', '').strip()
    service_account_json = os.environ.get('FIREBASE_SERVICE_ACCOUNT_JSON', '').strip()
    if not project_id or not service_account_json:
        raise FirebaseConfigurationError(
            'FIREBASE_PROJECT_ID and FIREBASE_SERVICE_ACCOUNT_JSON must be configured.'
        )

    try:
        service_account = json.loads(service_account_json)
    except json.JSONDecodeError as error:
        raise FirebaseConfigurationError(
            'FIREBASE_SERVICE_ACCOUNT_JSON must contain valid service-account JSON.'
        ) from error

    if service_account.get('project_id') != project_id:
        raise FirebaseConfigurationError(
            'Firebase service-account project does not match FIREBASE_PROJECT_ID.'
        )

    with _firebase_lock:
        try:
            app = firebase_admin.get_app()
        except ValueError:
            try:
                certificate = credentials.Certificate(service_account)
                app = firebase_admin.initialize_app(
                    certificate,
                    {'projectId': project_id},
                )
            except (ValueError, KeyError) as error:
                raise FirebaseConfigurationError(
                    'Firebase service-account configuration is invalid.'
                ) from error

    if app.project_id != project_id:
        raise FirebaseConfigurationError(
            'Initialized Firebase app does not match FIREBASE_PROJECT_ID.'
        )
    return app


def _recipient_user_ids(notification):
    device_users = PushDevice.objects.filter(active=True).values('user_id')
    if notification.target_type == PushNotification.TARGET_USER:
        if notification.target_user_id is None:
            return []
        device_users = device_users.filter(user_id=notification.target_user_id)
    elif notification.target_type == PushNotification.TARGET_TOPIC:
        if not notification.topic:
            return []
        subscribed_ids = NotificationTopicSubscription.objects.filter(
            topic=notification.topic,
        ).values('user_id')
        device_users = device_users.filter(user_id__in=subscribed_ids)

    preferences = NotificationPreference.objects.filter(
        enabled=True,
        user_id__in=device_users,
    )
    if notification.target_type == PushNotification.TARGET_ARTICLE:
        preferences = preferences.filter(articles_enabled=True)
    elif notification.target_type != PushNotification.TARGET_TOPIC:
        preferences = preferences.filter(announcements_enabled=True)

    users_with_preferences = NotificationPreference.objects.filter(
        user_id__in=device_users,
    ).values('user_id')
    users_without_preferences = PushDevice.objects.filter(
        active=True,
        user_id__in=device_users,
    ).exclude(user_id__in=users_with_preferences).values_list('user_id', flat=True)
    return set(preferences.values_list('user_id', flat=True)) | set(
        users_without_preferences
    )


def _eligible_devices(notification):
    user_ids = _recipient_user_ids(notification)
    return PushDevice.objects.filter(
        active=True,
        user_id__in=user_ids,
    ).select_related('user').order_by('pk')


def _set_failed(notification, devices, error_code, error_message, sender):
    with transaction.atomic():
        notification = PushNotification.objects.select_for_update().get(
            pk=notification.pk,
        )
        for device in devices:
            PushDelivery.objects.update_or_create(
                notification=notification,
                device=device,
                defaults={
                    'status': PushDelivery.STATUS_FAILED,
                    'error_code': error_code[:100],
                    'error_message': error_message[:500],
                },
            )
        has_successes = notification.deliveries.filter(
            status=PushDelivery.STATUS_SENT,
        ).exists()
        notification.delivery_status = (
            PushNotification.DELIVERY_PARTIAL
            if has_successes
            else PushNotification.DELIVERY_FAILED
        )
        notification.is_sent = has_successes
        if not has_successes:
            notification.sent_at = None
        notification.delivery_error = error_message[:500]
        notification.delivery_started_at = None
        notification.sent_by = sender
        notification.save(update_fields=(
            'delivery_status',
            'is_sent',
            'sent_at',
            'delivery_error',
            'delivery_started_at',
            'sent_by',
        ))


def send_notification(notification, sender):
    if notification.target_type == PushNotification.TARGET_USER and not notification.target_user_id:
        raise ValueError('A user-specific notification requires a recipient.')
    if notification.target_type == PushNotification.TARGET_TOPIC and not notification.topic:
        raise ValueError('A topic notification requires a topic.')

    with transaction.atomic():
        notification = PushNotification.objects.select_for_update().get(pk=notification.pk)
        if notification.delivery_status == PushNotification.DELIVERY_SENT:
            return {'sent': 0, 'failed': 0, 'already_sent': True}

        now = timezone.now()
        if (
            notification.delivery_status == PushNotification.DELIVERY_SENDING
            and notification.delivery_started_at
            and notification.delivery_started_at > now - timedelta(minutes=10)
        ):
            return {'sent': 0, 'failed': 0, 'in_progress': True}

        devices = list(_eligible_devices(notification))
        successful_deliveries = notification.deliveries.filter(
            status=PushDelivery.STATUS_SENT,
        )
        previous_successes = set(
            successful_deliveries.filter(
                device__isnull=False,
            ).values_list('device_id', flat=True)
        )
        devices = [device for device in devices if device.pk not in previous_successes]

        if not devices:
            if successful_deliveries.exists():
                notification.delivery_status = PushNotification.DELIVERY_SENT
                notification.is_sent = True
                notification.sent_at = notification.sent_at or timezone.now()
                notification.delivery_error = ''
                notification.delivery_started_at = None
                notification.save(update_fields=(
                    'delivery_status',
                    'is_sent',
                    'sent_at',
                    'delivery_error',
                    'delivery_started_at',
                ))
                return {'sent': 0, 'failed': 0, 'already_sent': True}
            notification.delivery_status = PushNotification.DELIVERY_FAILED
            notification.is_sent = False
            notification.sent_at = None
            notification.delivery_error = (
                'No eligible registered devices for this notification.'
            )
            notification.delivery_started_at = None
            notification.sent_by = sender
            notification.save(update_fields=(
                'delivery_status',
                'is_sent',
                'sent_at',
                'delivery_error',
                'delivery_started_at',
                'sent_by',
            ))
            return {
                'sent': 0,
                'failed': 0,
                'error': 'no_active_devices',
            }

        notification.delivery_status = PushNotification.DELIVERY_SENDING
        notification.delivery_started_at = now
        notification.delivery_error = ''
        notification.sent_by = sender
        notification.save(update_fields=(
            'delivery_status',
            'delivery_started_at',
            'delivery_error',
            'sent_by',
        ))

    claimed_at = PushNotification.objects.values_list(
        'delivery_started_at',
        flat=True,
    ).get(pk=notification.pk)

    try:
        app = _firebase_app()
    except FirebaseConfigurationError:
        _set_failed(
            notification,
            devices,
            'firebase_not_configured',
            'Firebase Admin credentials are not configured.',
            sender,
        )
        return {
            'sent': 0,
            'failed': len(devices),
            'error': 'firebase_not_configured',
        }

    sent_count = 0
    failed_count = 0
    sent_user_ids = set()
    data = {
        'notification_id': str(notification.pk),
        'target_type': notification.target_type,
    }
    image_url = notification.image_url
    if notification.article_id:
        data.update({
            'type': 'article',
            'article_id': str(notification.article_id),
        })
        if not image_url:
            from .firebase_push import _article_image_url

            image_url = _article_image_url(notification.article_id)
    if image_url:
        from .firebase_push import validate_push_image_url

        try:
            image_url = validate_push_image_url(image_url)
        except ValueError:
            _set_failed(
                notification,
                devices,
                'invalid_image_url',
                'The notification image URL must be public HTTPS.',
                sender,
            )
            return {'sent': 0, 'failed': len(devices), 'error': 'invalid_image_url'}

    for start in range(0, len(devices), 500):
        batch = devices[start:start + 500]
        message = messaging.MulticastMessage(
            tokens=[device.token for device in batch],
            notification=messaging.Notification(
                title=notification.title,
                body=notification.body,
                image=image_url,
            ),
            data=data,
            android=messaging.AndroidConfig(
                priority='high',
                notification=messaging.AndroidNotification(
                    channel_id='news_updates_v2',
                    sound='default',
                ),
            ),
            apns=messaging.APNSConfig(
                headers={'apns-priority': '10'},
                payload=messaging.APNSPayload(
                    aps=messaging.Aps(
                        sound='default',
                        content_available=True,
                    ),
                ),
            ),
        )
        try:
            response = messaging.send_each_for_multicast(message, app=app)
        except FirebaseError as error:
            error_code = getattr(error, 'code', None) or type(error).__name__
            for device in batch:
                PushDelivery.objects.update_or_create(
                    notification=notification,
                    device=device,
                    defaults={
                        'status': PushDelivery.STATUS_FAILED,
                        'error_code': str(error_code)[:100],
                        'error_message': 'Firebase rejected the notification batch.',
                    },
                )
            failed_count += len(batch)
            continue

        for device, result in zip(batch, response.responses):
            if result.success:
                PushDelivery.objects.update_or_create(
                    notification=notification,
                    device=device,
                    defaults={
                        'status': PushDelivery.STATUS_SENT,
                        'message_id': result.message_id or '',
                        'error_code': '',
                        'error_message': '',
                    },
                )
                sent_count += 1
                sent_user_ids.add(device.user_id)
                continue

            error = result.exception
            error_code = getattr(error, 'code', None) or type(error).__name__
            PushDelivery.objects.update_or_create(
                notification=notification,
                device=device,
                defaults={
                    'status': PushDelivery.STATUS_FAILED,
                    'error_code': str(error_code)[:100],
                    'error_message': 'Firebase could not deliver to this device.',
                },
            )
            if isinstance(error, messaging.UnregisteredError):
                device.delete()
            failed_count += 1

    with transaction.atomic():
        notification = PushNotification.objects.select_for_update().get(
            pk=notification.pk,
        )
        if (
            notification.delivery_status != PushNotification.DELIVERY_SENDING
            or notification.delivery_started_at != claimed_at
        ):
            return {'sent': sent_count, 'failed': failed_count, 'claim_expired': True}

        NotificationReceipt.objects.bulk_create(
            [
                NotificationReceipt(user_id=user_id, notification=notification)
                for user_id in sent_user_ids
            ],
            ignore_conflicts=True,
        )
        successful_deliveries = notification.deliveries.filter(
            status=PushDelivery.STATUS_SENT,
        ).count()
        failed_deliveries = notification.deliveries.filter(
            status=PushDelivery.STATUS_FAILED,
        ).count()
        if successful_deliveries and failed_deliveries:
            notification.delivery_status = PushNotification.DELIVERY_PARTIAL
        elif successful_deliveries:
            notification.delivery_status = PushNotification.DELIVERY_SENT
        else:
            notification.delivery_status = PushNotification.DELIVERY_FAILED
        notification.is_sent = successful_deliveries > 0
        if successful_deliveries:
            notification.sent_at = notification.sent_at or timezone.now()
        else:
            notification.sent_at = None
        notification.delivery_error = (
            f'{failed_deliveries} device delivery(s) failed.'
            if failed_deliveries
            else ''
        )
        notification.delivery_started_at = None
        notification.save(update_fields=(
            'delivery_status',
            'is_sent',
            'sent_at',
            'delivery_error',
            'delivery_started_at',
        ))

    return {'sent': sent_count, 'failed': failed_count}
