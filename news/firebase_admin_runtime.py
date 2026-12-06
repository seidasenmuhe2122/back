"""Minimal Firebase Admin SDK runtime used only by the Render notification gateway."""
import json
import os
from threading import Lock

import firebase_admin
from firebase_admin import credentials, firestore

_lock = Lock()
_APP_NAME = 'ven-app-notification-gateway'


class FirebaseGatewayConfigurationError(RuntimeError):
    pass


def firebase_app():
    project_id = os.environ.get('FIREBASE_PROJECT_ID', '').strip()
    raw_credentials = os.environ.get('FIREBASE_SERVICE_ACCOUNT_JSON', '').strip()
    if not project_id or not raw_credentials:
        raise FirebaseGatewayConfigurationError('Firebase notification gateway is not configured.')
    try:
        service_account = json.loads(raw_credentials)
    except json.JSONDecodeError as error:
        raise FirebaseGatewayConfigurationError('Firebase notification gateway credentials are invalid.') from error
    if not isinstance(service_account, dict) or service_account.get('project_id') != project_id:
        raise FirebaseGatewayConfigurationError('Firebase project configuration does not match.')
    with _lock:
        try:
            app = firebase_admin.get_app(_APP_NAME)
        except ValueError:
            try:
                app = firebase_admin.initialize_app(
                    credentials.Certificate(service_account),
                    {'projectId': project_id},
                    name=_APP_NAME,
                )
            except (ValueError, KeyError) as error:
                raise FirebaseGatewayConfigurationError('Firebase notification gateway credentials are invalid.') from error
    if app.project_id != project_id:
        raise FirebaseGatewayConfigurationError('Firebase project configuration does not match.')
    return app


def firestore_client():
    return firestore.client(app=firebase_app())
