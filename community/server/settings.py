import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT.parents[1] / "motion"))
DEV = os.getenv("MOCHIRA_ENV") == "development"
SECRET_KEY = os.environ["SECRET_KEY"]
ALLOWED_HOSTS = os.getenv("HOSTS", "localhost,127.0.0.1,testserver").split(",")
ORIGIN = os.getenv("ORIGIN", "http://localhost:8080").rstrip("/")
if not DEV and not ORIGIN.startswith("https://"):
    raise ValueError("HTTPS required")
GITHUB_ID = os.getenv("GITHUB_ID")
GITHUB_SECRET = os.getenv("GITHUB_SECRET")
MOCK = DEV and os.getenv("MOCK_LOGIN") == "1"
ROOT_URLCONF = "store.urls"
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"
USE_TZ = True
INSTALLED_APPS = [
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "rest_framework",
    "store",
]
MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
]
SESSION_COOKIE_SECURE = CSRF_COOKIE_SECURE = not DEV
SESSION_COOKIE_SAMESITE = "Lax"
CSRF_TRUSTED_ORIGINS = [ORIGIN]
SECURE_PROXY_SSL_HEADER = ("HTTP_X_FORWARDED_PROTO", "https")
REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": [
        "store.auth.Bearer",
        "rest_framework.authentication.SessionAuthentication",
    ],
    "DEFAULT_PERMISSION_CLASSES": ["rest_framework.permissions.IsAuthenticatedOrReadOnly"],
    "DEFAULT_RENDERER_CLASSES": ["rest_framework.renderers.JSONRenderer"],
    "DEFAULT_THROTTLE_CLASSES": [
        "rest_framework.throttling.AnonRateThrottle",
        "rest_framework.throttling.UserRateThrottle",
    ],
    "DEFAULT_THROTTLE_RATES": {"anon": "180/min", "user": "300/min"},
}
DATABASES = {"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": ROOT / "dev.sqlite3"}}
if os.getenv("POSTGRES_HOST"):
    DATABASES["default"] = dict(
        ENGINE="django.db.backends.postgresql",
        HOST=os.environ["POSTGRES_HOST"],
        NAME="mochira",
        USER="mochira",
        PASSWORD=os.environ["POSTGRES_PASSWORD"],
    )
MEDIA_ROOT = ROOT / "media"
S3 = os.getenv("S3_ENDPOINT")
CELERY_BROKER_URL = os.getenv("REDIS_URL", "redis://localhost:6379")
CELERY_TASK_ALWAYS_EAGER = DEV and not os.getenv("REDIS_URL")
CELERY_TASK_TIME_LIMIT = 60
CELERY_WORKER_PREFETCH_MULTIPLIER = 1
FILE_UPLOAD_MAX_MEMORY_SIZE = 1024 * 1024
DATA_UPLOAD_MAX_MEMORY_SIZE = 1024 * 1024
