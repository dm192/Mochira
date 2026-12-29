import base64
import hashlib
import re
import secrets
from datetime import timedelta
from urllib.parse import urlencode
import requests
from django.conf import settings
from django.contrib.auth import login
from django.db import transaction
from django.http import HttpResponseBadRequest, JsonResponse
from django.shortcuts import redirect
from django.utils.timezone import now
from django.views.decorators.csrf import ensure_csrf_cookie
from django.views.decorators.http import require_POST
from rest_framework.authentication import BaseAuthentication
from rest_framework.exceptions import AuthenticationFailed
from .models import Grant, User, Profile


def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()


class Bearer(BaseAuthentication):
    def authenticate(self, request):
        value = request.headers.get("Authorization", "")
        if not value.startswith("Bearer "):
            return None
        grant = Grant.objects.filter(
            digest=digest(value[7:]), challenge="", expires__gt=now(), user__is_active=True
        ).first()
        if not grant:
            raise AuthenticationFailed("Expired token")
        return grant.user, grant


def begin(request):
    state = secrets.token_urlsafe(32)
    port = request.GET.get("port", "")
    challenge = request.GET.get("challenge", "")
    if port and not (
        re.fullmatch("[0-9]{4,5}", port)
        and 1024 <= int(port) <= 65535
        and re.fullmatch("[A-Za-z0-9_-]{43}", challenge)
    ):
        return HttpResponseBadRequest()
    request.session["oauth"] = [state, port, challenge, now().timestamp()]
    if settings.MOCK:
        role = request.GET.get("demo", "creator")
        return redirect("/auth/callback?" + urlencode(dict(state=state, demo=role)))
    if not settings.GITHUB_ID:
        return HttpResponseBadRequest("Configure GitHub OAuth")
    return redirect(
        "https://github.com/login/oauth/authorize?"
        + urlencode(
            dict(
                client_id=settings.GITHUB_ID,
                state=state,
                redirect_uri=settings.ORIGIN + "/auth/callback",
            )
        )
    )


def callback(request):
    state, port, challenge, started = request.session.pop("oauth", ["", "", "", 0])
    if (
        not state
        or not secrets.compare_digest(state.encode(), request.GET.get("state", "").encode())
        or now().timestamp() - started > 600
    ):
        return HttpResponseBadRequest("Invalid state")
    if settings.MOCK:
        reviewer = request.GET.get("demo") == "reviewer"
        uid = -2 if reviewer else -1
        name = "Reviewer" if reviewer else "Creator"
    else:
        token = (
            requests.post(
                "https://github.com/login/oauth/access_token",
                headers={"Accept": "application/json"},
                data=dict(
                    client_id=settings.GITHUB_ID,
                    client_secret=settings.GITHUB_SECRET,
                    code=request.GET.get("code"),
                    redirect_uri=settings.ORIGIN + "/auth/callback",
                ),
                timeout=10,
            )
            .json()
            .get("access_token")
        )
        if not token:
            return HttpResponseBadRequest("GitHub authorization failed")
        response = requests.get(
            "https://api.github.com/user", headers={"Authorization": "Bearer " + token}, timeout=10
        )
        response.raise_for_status()
        uid, name = response.json()["id"], response.json()["login"]
    with transaction.atomic():
        profile = Profile.objects.filter(github=uid).first()
        if not profile:
            user = User.objects.create_user("github-" + str(uid), is_staff=settings.MOCK and uid == -2)
            profile = Profile.objects.create(user=user, github=uid, display=name)
        user = profile.user
        if not user.is_active:
            return HttpResponseBadRequest("Account disabled")
    login(request, user)
    if port:
        code = secrets.token_urlsafe(32)
        Grant.objects.create(
            user=user, digest=digest(code), challenge=challenge, expires=now() + timedelta(minutes=2)
        )
        return redirect("http://127.0.0.1:" + port + "/callback?code=" + code)
    return redirect("/")


@require_POST
@transaction.atomic
def exchange(request):
    # No session credentials are used by the desktop code exchange.
    proof = (
        base64.urlsafe_b64encode(hashlib.sha256(request.POST.get("verifier", "").encode()).digest())
        .decode()
        .rstrip("=")
    )
    grant = (
        Grant.objects.select_for_update()
        .filter(digest=digest(request.POST.get("code", "")), challenge=proof, expires__gt=now())
        .first()
    )
    if not grant:
        return HttpResponseBadRequest("Invalid code")
    secret = secrets.token_urlsafe(40)
    grant.digest = digest(secret)
    grant.challenge = ""
    grant.expires = now() + timedelta(days=30)
    grant.save()
    return JsonResponse({"token": secret})


@ensure_csrf_cookie
def config(request):
    return JsonResponse({"demo": settings.MOCK})
