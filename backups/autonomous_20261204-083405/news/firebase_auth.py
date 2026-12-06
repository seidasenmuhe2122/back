import os
from threading import Lock

import firebase_admin
from firebase_admin import auth as firebase_auth

from .firebase_notifications import (
    FirebaseConfigurationError,
    _firebase_app as _firebase_notifications_app,
)

_AUTH_EMULATOR_HOST_ENV_VAR = 'FIREBASE_AUTH_EMULATOR_HOST'
_AUTH_EMULATOR_HOST = '127.0.0.1:9099'
_AUTH_EMULATOR_PROJECT_ID = 'ven-app-eefd2'
_AUTH_EMULATOR_APP_NAME = 'ven-auth-emulator'
_auth_emulator_app_lock = Lock()


def _firebase_app():
    if _AUTH_EMULATOR_HOST_ENV_VAR not in os.environ:
        return _firebase_notifications_app()

    emulator_host = os.environ[_AUTH_EMULATOR_HOST_ENV_VAR].strip()
    if emulator_host != _AUTH_EMULATOR_HOST:
        raise FirebaseConfigurationError(
            f'{_AUTH_EMULATOR_HOST_ENV_VAR} must be {_AUTH_EMULATOR_HOST}.'
        )

    project_id = os.environ.get('FIREBASE_PROJECT_ID', '').strip()
    if project_id != _AUTH_EMULATOR_PROJECT_ID:
        raise FirebaseConfigurationError(
            'FIREBASE_PROJECT_ID must be ven-app-eefd2 for the local Auth Emulator.'
        )

    with _auth_emulator_app_lock:
        try:
            app = firebase_admin.get_app(_AUTH_EMULATOR_APP_NAME)
        except ValueError:
            app = firebase_admin.initialize_app(
                options={'projectId': project_id},
                name=_AUTH_EMULATOR_APP_NAME,
            )

    if app.project_id != _AUTH_EMULATOR_PROJECT_ID:
        raise FirebaseConfigurationError(
            'The initialized Firebase Auth Emulator app has an unexpected project ID.'
        )
    return app


def verify_firebase_id_token(id_token):
    return firebase_auth.verify_id_token(
        id_token,
        app=_firebase_app(),
        check_revoked=True,
    )
