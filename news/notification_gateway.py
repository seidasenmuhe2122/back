"""The only mobile application API retained on Render: trusted FCM delivery."""
import logging
import re
import uuid
from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from urllib.parse import urlsplit

from django.utils.decorators import method_decorator
from django.views.decorators.csrf import csrf_exempt
from firebase_admin import auth as firebase_auth, messaging
from firebase_admin.exceptions import FirebaseError
from google.api_core.exceptions import GoogleAPICallError
from rest_framework import permissions, status
from rest_framework.authentication import BaseAuthentication, get_authorization_header
from rest_framework.exceptions import APIException, AuthenticationFailed, ValidationError
from rest_framework.parsers import JSONParser
from rest_framework.response import Response
from rest_framework.views import APIView
from firebase_admin import firestore
from google.cloud.firestore_v1.transaction import transactional

from .firebase_admin_runtime import FirebaseGatewayConfigurationError, firebase_app, firestore_client

logger = logging.getLogger(__name__)


class GatewayUnavailable(APIException):
    status_code = status.HTTP_503_SERVICE_UNAVAILABLE
    default_detail = 'The notification service is temporarily unavailable.'
    default_code = 'notification_gateway_unavailable'


class FirebaseSuperAdminAuthentication(BaseAuthentication):
    def authenticate_header(self, request):
        return 'Bearer'

    def authenticate(self, request):
        parts = get_authorization_header(request).split()
        if not parts or parts[0].lower() != b'bearer':
            return None
        if len(parts) != 2:
            raise AuthenticationFailed('Invalid Firebase ID token.')
        try:
            token = parts[1].decode('ascii')
            app = firebase_app()
            claims = firebase_auth.verify_id_token(token, app=app, check_revoked=True)
        except FirebaseGatewayConfigurationError as error:
            raise GatewayUnavailable() from error
        except (UnicodeError, ValueError, firebase_auth.InvalidIdTokenError, firebase_auth.ExpiredIdTokenError, firebase_auth.RevokedIdTokenError, firebase_auth.UserDisabledError) as error:
            raise AuthenticationFailed('The Firebase ID token is invalid or expired.') from error
        except FirebaseError as error:
            logger.warning('Firebase token verification failed (%s).', type(error).__name__)
            raise GatewayUnavailable() from error

        uid = claims.get('uid')
        if not isinstance(uid, str) or not uid or claims.get('email_verified') is not True or claims.get('role') != 'superadmin':
            raise AuthenticationFailed('A verified Super Admin account is required.')
        try:
            role_doc = firestore_client().collection('adminRoles').document(uid).get()
        except (FirebaseError, GoogleAPICallError, FirebaseGatewayConfigurationError) as error:
            logger.warning('Firestore role verification failed (%s).', type(error).__name__)
            raise GatewayUnavailable() from error
        role = role_doc.to_dict() if role_doc.exists else None
        if not isinstance(role, dict) or role.get('role') != 'superadmin' or role.get('active') is False:
            raise AuthenticationFailed('The Firebase Super Admin role is not active.')
        return SimpleNamespace(uid=uid, pk=uid, id=uid, is_authenticated=True), claims


def _safe_image_url(value):
    if value in (None, ''):
        return None
    if not isinstance(value, str) or len(value) > 2048:
        raise ValidationError({'image_url': 'Notification image URL is invalid.'})
    try:
        parsed = urlsplit(value)
    except ValueError as error:
        raise ValidationError({'image_url': 'Notification image URL is invalid.'}) from error
    if parsed.scheme != 'https' or not parsed.hostname or parsed.username is not None or parsed.password is not None:
        raise ValidationError({'image_url': 'Notification image URL must be public HTTPS.'})
    return value


def _safe_link_url(value):
    if value in (None, ''):
        return None
    if not isinstance(value, str) or len(value) > 2048:
        raise ValidationError({'link_url': 'Notification link URL is invalid.'})
    try:
        parsed = urlsplit(value)
    except ValueError as error:
        raise ValidationError({'link_url': 'Notification link URL is invalid.'}) from error
    if parsed.scheme != 'https' or not parsed.hostname or parsed.username is not None or parsed.password is not None:
        raise ValidationError({'link_url': 'Notification link URL must use HTTPS.'})
    return value


def _claim_campaign(db, ref, payload, actor_uid):
    transaction = db.transaction()
    now = datetime.now(timezone.utc)

    @transactional
    def claim(tx):
        current = ref.get(transaction=tx)
        if current.exists:
            data = current.to_dict() or {}
            if data.get('status') == 'sent':
                return 'already_sent'
            claimed_at = data.get('claimedAt')
            if data.get('status') == 'sending' and claimed_at and claimed_at > now - timedelta(minutes=10):
                return 'in_progress'
        tx.set(ref, {
            **payload,
            'status': 'sending',
            'claimedAt': firestore.SERVER_TIMESTAMP,
            'updatedAt': firestore.SERVER_TIMESTAMP,
            'createdBy': actor_uid,
            'createdAt': (data.get('createdAt') or firestore.SERVER_TIMESTAMP) if current.exists else firestore.SERVER_TIMESTAMP,
        }, merge=True)
        return 'claimed'

    return claim(transaction)


def _claim_rate_limit(db, uid):
    transaction = db.transaction()
    ref = db.collection('notificationRateLimits').document(uid)
    now = datetime.now(timezone.utc)

    @transactional
    def claim(tx):
        snapshot = ref.get(transaction=tx)
        last_sent = (snapshot.to_dict() or {}).get('lastAttemptAt') if snapshot.exists else None
        if last_sent and last_sent > now - timedelta(seconds=15):
            return False
        tx.set(ref, {'lastAttemptAt': firestore.SERVER_TIMESTAMP}, merge=True)
        return True

    return claim(transaction)


@method_decorator(csrf_exempt, name='dispatch')
class NotificationGatewayView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [JSONParser]

    def get(self, request):
        try:
            docs = firestore_client().collection('adminNotifications').order_by(
                'createdAt', direction=firestore.Query.DESCENDING
            ).limit(100).stream()
            results = []
            for doc in docs:
                data = doc.to_dict() or {}
                results.append({
                    'id': doc.id,
                    'title': data.get('title', ''),
                    'body': data.get('body', ''),
                    'target_type': data.get('targetType', 'all'),
                    'is_sent': data.get('status') == 'sent',
                    'delivery_status': data.get('status', 'pending'),
                    'delivery_error': data.get('deliveryError', ''),
                    'sent_at': data.get('sentAt').isoformat() if data.get('sentAt') else None,
                    'created_at': data.get('createdAt').isoformat() if data.get('createdAt') else None,
                })
            return Response(results)
        except (FirebaseError, GoogleAPICallError, FirebaseGatewayConfigurationError) as error:
            logger.warning('Notification history read failed (%s).', type(error).__name__)
            raise GatewayUnavailable() from error

    def post(self, request):
        title = str(request.data.get('title') or '').strip()
        body = str(request.data.get('body') or '').strip()
        if not title or len(title) > 120:
            raise ValidationError({'title': 'A title of 1 to 120 characters is required.'})
        if not body or len(body) > 2000:
            raise ValidationError({'body': 'A message of 1 to 2000 characters is required.'})
        if request.data.get('target_type', 'all') != 'all':
            raise ValidationError({'target_type': 'Only the all-users topic is supported.'})
        image_url = _safe_image_url(request.data.get('image_url'))
        link_url = _safe_link_url(request.data.get('link_url'))
        key = request.headers.get('Idempotency-Key') or request.data.get('idempotency_key')
        if key is None:
            key = uuid.uuid4().hex
        if not isinstance(key, str) or not re.fullmatch(r'[a-f0-9]{32}', key):
            raise ValidationError({'idempotency_key': 'A 32-character lowercase hexadecimal key is required.'})

        db = firestore_client()
        ref = db.collection('adminNotifications').document(key)
        payload = {
            'title': title,
            'body': body,
            'imageUrl': image_url,
            'linkUrl': link_url,
            'targetType': 'all',
            'status': 'pending',
            'deliveryError': '',
        }
        try:
            claim = _claim_campaign(db, ref, payload, request.user.uid)
            if claim == 'already_sent':
                return Response({'id': key, 'is_sent': True, 'delivery_status': 'sent', 'already_sent': True}, status=200)
            if claim == 'in_progress':
                return Response({'id': key, 'is_sent': False, 'delivery_status': 'sending', 'detail': 'This notification is already being delivered.'}, status=202)
            if not _claim_rate_limit(db, request.user.uid):
                ref.update({'status': 'failed', 'deliveryError': 'Rate limit reached.', 'updatedAt': firestore.SERVER_TIMESTAMP})
                return Response({'id': key, 'is_sent': False, 'delivery_status': 'failed', 'detail': 'Please wait before sending another notification.'}, status=429)
            message = messaging.Message(
                topic='all',
                notification=messaging.Notification(title=title, body=body, image=image_url),
                data={
                    'source': 'ven_admin',
                    'notification_id': key,
                    **({'link_url': link_url} if link_url else {}),
                },
                android=messaging.AndroidConfig(
                    priority='high',
                    notification=messaging.AndroidNotification(
                        channel_id='news_updates_v2',
                        sound='default',
                    ),
                ),
                apns=messaging.APNSConfig(headers={'apns-priority': '10'}, payload=messaging.APNSPayload(aps=messaging.Aps(sound='default', content_available=True))),
            )
            message_id = messaging.send(message, app=firebase_app())
            ref.update({
                'status': 'sent', 'sentAt': firestore.SERVER_TIMESTAMP,
                'updatedAt': firestore.SERVER_TIMESTAMP, 'fcmMessageId': message_id,
                'deliveryError': '',
            })
            db.collection('auditLogs').add({
                'actorUid': request.user.uid, 'actorRole': 'superadmin',
                'action': 'notification_send', 'entityType': 'adminNotifications',
                'entityId': key, 'details': {'result': 'sent'},
                'createdAt': firestore.SERVER_TIMESTAMP,
            })
            return Response({'id': key, 'is_sent': True, 'delivery_status': 'sent', 'fcm_message_id': message_id}, status=201)
        except (FirebaseError, GoogleAPICallError, FirebaseGatewayConfigurationError, ValueError) as error:
            logger.warning('Notification delivery failed (%s).', type(error).__name__)
            try:
                ref.set({'status': 'failed', 'deliveryError': 'Firebase could not deliver the notification.', 'updatedAt': firestore.SERVER_TIMESTAMP}, merge=True)
            except Exception:
                logger.warning('Could not persist notification failure state.')
            return Response({'id': key, 'is_sent': False, 'delivery_status': 'failed', 'detail': 'Notification delivery failed. Please retry.'}, status=503)

    def delete(self, request):
        try:
            db = firestore_client()
            collection = db.collection('adminNotifications')
            batch = db.batch()
            batch_size = 0
            deleted_count = 0
            for document in collection.stream():
                data = document.to_dict() or {}
                if data.get('status') not in {'sent', 'failed'}:
                    continue
                batch.delete(document.reference)
                batch_size += 1
                deleted_count += 1
                if batch_size == 450:
                    batch.commit()
                    batch = db.batch()
                    batch_size = 0
            if batch_size:
                batch.commit()
            return Response({'deleted_count': deleted_count}, status=status.HTTP_200_OK)
        except (FirebaseError, GoogleAPICallError, FirebaseGatewayConfigurationError) as error:
            logger.warning(
                'Notification history clearing failed (%s).',
                type(error).__name__,
            )
            raise GatewayUnavailable() from error
