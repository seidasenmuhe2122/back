import logging
import hashlib
import os
import re
import secrets
import uuid
from datetime import timedelta
from urllib.parse import urlsplit

from django.contrib.auth import authenticate
from django.contrib.admin.views.decorators import staff_member_required
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import IntegrityError, transaction
from django.db.models import Count, F, Q, Sum
from django.http import HttpResponse, JsonResponse
from django.shortcuts import get_object_or_404, render
from django.utils.html import strip_tags
from django.utils.text import slugify
from django.utils import timezone
from django.views.generic import DetailView, TemplateView
from firebase_admin import auth as firebase_auth, firestore
from firebase_admin.exceptions import FirebaseError
from google.api_core.exceptions import AlreadyExists, GoogleAPICallError, InvalidArgument
from rest_framework import filters, permissions, status, viewsets
from rest_framework.authentication import BaseAuthentication, SessionAuthentication, TokenAuthentication
from rest_framework.exceptions import APIException, AuthenticationFailed, ValidationError
from rest_framework.authtoken.models import Token
from rest_framework.authtoken.views import ObtainAuthToken
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.throttling import AnonRateThrottle, ScopedRateThrottle
from rest_framework.views import APIView
from rest_framework.authentication import get_authorization_header

from accounts.models import CustomUser
from .models import (
    AnalyticsEvent,
    AdminMobileSession,
    Article,
    AuditLog,
    Category,
    DashboardWidgetConfig,
    DashboardWidgetPreference,
    Feedback,
    NotificationPreference,
    NotificationReceipt,
    NotificationTopicSubscription,
    PushDevice,
    PushNotification,
    SystemSetting,
    Tag,
)
from .serializers import (
    AuditLogSerializer,
    ArticleSerializer,
    CategorySerializer,
    FeedbackSerializer,
    NotificationPreferenceSerializer,
    PushDeviceSerializer,
    RegisterSerializer,
    SystemSettingSerializer,
    TagSerializer,
)
from .services import DashboardAnalyticsService
from .firebase_auth import verify_firebase_id_token
from .firebase_notifications import FirebaseConfigurationError, _firebase_app as _firebase_notifications_app
from .firebase_article_images import (
    FirebaseArticleImageView,
    MAX_FIRESTORE_IMAGE_BYTES,
)
from .firebase_push import (
    PushDeliveryError,
    send_firebase_topic_notification,
    validate_push_image_url,
)
from .validators import validate_image_upload


logger = logging.getLogger(__name__)
ADMIN_MOBILE_SESSION_DURATION = timedelta(hours=8)
class LoginRateThrottle(AnonRateThrottle):
    scope = 'login'


class AdminMobileLoginRateThrottle(AnonRateThrottle):
    scope = 'admin_mobile_login'


class FirebaseServiceUnavailable(APIException):
    status_code = status.HTTP_503_SERVICE_UNAVAILABLE
    default_detail = 'A required Firebase service is temporarily unavailable.'
    default_code = 'firebase_unavailable'


class ThrottledObtainAuthToken(ObtainAuthToken):
    throttle_classes = [LoginRateThrottle]
    parser_classes = [JSONParser]

    def post(self, request, *args, **kwargs):
        serializer = self.serializer_class(
            data=request.data,
            context={'request': request},
        )
        serializer.is_valid(raise_exception=True)
        user = serializer.validated_data['user']

        # A user has one DRF token; rotate it after successful authentication
        # so a prior session cannot remain valid after account re-entry.
        with transaction.atomic():
            Token.objects.filter(user=user).delete()
            token = Token.objects.create(user=user)
        return Response({'token': token.key})


class TokenLogoutView(APIView):
    authentication_classes = [TokenAuthentication]
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        push_token = request.data.get('push_token', '')
        if push_token and not isinstance(push_token, str):
            return Response(
                {'detail': 'push_token must be a string.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        with transaction.atomic():
            if push_token:
                PushDevice.objects.filter(
                    user=request.user,
                    token=push_token,
                ).delete()
            request.auth.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class FirebaseIdentityLinkView(APIView):
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        if not isinstance(request.data, dict):
            return Response(
                {'detail': 'A JSON object is required.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        id_token = request.data.get('id_token')
        if not isinstance(id_token, str) or not id_token or len(id_token) > 8192:
            return Response(
                {'detail': 'A valid Firebase ID token is required.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            claims = verify_firebase_id_token(id_token)
        except FirebaseConfigurationError:
            return Response(
                {'detail': 'Firebase identity verification is not configured.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        except (firebase_auth.InvalidIdTokenError, ValueError):
            return Response(
                {'detail': 'The Firebase ID token is invalid or expired.'},
                status=status.HTTP_401_UNAUTHORIZED,
            )
        except FirebaseError as error:
            logger.error(
                'Firebase identity provider error while verifying an ID token: %s',
                error.code,
            )
            return Response(
                {'detail': 'Firebase identity verification is temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        firebase_uid = claims.get('uid')
        email = claims.get('email')
        if (
            not isinstance(firebase_uid, str)
            or not firebase_uid
            or not isinstance(email, str)
            or not email
            or claims.get('email_verified') is not True
        ):
            return Response(
                {'detail': 'A verified Firebase email is required to link this account.'},
                status=status.HTTP_403_FORBIDDEN,
            )

        try:
            with transaction.atomic():
                user = CustomUser.objects.select_for_update().get(pk=request.user.pk)
                if user.email.casefold() != email.casefold():
                    return Response(
                        {'detail': 'The verified Firebase email must match the existing account.'},
                        status=status.HTTP_409_CONFLICT,
                    )
                if user.firebase_uid and user.firebase_uid != firebase_uid:
                    return Response(
                        {'detail': 'This account is already linked to a different Firebase identity.'},
                        status=status.HTTP_409_CONFLICT,
                    )
                if CustomUser.objects.filter(firebase_uid=firebase_uid).exclude(pk=user.pk).exists():
                    return Response(
                        {'detail': 'This Firebase identity is already linked to another account.'},
                        status=status.HTTP_409_CONFLICT,
                    )
                if user.firebase_uid is None:
                    user.firebase_uid = firebase_uid
                    user.save(update_fields=['firebase_uid'])
        except IntegrityError:
            return Response(
                {'detail': 'This Firebase identity is already linked to another account.'},
                status=status.HTTP_409_CONFLICT,
            )

        return Response({'linked': True}, status=status.HTTP_200_OK)


class PushDeviceView(APIView):
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        serializer = PushDeviceSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        device, created = PushDevice.objects.update_or_create(
            token=serializer.validated_data['token'],
            defaults={
                'user': request.user,
                'platform': serializer.validated_data['platform'],
                'active': True,
                'last_seen_at': timezone.now(),
            },
        )
        NotificationPreference.objects.get_or_create(user=request.user)
        return Response(
            {'registered': True, 'platform': device.platform},
            status=status.HTTP_201_CREATED if created else status.HTTP_200_OK,
        )

    def delete(self, request):
        token = request.data.get('token')
        if not isinstance(token, str) or not token:
            return Response(
                {'detail': 'A device token is required.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        deleted, _ = PushDevice.objects.filter(
            user=request.user,
            token=token,
        ).delete()
        return Response({'unregistered': bool(deleted)}, status=status.HTTP_200_OK)


class NotificationPreferencesView(APIView):
    permission_classes = [permissions.IsAuthenticated]
    writable_fields = ('enabled', 'articles_enabled', 'announcements_enabled')

    def get(self, request):
        preferences, _ = NotificationPreference.objects.get_or_create(user=request.user)
        return Response(NotificationPreferenceSerializer(preferences).data)

    def patch(self, request):
        unknown_fields = set(request.data) - set(self.writable_fields) - {'topics'}
        if unknown_fields:
            return Response(
                {'detail': 'Unsupported preference field.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        updates = {}
        for field in self.writable_fields:
            if field in request.data:
                value = request.data[field]
                if not isinstance(value, bool):
                    return Response(
                        {field: 'A boolean value is required.'},
                        status=status.HTTP_400_BAD_REQUEST,
                    )
                updates[field] = value

        topics = None
        if 'topics' in request.data:
            topics = request.data['topics']
            if not isinstance(topics, list) or any(
                not isinstance(topic, str)
                or not topic
                or len(topic) > 100
                or not topic.replace('-', '').replace('_', '').replace('.', '').isalnum()
                for topic in topics
            ):
                return Response(
                    {'topics': 'Provide a list of valid topic names.'},
                    status=status.HTTP_400_BAD_REQUEST,
                )

        preferences, _ = NotificationPreference.objects.get_or_create(user=request.user)
        for field, value in updates.items():
            setattr(preferences, field, value)
        if updates:
            preferences.save(update_fields=(*updates, 'updated_at'))
        if topics is not None:
            topics = set(topics)
            NotificationTopicSubscription.objects.filter(user=request.user).exclude(
                topic__in=topics,
            ).delete()
            NotificationTopicSubscription.objects.bulk_create(
                [
                    NotificationTopicSubscription(user=request.user, topic=topic)
                    for topic in topics
                ],
                ignore_conflicts=True,
            )
        preferences.refresh_from_db()
        return Response(NotificationPreferenceSerializer(preferences).data)


class NotificationHistoryView(APIView):
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        try:
            limit = min(max(int(request.query_params.get('limit', 50)), 1), 100)
            offset = max(int(request.query_params.get('offset', 0)), 0)
        except (TypeError, ValueError):
            return Response(
                {'detail': 'limit and offset must be integers.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        receipts = list(
            NotificationReceipt.objects.filter(user=request.user)
            .select_related('notification')
            .order_by('-created_at')[offset:offset + limit + 1]
        )
        has_more = len(receipts) > limit
        results = [
            {
                'id': receipt.notification_id,
                'title': receipt.notification.title,
                'body': receipt.notification.body,
                'article_id': receipt.notification.article_id,
                'created_at': receipt.created_at,
                'read_at': receipt.read_at,
            }
            for receipt in receipts[:limit]
        ]
        return Response({'results': results, 'has_more': has_more})


class NotificationReadView(APIView):
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request, notification_id):
        updated = NotificationReceipt.objects.filter(
            user=request.user,
            notification_id=notification_id,
            read_at__isnull=True,
        ).update(read_at=timezone.now())
        if not updated and not NotificationReceipt.objects.filter(
            user=request.user,
            notification_id=notification_id,
        ).exists():
            return Response(status=status.HTTP_404_NOT_FOUND)
        return Response({'read': True})


class IsNewsManager(permissions.BasePermission):
    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and (user.is_superadmin or user.is_editor)
        )


class IsMobileAdmin(permissions.BasePermission):
    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and user.is_active
            and user.is_superadmin
        )


class FirebaseSuperAdminPrincipal:
    is_authenticated = True
    is_active = True
    is_superadmin = True

    def __init__(self, uid):
        self.uid = uid
        self.pk = uid
        self.username = uid


class FirebaseSuperAdminAuthentication(BaseAuthentication):
    def authenticate_header(self, request):
        return 'Bearer'

    def authenticate(self, request):
        authorization = get_authorization_header(request).split()
        if not authorization or authorization[0].lower() != b'bearer':
            return None
        if len(authorization) != 2:
            raise AuthenticationFailed('Invalid Firebase ID token.')
        try:
            id_token = authorization[1].decode('ascii')
        except UnicodeError as error:
            raise AuthenticationFailed('Invalid Firebase ID token.') from error

        try:
            claims = verify_firebase_id_token(id_token)
        except FirebaseConfigurationError as error:
            raise FirebaseServiceUnavailable(
                'Firebase identity verification is not configured.',
            ) from error
        except (
            firebase_auth.InvalidIdTokenError,
            firebase_auth.UserDisabledError,
            ValueError,
        ) as error:
            raise AuthenticationFailed(
                'The Firebase ID token is invalid or expired.',
            ) from error
        except FirebaseError as error:
            logger.error(
                'Firebase identity provider error while authorizing announcement API: %s',
                error.code,
            )
            raise FirebaseServiceUnavailable(
                'Firebase identity verification is temporarily unavailable.',
            ) from error

        uid = claims.get('uid')
        if (
            not isinstance(uid, str)
            or not uid
            or claims.get('email_verified') is not True
            or claims.get('role') != 'superadmin'
        ):
            raise AuthenticationFailed(
                'A verified Firebase Super Admin identity is required.',
            )

        try:
            role_document = firestore.client(
                app=_firebase_notifications_app(),
            ).collection('adminRoles').document(uid).get()
        except FirebaseConfigurationError as error:
            raise FirebaseServiceUnavailable(
                'Firebase Firestore is not configured for admin authorization.',
            ) from error
        except (FirebaseError, GoogleAPICallError) as error:
            logger.error(
                'Firebase role lookup failed while authorizing announcement API: %s',
                type(error).__name__,
            )
            raise FirebaseServiceUnavailable(
                'Firebase admin authorization is temporarily unavailable.',
            ) from error

        role = role_document.to_dict() if role_document.exists else None
        if not isinstance(role, dict) or role.get('role') != 'superadmin':
            raise AuthenticationFailed(
                'The Firebase Super Admin role is not active.',
            )
        return FirebaseSuperAdminPrincipal(uid), claims


class AdminMobileTokenAuthentication(BaseAuthentication):
    keyword = b'token'

    def authenticate_header(self, request):
        return 'Token'

    def authenticate(self, request):
        auth = get_authorization_header(request).split()
        if not auth or auth[0].lower() != self.keyword:
            return None
        if len(auth) != 2:
            raise AuthenticationFailed('Invalid admin session credentials.')
        try:
            key = auth[1].decode()
        except UnicodeError as error:
            raise AuthenticationFailed('Invalid admin session credentials.') from error

        key_hash = hashlib.sha256(key.encode()).hexdigest()
        session = AdminMobileSession.objects.select_related('user').filter(
            key_hash=key_hash,
        ).first()
        if session is None:
            raise AuthenticationFailed('Invalid admin session credentials.')
        if session.expires_at <= timezone.now():
            session.delete()
            raise AuthenticationFailed('Admin session expired. Please sign in again.')
        if not session.user.is_active:
            session.delete()
            raise AuthenticationFailed('Admin account is inactive.')
        if not session.user.is_superadmin:
            session.delete()
            raise AuthenticationFailed('Admin permissions changed. Please sign in again.')
        return session.user, session


class AdminMobileLoginView(APIView):
    authentication_classes = []
    permission_classes = [permissions.AllowAny]
    parser_classes = [JSONParser]
    throttle_classes = [AdminMobileLoginRateThrottle]

    def post(self, request):
        identifier = request.data.get('username') or request.data.get('email')
        password = request.data.get('password')
        if (
            not isinstance(identifier, str)
            or not identifier.strip()
            or not isinstance(password, str)
            or not password
        ):
            return Response(
                {'detail': 'Username or email and password are required.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        identifier = identifier.strip()
        username = identifier
        if '@' in identifier:
            matching_users = CustomUser.objects.filter(email__iexact=identifier)
            if matching_users.count() > 1:
                return Response(
                    {'detail': 'Invalid credentials.'},
                    status=status.HTTP_401_UNAUTHORIZED,
                )
            matching_user = matching_users.first()
            if matching_user is not None:
                username = matching_user.username

        user = authenticate(request, username=username, password=password)
        if user is None or not user.is_active or not user.is_superadmin:
            return Response(
                {'detail': 'Invalid credentials.'},
                status=status.HTTP_401_UNAUTHORIZED,
            )

        raw_token = secrets.token_urlsafe(32)
        expires_at = timezone.now() + ADMIN_MOBILE_SESSION_DURATION
        AdminMobileSession.objects.filter(
            user=user,
            expires_at__lte=timezone.now(),
        ).delete()
        AdminMobileSession.objects.create(
            key_hash=hashlib.sha256(raw_token.encode()).hexdigest(),
            user=user,
            expires_at=expires_at,
        )
        return Response({
            'token': raw_token,
            'username': user.username,
            'role': user.role,
            'expires_at': expires_at.isoformat(),
        })


class AdminMobileSessionView(APIView):
    authentication_classes = [AdminMobileTokenAuthentication]
    permission_classes = [IsMobileAdmin]

    def get(self, request):
        return Response({
            'username': request.user.username,
            'role': request.user.role,
            'expires_at': request.auth.expires_at.isoformat(),
        })


class AdminMobileLogoutView(APIView):
    authentication_classes = [AdminMobileTokenAuthentication]
    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        request.auth.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


def _serialize_firestore_value(value):
    if isinstance(value, (list, tuple)):
        return [_serialize_firestore_value(item) for item in value]
    if isinstance(value, dict):
        return {key: _serialize_firestore_value(item) for key, item in value.items()}
    if hasattr(value, 'isoformat'):
        return value.isoformat()
    return value


def _announcement_matches(existing, expected):
    if not isinstance(existing, dict):
        return False
    for field in ('title', 'body', 'audience', 'status', 'publishedBy'):
        if existing.get(field) != expected.get(field):
            return False
    for field in ('articleId', 'imageUrl'):
        if field in expected:
            if existing.get(field) != expected[field]:
                return False
        elif field in existing:
            return False
    return (
        expected.get('status') != 'published'
        or existing.get('publishedAt') is not None
    )


def _firebase_firestore_client():
    try:
        app = _firebase_notifications_app()
    except FirebaseConfigurationError as exc:
        raise RuntimeError('Firebase Firestore is not configured for public announcements.') from exc
    return firestore.client(app=app)


def _parse_announcement_article_id(value):
    if value in (None, ''):
        return None
    if isinstance(value, bool):
        raise ValueError('articleId must be a positive integer or blank.')
    if isinstance(value, int):
        article_id = value
    elif isinstance(value, str) and re.fullmatch(r'[0-9]+', value):
        article_id = int(value)
    else:
        raise ValueError('articleId must be a positive integer or blank.')
    if article_id <= 0:
        raise ValueError('articleId must be a positive integer.')
    return article_id


def _is_valid_announcement_image_url(image_url):
    if not isinstance(image_url, str) or not image_url or any(
        character.isspace() for character in image_url
    ):
        return False
    try:
        parsed_image_url = urlsplit(image_url)
        hostname = parsed_image_url.hostname
        parsed_image_url.port
    except ValueError:
        return False
    return (
        parsed_image_url.scheme == 'https'
        and hostname is not None
        and parsed_image_url.username is None
        and parsed_image_url.password is None
    )


def _public_announcements_collection():
    return _firebase_firestore_client().collection('publicAnnouncements')


class AdminAnnouncementListView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [IsMobileAdmin]
    parser_classes = [JSONParser]

    def get(self, request):
        try:
            documents = list(
                _public_announcements_collection().order_by(
                    'publishedAt',
                    direction=firestore.Query.DESCENDING,
                ).limit(100).stream()
            )
        except RuntimeError as exc:
            return Response({'detail': str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        except (FirebaseError, GoogleAPICallError) as exc:
            logger.error(
                'Firestore announcement query failed: %s',
                type(exc).__name__,
            )
            return Response(
                {'detail': 'Announcements are temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        announcements = []
        for document in documents:
            data = document.to_dict() or {}
            payload = {'id': document.id}
            payload.update(_serialize_firestore_value(data))
            announcements.append(payload)
        return Response(announcements)

    def post(self, request):
        if not isinstance(request.data, dict):
            return Response({'detail': 'A JSON object is required.'}, status=status.HTTP_400_BAD_REQUEST)
        unsupported_fields = set(request.data) - {
            'title',
            'body',
            'articleId',
            'imageUrl',
            'status',
        }
        if unsupported_fields:
            return Response({'detail': 'Unsupported announcement field.'}, status=status.HTTP_400_BAD_REQUEST)

        title = request.data.get('title')
        body = request.data.get('body')
        image_url = request.data.get('imageUrl')
        if not isinstance(title, str) or not isinstance(body, str):
            return Response({'detail': 'Announcement title and body must be text.'}, status=status.HTTP_400_BAD_REQUEST)
        title = title.strip()
        body = body.strip()
        article_id = request.data.get('articleId')
        if not title or len(title) > 120:
            return Response({'detail': 'Announcement title must be 1 to 120 characters.'}, status=status.HTTP_400_BAD_REQUEST)
        if not body or len(body) > 1000:
            return Response({'detail': 'Announcement body must be 1 to 1000 characters.'}, status=status.HTTP_400_BAD_REQUEST)
        try:
            article_id = _parse_announcement_article_id(article_id)
        except ValueError as error:
            return Response({'detail': str(error)}, status=status.HTTP_400_BAD_REQUEST)

        if image_url is not None:
            if (
                not isinstance(image_url, str)
                or len(image_url) > 2048
                or not image_url.strip()
            ):
                return Response({'detail': 'imageUrl must be a valid HTTPS URL or omitted.'}, status=status.HTTP_400_BAD_REQUEST)
            image_url = image_url.strip()
            if not _is_valid_announcement_image_url(image_url):
                return Response({'detail': 'imageUrl must be a valid HTTPS URL without embedded credentials.'}, status=status.HTTP_400_BAD_REQUEST)

        publication_status = request.data.get('status', 'published')
        if not isinstance(publication_status, str) or publication_status not in {'published', 'unpublished'}:
            return Response({'detail': 'status must be published or unpublished.'}, status=status.HTTP_400_BAD_REQUEST)
        idempotency_key = request.headers.get('Idempotency-Key', '')
        if not re.fullmatch(r'[a-f0-9]{32}', idempotency_key):
            return Response({'detail': 'A valid Idempotency-Key header is required.'}, status=status.HTTP_400_BAD_REQUEST)
        try:
            firestore_client = _firebase_firestore_client()
            article_data = None
            if article_id is not None:
                article = firestore_client.collection('news').document(
                    str(article_id),
                ).get()
                article_data = article.to_dict() if article.exists else None
                if not isinstance(article_data, dict) or article_data.get('status') != 'published':
                    return Response(
                        {'detail': 'The linked article is not publicly available.'},
                        status=status.HTTP_404_NOT_FOUND,
                    )
                if not image_url:
                    try:
                        image_url = validate_push_image_url(article_data.get('imageUrl'))
                    except ValueError:
                        logger.warning('Ignoring invalid linked article image URL in announcement.')
            collection = firestore_client.collection('publicAnnouncements')
        except RuntimeError as exc:
            return Response({'detail': str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        except (FirebaseError, GoogleAPICallError) as exc:
            logger.error(
                'Firestore announcement preflight failed: %s',
                type(exc).__name__,
            )
            return Response(
                {'detail': 'Firestore could not validate the announcement.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        data = {
            'title': title,
            'body': body,
            'audience': 'all',
            'status': publication_status,
            'publishedBy': request.user.username,
            'pushDeliveryStatus': (
                'pending' if publication_status == 'published' else 'not_required'
            ),
        }
        if publication_status == 'published':
            data['publishedAt'] = firestore.SERVER_TIMESTAMP
        if article_id is not None:
            data['articleId'] = str(article_id)
        if image_url:
            data['imageUrl'] = image_url

        document = collection.document(idempotency_key)
        try:
            existing_document = document.get()
            if existing_document.exists:
                if _announcement_matches(existing_document.to_dict(), data):
                    delivery_response = self._deliver_public_announcement(document, data)
                    if delivery_response is not None:
                        return delivery_response
                    return Response(
                        {'id': document.id, 'status': publication_status},
                        status=status.HTTP_200_OK,
                    )
                return Response(
                    {'detail': 'This idempotency key was already used for a different announcement.'},
                    status=status.HTTP_409_CONFLICT,
                )
            document.create(data)
            saved_document = document.get()
        except AlreadyExists:
            try:
                saved_document = document.get()
            except (FirebaseError, GoogleAPICallError) as exc:
                logger.error(
                    'Firestore idempotency verification failed: %s',
                    type(exc).__name__,
                )
                return Response(
                    {'detail': 'The announcement could not be verified in Firestore.'},
                    status=status.HTTP_503_SERVICE_UNAVAILABLE,
                )
            if _announcement_matches(saved_document.to_dict(), data):
                delivery_response = self._deliver_public_announcement(document, data)
                if delivery_response is not None:
                    return delivery_response
                return Response(
                    {'id': document.id, 'status': publication_status},
                    status=status.HTTP_200_OK,
                )
            return Response(
                {'detail': 'This idempotency key was already used for a different announcement.'},
                status=status.HTTP_409_CONFLICT,
            )
        except (FirebaseError, GoogleAPICallError) as exc:
            logger.error(
                'Firestore announcement write failed: %s',
                type(exc).__name__,
            )
            return Response(
                {'detail': 'The announcement could not be saved to Firestore.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        saved = saved_document.to_dict() if saved_document.exists else None
        if not _announcement_matches(saved, data):
            logger.error('Firestore announcement write verification failed.')
            return Response(
                {'detail': 'The Firestore announcement could not be verified.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        delivery_response = self._deliver_public_announcement(document, data)
        if delivery_response is not None:
            return delivery_response
        return Response(
            {'id': document.id, 'status': publication_status},
            status=status.HTTP_201_CREATED,
        )

    @staticmethod
    def _deliver_public_announcement(document, announcement):
        if announcement.get('status') != 'published':
            return None

        try:
            current = document.get()
            current_data = current.to_dict() if current.exists else {}
            delivery_status = current_data.get('pushDeliveryStatus')
            started_at = current_data.get('pushDeliveryStartedAt')
            if delivery_status == 'sent':
                return None
            if (
                delivery_status == 'sending'
                and started_at is not None
                and started_at > timezone.now() - timedelta(minutes=10)
            ):
                return Response(
                    {
                        'detail': 'Announcement push delivery is already in progress.',
                        'id': document.id,
                        'pushDeliveryStatus': 'sending',
                    },
                    status=status.HTTP_503_SERVICE_UNAVAILABLE,
                )
            document.update({
                'pushDeliveryStatus': 'sending',
                'pushDeliveryStartedAt': firestore.SERVER_TIMESTAMP,
            })
            data = {
                'type': 'announcement',
                'announcement_id': str(document.id),
            }
            if announcement.get('articleId'):
                data['article_id'] = str(announcement['articleId'])
            message_id = send_firebase_topic_notification(
                announcement['title'],
                announcement['body'],
                image_url=announcement.get('imageUrl'),
                data=data,
            )
            document.update({
                'pushDeliveryStatus': 'sent',
                'pushMessageId': message_id,
                'pushSentAt': firestore.SERVER_TIMESTAMP,
                'pushDeliveryStartedAt': firestore.DELETE_FIELD,
            })
        except (
            PushDeliveryError,
            FirebaseError,
            GoogleAPICallError,
            RuntimeError,
            ValueError,
        ) as error:
            logger.error(
                'Public announcement push delivery failed: %s',
                type(error).__name__,
            )
            try:
                document.update({
                    'pushDeliveryStatus': 'failed',
                    'pushDeliveryStartedAt': firestore.DELETE_FIELD,
                })
            except (
                FirebaseError,
                GoogleAPICallError,
                RuntimeError,
            ) as update_error:
                logger.error(
                    'Could not record announcement push failure: %s',
                    type(update_error).__name__,
                )
            return Response(
                {
                    'detail': 'Announcement was saved, but push delivery failed.',
                    'id': document.id,
                    'pushDeliveryStatus': 'failed',
                },
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        return None


class AdminAnnouncementDetailView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [IsMobileAdmin]
    parser_classes = [JSONParser]

    def get(self, request, announcement_id):
        try:
            document = _public_announcements_collection().document(announcement_id).get()
        except RuntimeError as exc:
            return Response({'detail': str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        except (FirebaseError, GoogleAPICallError) as exc:
            logger.error(
                'Firestore announcement read failed: %s',
                type(exc).__name__,
            )
            return Response(
                {'detail': 'The announcement is temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        if not document.exists:
            return Response({'detail': 'Announcement not found.'}, status=status.HTTP_404_NOT_FOUND)
        payload = {'id': document.id}
        payload.update(_serialize_firestore_value(document.to_dict() or {}))
        return Response(payload)

    def patch(self, request, announcement_id):
        try:
            collection = _public_announcements_collection()
        except RuntimeError as exc:
            return Response({'detail': str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        document = collection.document(announcement_id)
        try:
            snapshot = document.get()
        except (FirebaseError, GoogleAPICallError) as exc:
            logger.error(
                'Firestore announcement read failed: %s',
                type(exc).__name__,
            )
            return Response(
                {'detail': 'The announcement is temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        if not snapshot.exists:
            return Response({'detail': 'Announcement not found.'}, status=status.HTTP_404_NOT_FOUND)
        data = request.data or {}
        if not isinstance(data, dict):
            return Response({'detail': 'A JSON object is required.'}, status=status.HTTP_400_BAD_REQUEST)
        unsupported_fields = set(data) - {
            'title',
            'body',
            'articleId',
            'imageUrl',
            'status',
        }
        if unsupported_fields:
            return Response({'detail': 'Unsupported announcement field.'}, status=status.HTTP_400_BAD_REQUEST)
        updates = {}
        if 'title' in data:
            title = data['title']
            if not isinstance(title, str) or not title.strip() or len(title.strip()) > 120:
                return Response({'detail': 'Announcement title must be 1 to 120 characters.'}, status=status.HTTP_400_BAD_REQUEST)
            updates['title'] = title.strip()
        if 'body' in data:
            body = data['body']
            if not isinstance(body, str) or not body.strip() or len(body.strip()) > 1000:
                return Response({'detail': 'Announcement body must be 1 to 1000 characters.'}, status=status.HTTP_400_BAD_REQUEST)
            updates['body'] = body.strip()
        if 'articleId' in data:
            article_id = data['articleId']
            if article_id in (None, ''):
                updates['articleId'] = firestore.DELETE_FIELD
            else:
                try:
                    article_id = _parse_announcement_article_id(article_id)
                except ValueError as exc:
                    return Response({'detail': str(exc)}, status=status.HTTP_400_BAD_REQUEST)
                try:
                    article = _firebase_firestore_client().collection(
                        'news',
                    ).document(str(article_id)).get()
                except RuntimeError as exc:
                    return Response({'detail': str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
                except (FirebaseError, GoogleAPICallError) as exc:
                    logger.error(
                        'Firestore linked article lookup failed: %s',
                        type(exc).__name__,
                    )
                    return Response(
                        {'detail': 'Firestore could not validate the linked article.'},
                        status=status.HTTP_503_SERVICE_UNAVAILABLE,
                    )
                if not article.exists or (article.to_dict() or {}).get('status') != 'published':
                    return Response({'detail': 'The linked article is not publicly available.'}, status=status.HTTP_404_NOT_FOUND)
                updates['articleId'] = str(article_id)
        if 'imageUrl' in data:
            image_url = data['imageUrl']
            if image_url in (None, ''):
                updates['imageUrl'] = firestore.DELETE_FIELD
            elif not isinstance(image_url, str) or len(image_url) > 2048:
                return Response({'detail': 'imageUrl must be a valid HTTPS URL or blank.'}, status=status.HTTP_400_BAD_REQUEST)
            else:
                image_url = image_url.strip()
                if not _is_valid_announcement_image_url(image_url):
                    return Response({'detail': 'imageUrl must be a valid HTTPS URL without embedded credentials.'}, status=status.HTTP_400_BAD_REQUEST)
                updates['imageUrl'] = image_url
        if 'status' in data:
            publication_status = data['status']
            if not isinstance(publication_status, str) or publication_status not in {'published', 'unpublished'}:
                return Response({'detail': 'status must be published or unpublished.'}, status=status.HTTP_400_BAD_REQUEST)
            updates['status'] = publication_status
            if publication_status == 'published':
                updates['publishedAt'] = firestore.SERVER_TIMESTAMP
        if not updates:
            return Response({'detail': 'No supported announcement fields were provided.'}, status=status.HTTP_400_BAD_REQUEST)
        try:
            document.update(updates)
            updated_document = document.get()
        except (FirebaseError, GoogleAPICallError) as exc:
            logger.error(
                'Firestore announcement update failed: %s',
                type(exc).__name__,
            )
            return Response(
                {'detail': 'The announcement could not be updated in Firestore.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        updated = updated_document.to_dict() if updated_document.exists else None
        if not isinstance(updated, dict):
            return Response(
                {'detail': 'The Firestore announcement could not be verified.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        for field, value in updates.items():
            if value is firestore.DELETE_FIELD:
                if field in updated:
                    return Response(
                        {'detail': 'The Firestore announcement update could not be verified.'},
                        status=status.HTTP_503_SERVICE_UNAVAILABLE,
                    )
            elif value is firestore.SERVER_TIMESTAMP:
                if updated.get(field) is None:
                    return Response(
                        {'detail': 'The Firestore announcement update could not be verified.'},
                        status=status.HTTP_503_SERVICE_UNAVAILABLE,
                    )
            elif updated.get(field) != value:
                return Response(
                    {'detail': 'The Firestore announcement update could not be verified.'},
                    status=status.HTTP_503_SERVICE_UNAVAILABLE,
                )
        if updated.get('status') == 'published' and (
            (snapshot.to_dict() or {}).get('status') != 'published'
            or updated.get('pushDeliveryStatus') != 'sent'
        ):
            delivery_response = AdminAnnouncementListView._deliver_public_announcement(
                document,
                updated,
            )
            if delivery_response is not None:
                return delivery_response
        return Response({'id': announcement_id, 'updated': True})

    def delete(self, request, announcement_id):
        try:
            collection = _public_announcements_collection()
        except RuntimeError as exc:
            return Response({'detail': str(exc)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)
        document = collection.document(announcement_id)
        try:
            snapshot = document.get()
        except (FirebaseError, GoogleAPICallError) as exc:
            logger.error(
                'Firestore announcement read failed: %s',
                type(exc).__name__,
            )
            return Response(
                {'detail': 'The announcement is temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        if not snapshot.exists:
            return Response({'detail': 'Announcement not found.'}, status=status.HTTP_404_NOT_FOUND)
        try:
            document.delete()
            deleted_document = document.get()
        except (FirebaseError, GoogleAPICallError) as exc:
            logger.error(
                'Firestore announcement delete failed: %s',
                type(exc).__name__,
            )
            return Response(
                {'detail': 'The announcement could not be deleted from Firestore.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        if deleted_document.exists:
            return Response(
                {'detail': 'The Firestore announcement could not be verified as deleted.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        return Response(status=status.HTTP_204_NO_CONTENT)


def _dashboard_stats():
    from django.db.models import Count, Sum
    from .models import Comment, UserReport
    from accounts.models import CustomUser as AccountUser

    now = timezone.now()
    today_start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    week_start = today_start - timedelta(days=7)
    month_start = today_start - timedelta(days=30)
    return {
        'total_articles': Article.objects.count(),
        'published_articles': Article.objects.filter(status=Article.STATUS_PUBLISHED).count(),
        'draft_articles': Article.objects.filter(status=Article.STATUS_DRAFT).count(),
        'daily_views': Article.objects.aggregate(total_views=Sum('views_count'))['total_views'] or 0,
        'views_today': AnalyticsEvent.objects.filter(created_at__gte=today_start, event_type=AnalyticsEvent.EVENT_VIEW).aggregate(total=Sum('event_value'))['total'] or 0,
        'views_7_days': AnalyticsEvent.objects.filter(created_at__gte=week_start, event_type=AnalyticsEvent.EVENT_VIEW).aggregate(total=Sum('event_value'))['total'] or 0,
        'views_30_days': AnalyticsEvent.objects.filter(created_at__gte=month_start, event_type=AnalyticsEvent.EVENT_VIEW).aggregate(total=Sum('event_value'))['total'] or 0,
        'pending_moderations': (
            Comment.objects.filter(status=Comment.STATUS_PENDING).count()
            + UserReport.objects.filter(status=UserReport.STATUS_PENDING).count()
            + Feedback.objects.filter(status=Feedback.STATUS_OPEN).count()
        ),
        'active_users': AccountUser.objects.filter(is_active=True).count(),
        'new_users_today': AccountUser.objects.filter(date_joined__gte=today_start).count(),
        'notifications_sent': PushNotification.objects.filter(is_sent=True).count(),
        'feedback_received': Feedback.objects.count(),
        'feedback_open': Feedback.objects.filter(status=Feedback.STATUS_OPEN).count(),
        'feedback_reviewed': Feedback.objects.filter(status=Feedback.STATUS_REVIEWED).count(),
        'feedback_resolved': Feedback.objects.filter(status=Feedback.STATUS_RESOLVED).count(),
        'system_status': 'operational',
        'top_viewed_articles': [
            {'id': article.id, 'title': article.title, 'views': article.views_count}
            for article in Article.objects.filter(status=Article.STATUS_PUBLISHED).order_by('-views_count', '-published_at')[:5]
        ],
        'recent_published_articles': [
            {'id': article.id, 'title': article.title, 'published_at': article.published_at.isoformat() if article.published_at else None}
            for article in Article.objects.filter(status=Article.STATUS_PUBLISHED).order_by('-published_at')[:5]
        ],
        'recent_admin_activity': [
            {'id': log.id, 'action': log.action, 'model': log.model_name, 'target': log.object_id, 'timestamp': log.created_at.isoformat()}
            for log in AuditLog.objects.select_related('user').order_by('-created_at')[:10]
        ],
        'top_categories': [
            {'name': item.name, 'count': item.article_count}
            for item in Category.objects.annotate(article_count=Count('articles')).order_by('-article_count')[:5]
        ],
    }


class FirebaseAdminArticleView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [JSONParser]

    def get(self, request):
        queryset = Article.objects.select_related('category', 'author').prefetch_related('tags').all().order_by('-updated_at')
        search = request.query_params.get('search', '').strip()
        if search:
            queryset = queryset.filter(Q(title__icontains=search) | Q(content__icontains=search))
        status_filter = request.query_params.get('status')
        if status_filter:
            queryset = queryset.filter(status=status_filter)
        category_id = request.query_params.get('category')
        if category_id:
            queryset = queryset.filter(category_id=category_id)
        return Response(ArticleSerializer(queryset[:500], many=True).data)

    def _validate_category(self, value):
        try:
            category_id = int(value)
        except (TypeError, ValueError):
            raise ValidationError({'category': 'Choose a valid category.'})
        category = Category.objects.filter(pk=category_id, is_active=True).first()
        if category is None:
            raise ValidationError({'category': 'Choose an active category.'})
        return category

    def post(self, request):
        data = request.data
        title = str(data.get('title') or '').strip()
        summary = str(data.get('summary') or '').strip()
        content = str(data.get('content') or '').strip()
        if not title or len(title) > 255:
            raise ValidationError({'title': 'A title of at most 255 characters is required.'})
        if not content:
            raise ValidationError({'content': 'Article content is required.'})
        category = self._validate_category(data.get('categoryId', data.get('category')))
        status_value = data.get('status', Article.STATUS_DRAFT)
        if status_value not in {
            Article.STATUS_DRAFT,
            Article.STATUS_UNDER_REVIEW,
            Article.STATUS_PUBLISHED,
            Article.STATUS_ARCHIVED,
        }:
            raise ValidationError({'status': 'Choose a valid article status.'})
        slug = str(data.get('slug') or '').strip() or slugify(title)
        slug = slugify(slug)
        if not slug:
            raise ValidationError({'slug': 'A valid slug is required.'})
        base_slug = slug
        counter = 2
        while Article.objects.filter(slug=slug).exists():
            slug = f'{base_slug}-{counter}'
            counter += 1
        try:
            article = Article.objects.create(
                title=title,
                slug=slug,
                summary=summary,
                content=content,
                category=category,
                status=status_value,
                publisher=str(data.get('publisherName') or data.get('publisher') or '').strip(),
                read_time_minutes=max(1, len(re.findall(r'\w+', strip_tags(content), re.UNICODE)) // 200 or 1),
            )
        except IntegrityError:
            raise ValidationError({'slug': 'The article slug could not be created.'})
        tag_ids = data.get('tagIds', data.get('tags', []))
        if not isinstance(tag_ids, list):
            raise ValidationError({'tagIds': 'Tag IDs must be a list.'})
        try:
            tag_ids = [int(tag_id) for tag_id in tag_ids]
        except (TypeError, ValueError):
            raise ValidationError({'tagIds': 'Choose valid tag IDs.'})
        tags = Tag.objects.filter(pk__in=set(tag_ids))
        if tags.count() != len(set(tag_ids)):
            raise ValidationError({'tagIds': 'One or more tags do not exist.'})
        article.tags.set(tags)
        AuditLog.objects.create(
            action='publish' if status_value == Article.STATUS_PUBLISHED else 'create',
            model_name='Article',
            object_id=str(article.id),
            object_repr=article.title,
            changes={'status': status_value},
            ip_address=request.META.get('REMOTE_ADDR'),
        )
        return Response({'id': str(article.id), 'status': article.status}, status=status.HTTP_201_CREATED)

    def patch(self, request, article_id):
        article = Article.objects.filter(pk=article_id).first()
        if article is None:
            return Response(status=status.HTTP_404_NOT_FOUND)
        data = request.data
        if not isinstance(data, dict):
            raise ValidationError({'detail': 'A JSON object is required.'})
        allowed = {'title', 'slug', 'summary', 'content', 'status', 'categoryId', 'category', 'publisherName', 'publisher', 'tagIds', 'tags'}
        unsupported = set(data) - allowed
        if unsupported:
            raise ValidationError({'detail': 'Unsupported article field.'})
        if 'title' in data:
            title = str(data['title'] or '').strip()
            if not title or len(title) > 255:
                raise ValidationError({'title': 'A title of at most 255 characters is required.'})
            article.title = title
        if 'summary' in data:
            article.summary = str(data['summary'] or '').strip()
        if 'content' in data:
            content = str(data['content'] or '').strip()
            if not content:
                raise ValidationError({'content': 'Article content is required.'})
            article.content = content
        if 'categoryId' in data or 'category' in data:
            article.category = self._validate_category(data.get('categoryId', data.get('category')))
        if 'status' in data:
            if data['status'] not in {
                Article.STATUS_DRAFT,
                Article.STATUS_UNDER_REVIEW,
                Article.STATUS_PUBLISHED,
                Article.STATUS_ARCHIVED,
            }:
                raise ValidationError({'status': 'Choose a valid article status.'})
            old_status = article.status
            article.status = data['status']
            if old_status != Article.STATUS_PUBLISHED and article.status == Article.STATUS_PUBLISHED:
                article.published_at = timezone.now()
        if 'slug' in data:
            slug = slugify(str(data['slug'] or '').strip())
            if slug:
                candidate = slug
                counter = 2
                while Article.objects.filter(slug=candidate).exclude(pk=article.pk).exists():
                    candidate = f'{slug}-{counter}'
                    counter += 1
                article.slug = candidate
        if 'publisherName' in data or 'publisher' in data:
            article.publisher = str(data.get('publisherName', data.get('publisher', article.publisher)) or '').strip()
        if 'tagIds' in data or 'tags' in data:
            raw_tag_ids = data.get('tagIds', data.get('tags', []))
            if not isinstance(raw_tag_ids, list):
                raise ValidationError({'tagIds': 'Tag IDs must be a list.'})
            try:
                tag_ids = [int(tag_id) for tag_id in raw_tag_ids]
            except (TypeError, ValueError):
                raise ValidationError({'tagIds': 'Choose valid tag IDs.'})
            tags = Tag.objects.filter(pk__in=set(tag_ids))
            if tags.count() != len(set(tag_ids)):
                raise ValidationError({'tagIds': 'One or more tags do not exist.'})
            article.tags.set(tags)
        article.save()
        AuditLog.objects.create(
            action='publish' if article.status == Article.STATUS_PUBLISHED else 'update',
            model_name='Article',
            object_id=str(article.id),
            object_repr=article.title,
            changes={'status': article.status},
            ip_address=request.META.get('REMOTE_ADDR'),
        )
        return Response({'id': str(article.id), 'status': article.status})

    def delete(self, request, article_id):
        article = Article.objects.filter(pk=article_id).first()
        if article is None:
            return Response(status=status.HTTP_404_NOT_FOUND)
        title = article.title
        article.delete()
        AuditLog.objects.create(
            action='delete',
            model_name='Article',
            object_id=str(article_id),
            object_repr=title,
            ip_address=request.META.get('REMOTE_ADDR'),
        )
        return Response(status=status.HTTP_204_NO_CONTENT)


class FirebaseAdminCategoryView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [JSONParser]

    def get(self, request):
        categories = Category.objects.annotate(article_count=Count('articles')).order_by('name')
        return Response([{
            'id': category.id,
            'name': category.name,
            'slug': category.slug,
            'is_active': category.is_active,
            'article_count': category.article_count,
        } for category in categories])

    def post(self, request):
        name = str(request.data.get('name') or '').strip()
        if not name or len(name) > 120:
            raise ValidationError({'name': 'A category name of at most 120 characters is required.'})
        is_active = request.data.get('is_active', True)
        if not isinstance(is_active, bool):
            raise ValidationError({'is_active': 'is_active must be true or false.'})
        category = Category.objects.create(name=name, is_active=is_active)
        AuditLog.objects.create(action='create', model_name='Category', object_id=str(category.id), object_repr=category.name)
        return Response({'id': category.id, 'name': category.name, 'slug': category.slug, 'is_active': category.is_active}, status=201)

    def patch(self, request, category_id):
        category = Category.objects.filter(pk=category_id).first()
        if category is None:
            return Response(status=404)
        if 'name' in request.data:
            name = str(request.data['name'] or '').strip()
            if not name or len(name) > 120:
                raise ValidationError({'name': 'A category name of at most 120 characters is required.'})
            category.name = name
        if 'is_active' in request.data:
            if not isinstance(request.data['is_active'], bool):
                raise ValidationError({'is_active': 'is_active must be true or false.'})
            category.is_active = request.data['is_active']
        category.save()
        AuditLog.objects.create(action='update', model_name='Category', object_id=str(category.id), object_repr=category.name)
        return Response({'id': category.id, 'name': category.name, 'slug': category.slug, 'is_active': category.is_active})

    def delete(self, request, category_id):
        category = Category.objects.filter(pk=category_id).first()
        if category is None:
            return Response(status=404)
        count = category.articles.count()
        if count:
            return Response({'detail': 'Category is in use.', 'article_count': count}, status=409)
        name = category.name
        category.delete()
        AuditLog.objects.create(action='delete', model_name='Category', object_id=str(category_id), object_repr=name)
        return Response(status=204)


class FirebaseAdminFeedbackView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [JSONParser]

    def get(self, request, feedback_id=None):
        queryset = Feedback.objects.all()
        status_filter = request.query_params.get('status')
        if status_filter:
            queryset = queryset.filter(status=status_filter)
        search = request.query_params.get('search', '').strip()
        if search:
            queryset = queryset.filter(Q(name__icontains=search) | Q(email__icontains=search) | Q(message__icontains=search))
        if feedback_id:
            item = queryset.filter(pk=feedback_id).first()
            return Response(FeedbackSerializer(item).data if item else None, status=200 if item else 404)
        items = queryset.order_by('-created_at')[:100]
        return Response([FeedbackSerializer(item).data for item in items])

    def patch(self, request, feedback_id):
        item = Feedback.objects.filter(pk=feedback_id).first()
        if item is None:
            return Response(status=404)
        status_value = request.data.get('status')
        if status_value not in {Feedback.STATUS_OPEN, Feedback.STATUS_REVIEWED, Feedback.STATUS_RESOLVED, Feedback.STATUS_ARCHIVED}:
            raise ValidationError({'status': 'Choose a valid feedback status.'})
        item.status = status_value
        item.resolved_at = timezone.now() if status_value in {Feedback.STATUS_RESOLVED, Feedback.STATUS_ARCHIVED} else None
        item.save(update_fields=['status', 'resolved_at'])
        AuditLog.objects.create(action='approve' if status_value == Feedback.STATUS_RESOLVED else 'update', model_name='Feedback', object_id=str(item.id), object_repr=f'{item.category}: {item.name}')
        return Response(FeedbackSerializer(item).data)


class FirebaseAdminSettingsView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [JSONParser]

    def get(self, request):
        return Response(SystemSettingSerializer(SystemSetting.get_instance(), context={'request': request}).data)

    def patch(self, request):
        allowed = set(SystemSettingSerializer(context={'request': request}).fields)
        data = {key: value for key, value in request.data.items() if key in allowed}
        serializer = SystemSettingSerializer(SystemSetting.get_instance(), data=data, partial=True, context={'request': request})
        serializer.is_valid(raise_exception=True)
        setting = serializer.save()
        AuditLog.objects.create(action='update', model_name='SystemSetting', object_id='1', object_repr=setting.app_name, changes={'fields': sorted(data)})
        return Response(SystemSettingSerializer(setting, context={'request': request}).data)


class FirebaseAdminUserView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [JSONParser]

    def get(self, request, user_id=None):
        queryset = CustomUser.objects.all().order_by('-date_joined')
        search = request.query_params.get('search', '').strip()
        if search:
            queryset = queryset.filter(Q(email__icontains=search) | Q(username__icontains=search))
        if user_id:
            user = queryset.filter(pk=user_id).first()
            if user is None:
                return Response(status=404)
            return Response({'id': user.id, 'username': user.username, 'email': user.email, 'role': user.role, 'is_active': user.is_active, 'date_joined': user.date_joined.isoformat(), 'last_login': user.last_login.isoformat() if user.last_login else None})
        users = queryset[:200]
        return Response([{'id': user.id, 'username': user.username, 'email': user.email, 'role': user.role, 'is_active': user.is_active, 'date_joined': user.date_joined.isoformat(), 'last_login': user.last_login.isoformat() if user.last_login else None} for user in users])

    def patch(self, request, user_id):
        user = CustomUser.objects.filter(pk=user_id).first()
        if user is None:
            return Response(status=404)
        allowed_roles = {CustomUser.ROLE_SUPERADMIN, CustomUser.ROLE_EDITOR, CustomUser.ROLE_AUTHOR, CustomUser.ROLE_SUBSCRIBER}
        changes = {}
        if 'is_active' in request.data:
            if not isinstance(request.data['is_active'], bool):
                raise ValidationError({'is_active': 'is_active must be true or false.'})
            user.is_active = request.data['is_active']
            changes['is_active'] = user.is_active
        if 'role' in request.data:
            role = request.data['role']
            if role not in allowed_roles:
                raise ValidationError({'role': 'Choose a valid role.'})
            user.role = role
            changes['role'] = role
        user.save()
        AuditLog.objects.create(action='role_change' if 'role' in changes else 'update', model_name='CustomUser', object_id=str(user.id), object_repr=user.username, changes=changes)
        return Response({'id': user.id, 'username': user.username, 'email': user.email, 'role': user.role, 'is_active': user.is_active})


class FirebaseAdminNotificationView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [JSONParser]

    def get(self, request):
        notifications = PushNotification.objects.all().order_by('-created_at')[:100]
        return Response([{
            'id': notification.id,
            'title': notification.title,
            'body': notification.body,
            'target_type': notification.target_type,
            'is_sent': notification.is_sent,
            'delivery_status': notification.delivery_status,
            'delivery_error': notification.delivery_error,
            'sent_at': notification.sent_at.isoformat() if notification.sent_at else None,
            'created_at': notification.created_at.isoformat(),
        } for notification in notifications])

    def post(self, request):
        title = str(request.data.get('title') or '').strip()
        body = str(request.data.get('body') or '').strip()
        if not title or len(title) > 200:
            raise ValidationError({'title': 'A title of at most 200 characters is required.'})
        if not body:
            raise ValidationError({'body': 'Notification message is required.'})
        target_type = str(request.data.get('target_type') or PushNotification.TARGET_ALL)
        if target_type not in {PushNotification.TARGET_ALL}:
            raise ValidationError({'target_type': 'Only all-user topic delivery is currently supported.'})
        image_url = request.data.get('image_url') or ''
        try:
            image_url = validate_push_image_url(image_url)
        except ValueError as error:
            raise ValidationError({'image_url': str(error)})

        notification = PushNotification.objects.create(
            title=title,
            body=body,
            image_url=image_url or '',
            target_type=PushNotification.TARGET_ALL,
            delivery_status=PushNotification.DELIVERY_SENDING,
            delivery_started_at=timezone.now(),
        )
        try:
            message_id = send_firebase_topic_notification(
                title,
                body,
                image_url=image_url,
                data={'source': 'ven_admin'},
            )
        except (PushDeliveryError, ValueError) as error:
            notification.delivery_status = PushNotification.DELIVERY_FAILED
            notification.delivery_error = str(error)
            notification.save(update_fields=[
                'delivery_status',
                'delivery_error',
            ])
            AuditLog.objects.create(
                action='update',
                model_name='PushNotification',
                object_id=str(notification.id),
                object_repr=notification.title,
                changes={'result': 'failed'},
            )
            return Response({
                'id': notification.id,
                'is_sent': False,
                'delivery_status': notification.delivery_status,
                'detail': 'Notification was submitted but delivery failed.',
            }, status=503)

        notification.is_sent = True
        notification.sent_at = timezone.now()
        notification.delivery_status = PushNotification.DELIVERY_SENT
        notification.delivery_error = ''
        notification.save(update_fields=[
            'is_sent',
            'sent_at',
            'delivery_status',
            'delivery_error',
        ])
        AuditLog.objects.create(
            action='publish',
            model_name='PushNotification',
            object_id=str(notification.id),
            object_repr=notification.title,
            changes={'result': 'sent', 'message_id': str(message_id)},
        )
        return Response({
            'id': notification.id,
            'is_sent': True,
            'delivery_status': notification.delivery_status,
        }, status=201)


class FirebaseAdminAnalyticsView(APIView):
    authentication_classes = [
        FirebaseSuperAdminAuthentication,
        SessionAuthentication,
        TokenAuthentication,
    ]
    permission_classes = [IsNewsManager]

    def get(self, request):
        timeframe = (request.query_params.get('timeframe') or 'daily').strip().lower()
        days = {
            'hourly': 1,
            'daily': 7,
            'weekly': 30,
            'monthly': 180,
            'all': 3650,
        }.get(timeframe, 7)
        return Response(
            DashboardAnalyticsService.build_dashboard_payload(
                days=days,
                timeframe=timeframe,
            )
        )


class FirebaseAdminAuditLogView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        queryset = AuditLog.objects.select_related('user').all().order_by('-created_at')
        search = request.query_params.get('search', '').strip()
        if search:
            queryset = queryset.filter(
                Q(action__icontains=search)
                | Q(model_name__icontains=search)
                | Q(object_repr__icontains=search)
                | Q(object_id__icontains=search)
            )
        return Response(AuditLogSerializer(queryset[:200], many=True).data)


class AdminMobileDashboardView(APIView):
    authentication_classes = [AdminMobileTokenAuthentication]
    permission_classes = [IsMobileAdmin]

    def get(self, request):
        return Response(_dashboard_stats())


class FirebaseAdminDashboardView(APIView):
    authentication_classes = [FirebaseSuperAdminAuthentication]
    permission_classes = [IsMobileAdmin]

    def get(self, request):
        return Response(_dashboard_stats())


class HomePageView(TemplateView):
    template_name = 'home.html'

    def get_context_data(self, **kwargs):
        context = super().get_context_data(**kwargs)
        published_articles = Article.objects.select_related('category', 'author').filter(status=Article.STATUS_PUBLISHED).order_by('-published_at', '-created_at')

        search_query = self.request.GET.get('search', '').strip()
        if search_query:
            search_filter = Q(title__icontains=search_query) | Q(content__icontains=search_query) | Q(slug__icontains=search_query)
            if search_query.isdigit():
                search_filter |= Q(pk=int(search_query))
            published_articles = published_articles.filter(search_filter)

        featured_article = published_articles.filter(is_featured=True).first() or published_articles.first()
        latest_articles = list(published_articles.exclude(pk=featured_article.pk))[:6] if featured_article else list(published_articles[:6])
        trending_articles = list(published_articles.order_by('-views_count')[:4])
        top_categories = Category.objects.filter(is_active=True).annotate(article_count=Count('articles')).order_by('-article_count')[:5]

        context.update({
            'title': 'VEN APP',
            'subtitle': 'Your daily briefing of stories, updates and insights',
            'featured_article': featured_article,
            'latest_articles': latest_articles,
            'trending_articles': trending_articles,
            'top_categories': top_categories,
            'site_settings': SystemSetting.get_instance(),
            'search_query': search_query,
        })
        return context


class ArticleDetailView(DetailView):
    model = Article
    template_name = 'article_detail.html'
    context_object_name = 'article'
    slug_field = 'slug'
    slug_url_kwarg = 'slug'

    def get_queryset(self):
        return Article.objects.select_related('category', 'author').filter(status=Article.STATUS_PUBLISHED)

    def get_object(self, queryset=None):
        slug = self.kwargs.get(self.slug_url_kwarg)
        queryset = queryset or self.get_queryset()
        return get_object_or_404(queryset, **{self.slug_field: slug})

    def get_context_data(self, **kwargs):
        context = super().get_context_data(**kwargs)
        context['site_settings'] = SystemSetting.get_instance()
        return context

    def get(self, request, *args, **kwargs):
        self.object = self.get_object()
        if request.user.is_authenticated:
            user = request.user
        else:
            user = None

        Article.objects.filter(pk=self.object.pk).update(views_count=F('views_count') + 1)
        self.object.refresh_from_db(fields=['views_count'])

        AnalyticsEvent.objects.create(
            article=self.object,
            category=self.object.category,
            user=user,
            event_type=AnalyticsEvent.EVENT_VIEW,
            event_value=1,
            metadata={'source': 'article_detail_page'},
        )
        context = self.get_context_data(object=self.object)
        return self.render_to_response(context)


def article_notification_status(request, article_id):
    article = get_object_or_404(
        Article.objects.filter(status=Article.STATUS_PUBLISHED),
        pk=article_id,
    )
    notification = PushNotification.objects.filter(
        target_type=PushNotification.TARGET_ARTICLE,
        article_id=article.pk,
    ).order_by('-created_at').first()
    return JsonResponse({
        'article_id': article.pk,
        'title': article.title,
        'notification_id': notification.pk if notification else None,
        'is_sent': bool(notification and notification.is_sent),
        'sent_at': notification.sent_at.isoformat() if notification and notification.sent_at else None,
    })


class CategoryViewSet(viewsets.ModelViewSet):
    queryset = Category.objects.select_related('parent').prefetch_related('children').all()
    serializer_class = CategorySerializer
    pagination_class = None

    def get_queryset(self):
        return Category.objects.select_related('parent').prefetch_related('children').all().order_by('name')

    def get_permissions(self):
        if self.request.method in ['GET', 'HEAD', 'OPTIONS']:
            return [permissions.AllowAny()]
        return [IsNewsManager()]

    def perform_create(self, serializer):
        serializer.save()


class TagViewSet(viewsets.ModelViewSet):
    queryset = Tag.objects.all().order_by('name')
    serializer_class = TagSerializer
    pagination_class = None
    authentication_classes = [FirebaseSuperAdminAuthentication, SessionAuthentication, TokenAuthentication]

    def get_permissions(self):
        if self.request.method in ['GET', 'HEAD', 'OPTIONS']:
            return [permissions.AllowAny()]
        return [IsNewsManager()]


class ArticleViewSet(viewsets.ModelViewSet):
    queryset = Article.objects.select_related('category').all().order_by('-published_at', '-created_at')
    serializer_class = ArticleSerializer
    filter_backends = [filters.SearchFilter]
    search_fields = ['title', 'content']
    pagination_class = None

    def get_queryset(self):
        user = self.request.user
        queryset = Article.objects.select_related('category').all().order_by('-published_at', '-created_at')

        if not user.is_authenticated:
            return queryset.filter(status=Article.STATUS_PUBLISHED)

        if user.is_superadmin or user.is_editor:
            return queryset

        if user.is_author:
            queryset = queryset.filter(author=user)
            return queryset

        return queryset.filter(status=Article.STATUS_PUBLISHED)

    def retrieve(self, request, *args, **kwargs):
        article = self.get_object()
        if article.status == Article.STATUS_PUBLISHED:
            Article.objects.filter(pk=article.pk).update(views_count=F('views_count') + 1)
            article.refresh_from_db(fields=['views_count'])
            AnalyticsEvent.objects.create(
                article=article,
                category=article.category,
                user=request.user if request.user.is_authenticated else None,
                event_type=AnalyticsEvent.EVENT_VIEW,
                event_value=1,
                metadata={'source': 'article_detail'},
            )
        return super().retrieve(request, *args, **kwargs)

    def perform_create(self, serializer):
        user = self.request.user
        if user.is_authenticated and (user.is_superadmin or user.is_editor or user.is_author):
            extra = {'author': user}
            if user.is_author:
                extra.update({
                    'status': Article.STATUS_UNDER_REVIEW,
                    'is_featured': False,
                    'is_breaking': False,
                })
            serializer.save(**extra)
            return
        from rest_framework.exceptions import PermissionDenied
        raise PermissionDenied('Only authors, editors, and administrators can create articles.')

    def get_permissions(self):
        if self.request.method in ['POST', 'PUT', 'PATCH', 'DELETE']:
            return [permissions.IsAuthenticated()]
        return [permissions.AllowAny()]

    def get_queryset_for_filters(self):
        return self.get_queryset()

    def list(self, request, *args, **kwargs):
        queryset = self.get_queryset_for_filters()

        category_id = request.query_params.get('category')
        if category_id:
            queryset = queryset.filter(category_id=category_id)

        search_query = request.query_params.get('search')
        if search_query:
            search_filter = Q(title__icontains=search_query) | Q(content__icontains=search_query) | Q(slug__icontains=search_query)
            if search_query.isdigit():
                search_filter |= Q(pk=int(search_query))
            queryset = queryset.filter(search_filter)

        queryset = queryset.order_by('-published_at', '-created_at')

        page = self.paginate_queryset(queryset)
        if page is not None:
            serializer = self.get_serializer(page, many=True)
            return self.get_paginated_response(serializer.data)

        serializer = self.get_serializer(queryset, many=True)
        return Response(serializer.data)

    def update(self, request, *args, **kwargs):
        article = self.get_object()
        user = request.user
        if user.is_superadmin or user.is_editor or (user.is_author and article.author_id == user.pk):
            return super().update(request, *args, **kwargs)
        return Response({'detail': 'You do not have permission to edit this article.'}, status=status.HTTP_403_FORBIDDEN)

    def perform_update(self, serializer):
        user = self.request.user
        if user.is_author:
            serializer.save(
                status=Article.STATUS_UNDER_REVIEW,
                is_featured=False,
                is_breaking=False,
            )
            return
        serializer.save()

    def destroy(self, request, *args, **kwargs):
        article = self.get_object()
        user = request.user
        if user.is_superadmin or user.is_editor:
            return super().destroy(request, *args, **kwargs)
        return Response({'detail': 'You do not have permission to delete this article.'}, status=status.HTTP_403_FORBIDDEN)

class RegisterView(APIView):
    permission_classes = [permissions.AllowAny]
    parser_classes = [JSONParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'registration'

    def post(self, request):
        serializer = RegisterSerializer(data=request.data)
        if serializer.is_valid():
            user = serializer.save()
            token, created = Token.objects.get_or_create(user=user)
            return Response({
                'user': {
                    'id': user.id,
                    'username': user.username,
                    'email': user.email,
                },
                'token': token.key,
            }, status=status.HTTP_201_CREATED)
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

class UserDetailView(APIView):
    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        user = request.user
        return Response({
            'id': user.id,
            'username': user.username,
            'email': user.email,
        })


class FeedbackSubmissionView(APIView):
    permission_classes = [permissions.AllowAny]
    parser_classes = [JSONParser]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'feedback'

    def post(self, request):
        serializer = FeedbackSerializer(data=request.data)
        if serializer.is_valid():
            feedback = serializer.save()
            return Response({
                'status': 'success',
                'data': FeedbackSerializer(feedback).data,
            }, status=status.HTTP_201_CREATED)
        return Response({
            'status': 'error',
            'errors': serializer.errors,
        }, status=status.HTTP_400_BAD_REQUEST)


class SystemSettingViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = SystemSetting.objects.order_by('pk')
    serializer_class = SystemSettingSerializer
    permission_classes = [permissions.AllowAny]

    def get_object(self):
        return SystemSetting.get_instance()


class AuditLogViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = AuditLog.objects.select_related('user').all().order_by('-created_at')
    serializer_class = AuditLogSerializer
    permission_classes = [IsMobileAdmin]

    def get_queryset(self):
        return super().get_queryset()


@staff_member_required
def get_news_dashboard_metrics(request):
    """Return admin dashboard metrics using the real analytics models in this project."""
    if not (request.user.is_superadmin or request.user.is_editor):
        return JsonResponse({'detail': 'You do not have permission to view dashboard metrics.'}, status=403)
    today = timezone.now().date()
    total_articles = Article.objects.count()
    published_articles = Article.objects.filter(status=Article.STATUS_PUBLISHED)
    total_news = total_articles
    active_readers = AnalyticsEvent.objects.filter(
        created_at__date=today,
        event_type=AnalyticsEvent.EVENT_VIEW,
        user__isnull=False,
    ).values('user').distinct().count()
    total_daily_views = AnalyticsEvent.objects.filter(
        created_at__date=today,
        event_type=AnalyticsEvent.EVENT_VIEW,
    ).aggregate(total=Sum('event_value'))['total'] or 0
    daily_ad_views = max(int(total_daily_views * 0.22), 0)
    ad_revenue = round(daily_ad_views * 0.045, 2)
    ctr = round((daily_ad_views / max(total_daily_views, 1)) * 100, 2) if total_daily_views else 0
    cpm = round((ad_revenue / max(daily_ad_views, 1)) * 1000, 2) if daily_ad_views else 0

    data = {
        'active_readers': active_readers,
        'total_news': total_news,
        'daily_ad_views': daily_ad_views,
        'ad_revenue': float(ad_revenue),
        'ctr': float(ctr),
        'cpm': float(cpm),
        'published_news': published_articles.count(),
        'daily_views': int(total_daily_views),
    }
    return JsonResponse(data)


class DashboardStatsView(APIView):
    permission_classes = [IsNewsManager]

    def get(self, request):
        return Response(_dashboard_stats())


class DashboardWidgetsView(APIView):
    permission_classes = [IsNewsManager]
    allowed_types = {'metric', 'chart', 'donut'}
    widget_titles = {
        'metric': 'Custom metric',
        'chart': 'Custom chart',
        'donut': 'Audience mix',
    }
    metric_sources = {
        'total_articles': 'total_articles',
        'daily_views': 'daily_views',
        'engagement_volume': 'engagement_volume',
        'active_users': 'active_users',
        'pending_moderations': 'pending_moderations',
        'ad_views': 'ad_views',
        'ad_revenue': 'ad_revenue',
    }

    @staticmethod
    def _summary_values():
        summary = DashboardAnalyticsService.get_summary_metrics()
        extra = DashboardAnalyticsService.build_dashboard_payload()['ad_metrics']
        summary.update({'ad_views': extra['total_ad_views'], 'ad_revenue': extra['ad_revenue']})
        return summary

    @staticmethod
    def _widget_value(widget_type, source):
        summary = DashboardWidgetsView._summary_values()
        source_name = (source or '').strip().lower()
        if widget_type == 'metric' and source_name in summary:
            return summary[source_name]
        return 0

    @staticmethod
    def _normalize_widget(widget, index):
        normalized = dict(widget or {})
        normalized.setdefault('widget_id', f'widget-{index}-{uuid.uuid4().hex[:8]}')
        normalized.setdefault('type', 'metric')
        normalized.setdefault('source', 'daily_views')
        normalized.setdefault('title', DashboardWidgetsView.widget_titles.get(normalized.get('type', 'metric'), 'Custom widget'))
        normalized['value'] = DashboardWidgetsView._widget_value(normalized.get('type', 'metric'), normalized.get('source'))
        return normalized

    def _sync_database(self, widgets, user):
        DashboardWidgetPreference.objects.get_or_create(user=user)
        stored_ids = []
        for index, widget in enumerate(widgets):
            widget_id = widget.get('widget_id') or f'widget-{index}-{uuid.uuid4().hex[:8]}'
            widget['widget_id'] = widget_id
            widget['type'] = (widget.get('type') or 'metric').lower()
            widget['source'] = (widget.get('source') or 'daily_views').lower()
            widget['title'] = str(widget.get('title') or self.widget_titles.get(widget['type'], 'Custom widget')).strip() or self.widget_titles.get(widget['type'], 'Custom widget')
            widget['value'] = self._widget_value(widget['type'], widget['source'])
            DashboardWidgetConfig.objects.update_or_create(
                widget_id=widget_id,
                defaults={
                    'user': user,
                    'widget_type': widget['type'],
                    'title': widget['title'],
                    'value': widget['value'],
                    'source': widget['source'],
                    'position': index,
                },
            )
            stored_ids.append(widget_id)

        DashboardWidgetConfig.objects.filter(user=user).exclude(
            widget_id__in=stored_ids,
        ).delete()
        return widgets

    def _get_widgets(self, request):
        user = request.user
        session_key = f'dashboard_widgets_user_{user.pk}'
        if session_key in request.session:
            widgets = list(request.session[session_key])
        else:
            user_configs = list(
                DashboardWidgetConfig.objects.filter(user=user).order_by(
                    'position',
                    'created_at',
                ),
            )
            has_preference = DashboardWidgetPreference.objects.filter(
                user=user,
            ).exists()
            if has_preference or user_configs:
                default_widgets = [
                    {
                        'widget_id': item.widget_id,
                        'type': item.widget_type,
                        'title': item.title,
                        'value': item.value,
                        'source': item.source,
                    }
                    for item in user_configs
                ]
            else:
                legacy_widgets = request.session.get('dashboard_widgets')
                legacy_owner = request.session.get('dashboard_widgets_owner')
                if legacy_widgets is not None and legacy_owner is None:
                    default_widgets = list(legacy_widgets)
                else:
                    default_widgets = [
                        {
                            'widget_id': item.widget_id,
                            'type': item.widget_type,
                            'title': item.title,
                            'value': item.value,
                            'source': item.source,
                        }
                        for item in DashboardWidgetConfig.objects.filter(
                            user__isnull=True,
                        ).order_by('position', 'created_at')
                    ]
                default_widgets = [
                    {**widget, 'widget_id': f'widget-{uuid.uuid4().hex}'}
                    for widget in default_widgets
                ]

            widgets = default_widgets

        normalized = [
            self._normalize_widget(widget, index)
            for index, widget in enumerate(widgets)
        ]
        normalized = self._sync_database(normalized, user)
        request.session[session_key] = normalized
        request.session['dashboard_widgets'] = normalized
        request.session['dashboard_widgets_owner'] = user.pk
        request.session.modified = True
        return normalized

    def get(self, request):
        return Response({'widgets': self._get_widgets(request)}, status=status.HTTP_200_OK)

    def post(self, request):
        widget_type = (request.data.get('widget_type') or request.POST.get('widget_type') or '').strip().lower()

        if widget_type not in self.allowed_types:
            return Response({'detail': 'Unsupported widget type.'}, status=status.HTTP_400_BAD_REQUEST)

        widgets = self._get_widgets(request)
        source = 'daily_views' if widget_type == 'metric' else 'engagement_volume'
        widgets.append({
            'widget_id': f'widget-{len(widgets)}-{uuid.uuid4().hex[:8]}',
            'type': widget_type,
            'source': source,
            'title': self.widget_titles.get(widget_type, 'Custom widget'),
            'value': self._widget_value(widget_type, source),
        })

        widgets = self._sync_database(widgets, request.user)
        request.session['dashboard_widgets'] = widgets
        request.session.modified = True
        return Response({'widgets': widgets}, status=status.HTTP_201_CREATED)

    def patch(self, request):
        widget_id = request.data.get('widget_id') or request.data.get('id')
        if not widget_id:
            return Response({'detail': 'Widget id is required.'}, status=status.HTTP_400_BAD_REQUEST)

        widgets = self._get_widgets(request)
        widget = next((item for item in widgets if item.get('widget_id') == widget_id), None)
        if widget is None:
            return Response({'detail': 'Widget not found.'}, status=status.HTTP_404_NOT_FOUND)

        new_type = (request.data.get('widget_type') or widget.get('type') or '').strip().lower()
        if new_type and new_type not in self.allowed_types:
            return Response({'detail': 'Unsupported widget type.'}, status=status.HTTP_400_BAD_REQUEST)

        title = request.data.get('title')
        value = request.data.get('value')
        source = request.data.get('source')

        if title is not None:
            widget['title'] = str(title).strip() or widget.get('title')
        if new_type:
            widget['type'] = new_type
        if source is not None:
            widget['source'] = str(source).strip().lower() or widget.get('source', 'daily_views')
        if value is not None:
            try:
                widget['value'] = int(value)
            except (TypeError, ValueError):
                widget['value'] = self._widget_value(widget.get('type', 'metric'), widget.get('source'))
        widget['value'] = self._widget_value(widget.get('type', 'metric'), widget.get('source'))

        widgets = self._sync_database(widgets, request.user)
        request.session['dashboard_widgets'] = widgets
        request.session.modified = True
        return Response({'widgets': widgets}, status=status.HTTP_200_OK)

    def delete(self, request):
        widget_id = request.data.get('widget_id') or request.data.get('id')
        if not widget_id:
            return Response({'detail': 'Widget id is required.'}, status=status.HTTP_400_BAD_REQUEST)

        widgets = self._get_widgets(request)
        updated_widgets = [item for item in widgets if item.get('widget_id') != widget_id]
        updated_widgets = self._sync_database(updated_widgets, request.user)
        request.session['dashboard_widgets'] = updated_widgets
        request.session.modified = True
        return Response({'widgets': updated_widgets}, status=status.HTTP_200_OK)


class AnalyticsDashboardView(APIView):
    authentication_classes = [SessionAuthentication, TokenAuthentication]
    permission_classes = [IsNewsManager]

    def get(self, request):
        user = request.user
        timeframe = (request.query_params.get('timeframe') or 'daily').strip().lower()
        days = {'hourly': 1, 'daily': 7, 'weekly': 30, 'monthly': 180, 'all': 3650}.get(timeframe, 7)
        payload = DashboardAnalyticsService.build_dashboard_payload(days=days, timeframe=timeframe)
        if request.META.get('HTTP_ACCEPT', '').startswith('text/html'):
            return render(request, 'analytics_dashboard.html', {'payload': payload, 'timeframe': timeframe})
        return Response(payload)
