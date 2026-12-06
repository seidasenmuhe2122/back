import os
import runpy
from pathlib import Path
from unittest.mock import patch

from django.test import SimpleTestCase


class RenderGunicornEntrypointTests(SimpleTestCase):
    def test_configured_gunicorn_module_exports_the_django_application(self):
        from app import app
        from myapp.wsgi import application

        self.assertIs(app, application)

    def test_gunicorn_binds_publicly_to_the_render_port(self):
        config_path = Path(__file__).resolve().parent.parent / 'gunicorn.conf.py'
        with patch.dict(os.environ, {'PORT': '12345'}):
            config = runpy.run_path(str(config_path))

        self.assertEqual(config['bind'], '0.0.0.0:12345')
