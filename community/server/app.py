import os
from celery import Celery
from django.core.wsgi import get_wsgi_application

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "settings")
worker = Celery("mochira")
worker.config_from_object("django.conf:settings", namespace="CELERY")
worker.autodiscover_tasks()
application = get_wsgi_application()
