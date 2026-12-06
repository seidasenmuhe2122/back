import logging
from urllib.parse import urlsplit

from firebase_admin import messaging
from firebase_admin.exceptions import FirebaseError
from google.api_core.exceptions import GoogleAPICallError

from .firebase_notifications import FirebaseConfigurationError, _firebase_app
from .models import Article, PushNotification


logger = logging.getLogger(__name__)


class PushDeliveryError(Exception):
    pass


def validate_push_image_url(image_url):
    if image_url is None or image_url == '':
        return None
    if not isinstance(image_url, str) or len(image_url) > 2048:
        raise ValueError('Notification image URL is invalid.')
    try:
        parsed_url = urlsplit(image_url)
    except ValueError as error:
        raise ValueError('Notification image URL is invalid.') from error
    if (
        parsed_url.scheme != 'https'
        or not parsed_url.hostname
        or parsed_url.username is not None
        or parsed_url.password is not None
    ):
        raise ValueError('Notification image URL must be public HTTPS.')
    return image_url


def _article_image_url(article_id, article=None):
    from firebase_admin import firestore

    try:
        article_document = (
            firestore.client(app=_firebase_app())
            .collection('news')
            .document(str(article_id))
            .get()
        )
    except (FirebaseConfigurationError, FirebaseError, GoogleAPICallError) as error:
        logger.warning(
            'Could not resolve Firestore image for article notification: %s',
            type(error).__name__,
        )
        article_document = None

    if article_document is not None and article_document.exists:
        article_data = article_document.to_dict() or {}
        if article_data.get('status') == 'published':
            try:
                image_url = validate_push_image_url(article_data.get('imageUrl'))
                if image_url:
                    return image_url
            except ValueError:
                logger.warning('Published Firestore article image URL is invalid.')

    if article is None:
        article = Article.objects.filter(pk=article_id).only(
            'cover_image',
            'image_url',
            'status',
        ).first()
    if article is None or article.status != Article.STATUS_PUBLISHED:
        return None
    candidates = [article.image_url]
    if article.cover_image:
        try:
            candidates.append(article.cover_image.url)
        except (NotImplementedError, ValueError):
            logger.warning('Django cover image is not a public HTTPS URL.')
    for candidate in candidates:
        try:
            image_url = validate_push_image_url(candidate)
        except (NotImplementedError, ValueError):
            continue
        if image_url:
            return image_url
    return None


def send_firebase_topic_notification(title, body, *, image_url=None, data=None):
    if not isinstance(title, str) or not title.strip():
        raise ValueError('Notification title is required.')
    if not isinstance(body, str) or not body.strip():
        raise ValueError('Notification body is required.')
    image_url = validate_push_image_url(image_url)
    message_data = {}
    for key, value in (data or {}).items():
        if not isinstance(key, str) or not isinstance(value, (str, int)):
            raise ValueError('Notification data must contain scalar values.')
        message_data[key] = str(value)
    try:
        return messaging.send(
            messaging.Message(
                topic='all',
                notification=messaging.Notification(
                    title=title.strip(),
                    body=body.strip(),
                    image=image_url,
                ),
                data=message_data,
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
            ),
            app=_firebase_app(),
        )
    except (FirebaseConfigurationError, FirebaseError, GoogleAPICallError, ValueError) as error:
        logger.error(
            'Public FCM topic delivery failed: %s',
            type(error).__name__,
        )
        raise PushDeliveryError('Firebase could not deliver the notification.') from error


def send_public_topic_notification(notification):
    if notification.target_type not in {
        PushNotification.TARGET_ALL,
        PushNotification.TARGET_ARTICLE,
    }:
        return None
    if notification.topic_sent_at is not None:
        return None

    image_url = notification.image_url
    data = {'notification_id': str(notification.pk)}
    if notification.target_type == PushNotification.TARGET_ARTICLE:
        if not notification.article_id:
            raise ValueError('An article notification requires an article ID.')
        article = Article.objects.filter(pk=notification.article_id).only(
            'cover_image',
            'image_url',
            'status',
        ).first()
        if article is None or article.status != Article.STATUS_PUBLISHED:
            raise ValueError('Only published articles can be sent as notifications.')
        data.update({
            'type': 'article',
            'article_id': str(notification.article_id),
        })
        if not image_url:
            image_url = _article_image_url(notification.article_id, article=article)
    else:
        data['type'] = 'announcement'

    return send_firebase_topic_notification(
        notification.title,
        notification.body,
        image_url=image_url,
        data=data,
    )
