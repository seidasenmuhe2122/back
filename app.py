"""Compatibility entry point for Render's configured ``gunicorn app:app``."""

from myapp.wsgi import application as app
