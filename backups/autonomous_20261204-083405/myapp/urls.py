"""VEN APP Django routes, including the trusted Render notification gateway."""
import os
import logging
from functools import partial

from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.db import DatabaseError, connection
from django.http import JsonResponse
from django.urls import include, path, re_path
from django.views.generic import TemplateView
from django.views.static import serve
from django.contrib.staticfiles.views import serve as serve_staticfiles

from news.notification_gateway import NotificationGatewayView
from news.views import ArticleDetailView, HomePageView

logger = logging.getLogger(__name__)


def health_check(request):
    try:
        with connection.cursor() as cursor:
            cursor.execute('SELECT 1')
            cursor.fetchone()
    except DatabaseError:
        logger.error('Health check failed because the database is unavailable.')
        return JsonResponse({'status': 'error', 'service': 'myapp'}, status=503)
    return JsonResponse({'status': 'ok', 'service': 'myapp'}, status=200)


urlpatterns = [
    path('healthz/', health_check, name='healthz'),
    path(
        'privacy-policy/',
        TemplateView.as_view(template_name='privacy_policy.html'),
        name='privacy_policy',
    ),
    path(
        'account-deletion/',
        TemplateView.as_view(template_name='account_deletion.html'),
        name='account_deletion',
    ),
    path('', HomePageView.as_view(), name='home'),
    path('home/', HomePageView.as_view(), name='home_alias'),
    path('article/<slug:slug>/', ArticleDetailView.as_view(), name='article_detail'),
    path('admin/', admin.site.urls),
    path(settings.ADMIN_URL, include((admin.site.get_urls(), 'admin'), namespace='custom_admin')),
    path('api/', include('news.urls')),
    path('api/v1/', include('news.urls')),
    path('api/v1/admin/notifications/', NotificationGatewayView.as_view(), name='notification-gateway'),
]

if settings.DEBUG:
    urlpatterns += static(settings.STATIC_URL, document_root=settings.STATIC_ROOT)
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)
elif os.environ.get('DJANGO_ENV', '').lower() != 'production':
    urlpatterns += [
        re_path(r'^static/(?P<path>.*)$', partial(serve_staticfiles, insecure=True)),
        re_path(r'^media/(?P<path>.*)$', partial(serve, document_root=settings.MEDIA_ROOT)),
    ]
