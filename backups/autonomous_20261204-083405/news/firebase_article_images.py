import json
import logging
import os
import re
import uuid
from threading import Lock

import firebase_admin
from django.conf import settings
from django.core.exceptions import ValidationError as DjangoValidationError
from django.http import HttpResponse
from firebase_admin import auth as firebase_auth, credentials, firestore
from firebase_admin.exceptions import FirebaseError
from google.api_core.exceptions import GoogleAPICallError, InvalidArgument
from rest_framework import permissions, status
from rest_framework.authentication import BaseAuthentication, get_authorization_header
from rest_framework.exceptions import APIException, AuthenticationFailed
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.views import APIView

from .validators import validate_image_upload


logger = logging.getLogger(__name__)
FIRESTORE_DOCUMENT_MAX_BYTES = 1_048_576
FIRESTORE_IMAGE_METADATA_RESERVE_BYTES = 1_024
MAX_FIRESTORE_IMAGE_BYTES = (
    FIRESTORE_DOCUMENT_MAX_BYTES - FIRESTORE_IMAGE_METADATA_RESERVE_BYTES
)
FIRESTORE_IMAGE_CONTENT_TYPES = {
    '.jpg': 'image/jpeg',
    '.jpeg': 'image/jpeg',
    '.png': 'image/png',
    '.webp': 'image/webp',
}
_IMAGE_APP_NAME = 'ven-article-image-api'
_IMAGE_AUTH_EMULATOR_APP_NAME = f'{_IMAGE_APP_NAME}-auth-emulator'
_IMAGE_APP_LOCK = Lock()
_AUTH_EMULATOR_HOST_ENV_VAR = 'FIREBASE_AUTH_EMULATOR_HOST'
_AUTH_EMULATOR_HOST = '127.0.0.1:9099'
_AUTH_EMULATOR_PROJECT_ID = 'ven-app-eefd2'


class FirebaseArticleImageConfigurationError(Exception):
    pass


class FirebaseArticleImageServiceUnavailable(APIException):
    status_code = status.HTTP_503_SERVICE_UNAVAILABLE
    default_detail = 'A required Firebase service is temporarily unavailable.'
    default_code = 'firebase_unavailable'


def _firebase_app():
    if _AUTH_EMULATOR_HOST_ENV_VAR in os.environ:
        emulator_host = os.environ[_AUTH_EMULATOR_HOST_ENV_VAR].strip()
        if emulator_host != _AUTH_EMULATOR_HOST:
            raise FirebaseArticleImageConfigurationError(
                f'{_AUTH_EMULATOR_HOST_ENV_VAR} must be {_AUTH_EMULATOR_HOST}.'
            )

        project_id = os.environ.get('FIREBASE_PROJECT_ID', '').strip()
        if project_id != _AUTH_EMULATOR_PROJECT_ID:
            raise FirebaseArticleImageConfigurationError(
                f'FIREBASE_PROJECT_ID must be {_AUTH_EMULATOR_PROJECT_ID} '
                'for the local Auth Emulator.'
            )
        app_name = _IMAGE_AUTH_EMULATOR_APP_NAME
        options = {'projectId': project_id}
        certificate = None
    else:
        project_id = os.environ.get('FIREBASE_PROJECT_ID', '').strip()
        service_account_json = os.environ.get(
            'FIREBASE_SERVICE_ACCOUNT_JSON',
            '',
        ).strip()
        if not project_id or not service_account_json:
            raise FirebaseArticleImageConfigurationError(
                'FIREBASE_PROJECT_ID and FIREBASE_SERVICE_ACCOUNT_JSON '
                'must be configured.'
            )
        try:
            service_account = json.loads(service_account_json)
        except json.JSONDecodeError as error:
            raise FirebaseArticleImageConfigurationError(
                'FIREBASE_SERVICE_ACCOUNT_JSON must contain valid '
                'service-account JSON.'
            ) from error
        if (
            not isinstance(service_account, dict)
            or service_account.get('project_id') != project_id
        ):
            raise FirebaseArticleImageConfigurationError(
                'Firebase service-account project does not match '
                'FIREBASE_PROJECT_ID.'
            )
        try:
            certificate = credentials.Certificate(service_account)
        except (ValueError, KeyError) as error:
            raise FirebaseArticleImageConfigurationError(
                'Firebase service-account configuration is invalid.'
            ) from error
        app_name = _IMAGE_APP_NAME
        options = {'projectId': project_id}

    with _IMAGE_APP_LOCK:
        try:
            app = firebase_admin.get_app(app_name)
        except ValueError:
            try:
                if certificate is None:
                    app = firebase_admin.initialize_app(
                        options=options,
                        name=app_name,
                    )
                else:
                    app = firebase_admin.initialize_app(
                        certificate,
                        options,
                        name=app_name,
                    )
            except (ValueError, KeyError) as error:
                raise FirebaseArticleImageConfigurationError(
                    'Firebase service-account configuration is invalid.'
                ) from error

    if app.project_id != project_id:
        raise FirebaseArticleImageConfigurationError(
            'Initialized Firebase app does not match FIREBASE_PROJECT_ID.'
        )
    return app


def _verify_firebase_id_token(id_token):
    return firebase_auth.verify_id_token(
        id_token,
        app=_firebase_app(),
        check_revoked=True,
    )


def _firebase_firestore_client():
    return firestore.client(app=_firebase_app())


def _image_url(request, article_id, version):
    scheme = 'http' if settings.DEBUG else 'https'
    return (
        f'{scheme}://{request.get_host()}/api/v1/articles/{article_id}/image/'
        f'?v={version}'
    )


def _article_image_bytes_match_type(image_bytes, content_type):
    if not isinstance(image_bytes, (bytes, bytearray, memoryview)):
        return False
    image_bytes = bytes(image_bytes)
    if not image_bytes or len(image_bytes) > MAX_FIRESTORE_IMAGE_BYTES:
        return False
    if content_type == 'image/jpeg':
        return image_bytes.startswith(b'\xff\xd8\xff')
    if content_type == 'image/png':
        return image_bytes.startswith(b'\x89PNG\r\n\x1a\n')
    if content_type == 'image/webp':
        return (
            len(image_bytes) >= 12
            and image_bytes[:4] == b'RIFF'
            and image_bytes[8:12] == b'WEBP'
        )
    return False


class FirebaseArticleImagePrincipal:
    is_authenticated = True
    is_active = True
    is_superadmin = True

    def __init__(self, uid):
        self.uid = uid
        self.pk = uid
        self.username = uid


class FirebaseArticleImageAuthentication(BaseAuthentication):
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
            claims = _verify_firebase_id_token(id_token)
        except FirebaseArticleImageConfigurationError as error:
            raise FirebaseArticleImageServiceUnavailable(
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
                'Firebase identity provider error for article image API: %s',
                error.code,
            )
            raise FirebaseArticleImageServiceUnavailable(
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
            role_document = _firebase_firestore_client().collection(
                'adminRoles',
            ).document(uid).get()
        except FirebaseArticleImageConfigurationError as error:
            raise FirebaseArticleImageServiceUnavailable(
                'Firebase Firestore is not configured for admin authorization.',
            ) from error
        except (FirebaseError, GoogleAPICallError) as error:
            logger.error(
                'Firebase role lookup failed for article image API: %s',
                type(error).__name__,
            )
            raise FirebaseArticleImageServiceUnavailable(
                'Firebase admin authorization is temporarily unavailable.',
            ) from error

        role = role_document.to_dict() if role_document.exists else None
        if not isinstance(role, dict) or role.get('role') != 'superadmin':
            raise AuthenticationFailed(
                'The Firebase Super Admin role is not active.',
            )
        return FirebaseArticleImagePrincipal(uid), claims


class FirebaseArticleImagePermission(permissions.BasePermission):
    def has_permission(self, request, view):
        user = request.user
        return bool(
            user
            and user.is_authenticated
            and user.is_active
            and user.is_superadmin
        )


class FirebaseArticleImageView(APIView):
    authentication_classes = [FirebaseArticleImageAuthentication]
    parser_classes = [MultiPartParser, FormParser]

    def get_permissions(self):
        if self.request.method == 'GET':
            return [permissions.AllowAny()]
        return [FirebaseArticleImagePermission()]

    def _article_ref(self, article_id):
        if not re.fullmatch(r'[A-Za-z0-9_-]{1,128}', article_id):
            return None
        return _firebase_firestore_client().collection('news').document(
            article_id,
        )

    def get(self, request, article_id):
        try:
            article_ref = self._article_ref(article_id)
            if article_ref is None:
                return Response(
                    {'detail': 'Article ID is invalid.'},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            article_snapshot = article_ref.get()
            if not article_snapshot.exists:
                return Response(status=status.HTTP_404_NOT_FOUND)
            article_data = article_snapshot.to_dict() or {}
            is_admin = bool(
                request.user.is_authenticated
                and getattr(request.user, 'is_superadmin', False)
            )
            if not is_admin and article_data.get('status') != 'published':
                return Response(status=status.HTTP_404_NOT_FOUND)

            image = article_ref.collection('images').document('cover').get()
            if not image.exists:
                return Response(status=status.HTTP_404_NOT_FOUND)
            image_data = image.to_dict() or {}
        except FirebaseArticleImageConfigurationError as error:
            logger.error(
                'Firestore article image configuration is unavailable: %s',
                error,
            )
            return Response(
                {'detail': 'Article images are temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        except (FirebaseError, GoogleAPICallError) as error:
            logger.error(
                'Firestore article image read failed: %s',
                type(error).__name__,
            )
            return Response(
                {'detail': 'Article images are temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        image_bytes = image_data.get('data')
        content_type = image_data.get('contentType')
        if (
            not isinstance(content_type, str)
            or not _article_image_bytes_match_type(image_bytes, content_type)
        ):
            logger.error('Stored Firestore article image has invalid bytes or MIME type.')
            return Response(
                {'detail': 'The stored article image is invalid.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        response = HttpResponse(bytes(image_bytes), content_type=content_type)
        response['Cache-Control'] = (
            'public, max-age=31536000, immutable'
            if article_data.get('status') == 'published'
            else 'private, no-store'
        )
        return response

    def put(self, request, article_id):
        upload = request.FILES.get('image')
        if upload is None:
            return Response(
                {'detail': 'An image file is required.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if upload.size > MAX_FIRESTORE_IMAGE_BYTES:
            return Response(
                {
                    'detail': (
                        'The image exceeds the available Firestore document '
                        'size. Choose a smaller image.'
                    ),
                    'maxImageBytes': MAX_FIRESTORE_IMAGE_BYTES,
                },
                status=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            )

        content_type = FIRESTORE_IMAGE_CONTENT_TYPES.get(
            os.path.splitext(upload.name)[1].lower(),
        )
        if content_type is None:
            return Response(
                {'detail': 'Use a JPEG, PNG, or WebP image.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        try:
            validate_image_upload(upload)
        except DjangoValidationError as error:
            return Response(
                {'detail': error.messages[0] if error.messages else 'Invalid image upload.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        image_bytes = upload.read()
        if not _article_image_bytes_match_type(image_bytes, content_type):
            return Response(
                {'detail': 'Image content does not match its file type.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            article_ref = self._article_ref(article_id)
            if article_ref is None:
                return Response(
                    {'detail': 'Article ID is invalid.'},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            article_snapshot = article_ref.get()
            if not article_snapshot.exists:
                return Response(status=status.HTTP_404_NOT_FOUND)

            image_url = _image_url(request, article_id, uuid.uuid4().hex)
            batch = _firebase_firestore_client().batch()
            batch.set(
                article_ref.collection('images').document('cover'),
                {
                    'data': image_bytes,
                    'contentType': content_type,
                    'updatedAt': firestore.SERVER_TIMESTAMP,
                },
            )
            batch.set(
                article_ref,
                {
                    'imageContentType': content_type,
                    'imageUrl': image_url,
                    'imageUpdatedAt': firestore.SERVER_TIMESTAMP,
                    'image_url': firestore.DELETE_FIELD,
                    'cover_image': firestore.DELETE_FIELD,
                    'imageStoragePath': firestore.DELETE_FIELD,
                    'updatedAt': firestore.SERVER_TIMESTAMP,
                },
                merge=True,
            )
            batch.commit()
        except InvalidArgument:
            return Response(
                {
                    'detail': (
                        'The image and Firestore metadata exceed the 1 MiB '
                        'document limit. Choose a smaller image.'
                    ),
                },
                status=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            )
        except FirebaseArticleImageConfigurationError as error:
            logger.error(
                'Firestore article image configuration is unavailable: %s',
                error,
            )
            return Response(
                {'detail': 'Article images are temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        except (FirebaseError, GoogleAPICallError) as error:
            logger.error(
                'Firestore article image write failed: %s',
                type(error).__name__,
            )
            return Response(
                {'detail': 'The article image could not be saved.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )

        return Response(
            {
                'imageContentType': content_type,
                'imageUrl': image_url,
                'updated': True,
            },
            status=status.HTTP_200_OK,
        )

    def delete(self, request, article_id):
        try:
            article_ref = self._article_ref(article_id)
            if article_ref is None:
                return Response(
                    {'detail': 'Article ID is invalid.'},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            article_snapshot = article_ref.get()
            if not article_snapshot.exists:
                return Response(status=status.HTTP_404_NOT_FOUND)

            batch = _firebase_firestore_client().batch()
            batch.delete(
                article_ref.collection('images').document('cover'),
            )
            batch.set(
                article_ref,
                {
                    'imageContentType': firestore.DELETE_FIELD,
                    'imageUpdatedAt': firestore.DELETE_FIELD,
                    'imageUrl': firestore.DELETE_FIELD,
                    'image_url': firestore.DELETE_FIELD,
                    'cover_image': firestore.DELETE_FIELD,
                    'imageStoragePath': firestore.DELETE_FIELD,
                    'updatedAt': firestore.SERVER_TIMESTAMP,
                },
                merge=True,
            )
            batch.commit()
        except FirebaseArticleImageConfigurationError as error:
            logger.error(
                'Firestore article image configuration is unavailable: %s',
                error,
            )
            return Response(
                {'detail': 'Article images are temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        except (FirebaseError, GoogleAPICallError) as error:
            logger.error(
                'Firestore article image delete failed: %s',
                type(error).__name__,
            )
            return Response(
                {'detail': 'The article image could not be removed.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        return Response(status=status.HTTP_204_NO_CONTENT)
