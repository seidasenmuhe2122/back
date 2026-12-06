import hashlib
import logging

from django.conf import settings
from django.contrib.auth.signals import user_login_failed
from django.core.cache import cache
from django.dispatch import receiver
from rest_framework.throttling import BaseThrottle


logger = logging.getLogger(__name__)
LOGIN_PATHS = {
    f'/{settings.ADMIN_URL}login'.rstrip('/'),
    '/admin/login',
    '/api/login',
    '/api/admin/login',
}


def _login_scope(path):
    return 'admin' if path.rstrip('/') == '/api/admin/login' else 'default'


def get_client_ip(request):
    return BaseThrottle().get_ident(request) or 'unknown'


def login_failure_cache_keys(client_ip, scope='default'):
    client_hash = hashlib.sha256((client_ip or 'unknown').encode('utf-8')).hexdigest()
    prefix = 'auth-admin-login' if scope == 'admin' else 'auth-login'
    return (
        f'{prefix}-failures:{client_hash}',
        f'{prefix}-block:{client_hash}',
    )


def is_login_ip_blocked(client_ip, scope='default'):
    _, block_key = login_failure_cache_keys(client_ip, scope)
    return bool(cache.get(block_key))


def clear_login_failures(client_ip, scope='default'):
    cache.delete_many(login_failure_cache_keys(client_ip, scope))


@receiver(user_login_failed, dispatch_uid='news.temporary_login_ip_lockout')
def record_failed_login(sender, credentials, request=None, **kwargs):
    if (
        request is None
        or request.method != 'POST'
        or request.path_info.rstrip('/') not in LOGIN_PATHS
    ):
        return

    client_ip = get_client_ip(request)
    scope = _login_scope(request.path_info)

    failure_key, block_key = login_failure_cache_keys(client_ip, scope)
    lockout_seconds = settings.AUTH_LOGIN_LOCKOUT_SECONDS

    try:
        if cache.add(failure_key, 1, timeout=lockout_seconds):
            failures = 1
        else:
            try:
                failures = cache.incr(failure_key)
            except ValueError:
                cache.set(failure_key, 1, timeout=lockout_seconds)
                failures = 1

        if failures >= settings.AUTH_LOGIN_FAILURE_LIMIT:
            cache.set(block_key, True, timeout=lockout_seconds)
    except Exception:
        logger.exception('Could not record failed login attempt.')