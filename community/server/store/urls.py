import hashlib, re, uuid
from django.contrib.auth import logout
from django.db import transaction, IntegrityError
from django.db.models import Count, Q
from django.http import FileResponse
from django.shortcuts import get_object_or_404
from django.urls import path
from django.views.decorators.csrf import csrf_exempt
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.exceptions import PermissionDenied, ValidationError
from . import auth, tasks
from .releases import client_releases
from .models import Work, Version, Favorite, Audit


def author(work):
    return work.owner.profile.display


def info(v, full=False):
    d = dict(
        id=v.pk,
        work=v.work_id,
        version=v.number,
        state=v.state,
        sha256=v.sha256,
        notes=v.notes,
        author=author(v.work),
        manifest=v.manifest,
        name=v.manifest.get("name", v.work.name),
        owner=v.work.owner_id,
        category=v.work.category,
        created=v.created,
    )
    if full:
        d["preview"] = v.preview
        d["featured"] = v.work.featured
        d["downloads"] = Audit.objects.filter(version__work=v.work, action="download").count()
        d["stars"] = v.work.favorite_set.count()
    if v.state != "published":
        d["reason"] = v.reason
    return d


def allowed(request, v):
    if v.state != "published" and request.user.id != v.work.owner_id and not request.user.is_staff:
        raise PermissionDenied()


@api_view(["GET", "POST"])
def me(request):
    if request.method == "POST":
        if request.auth:
            request.auth.delete()
        logout(request)
        return Response({})
    user = request.user
    if not user.is_authenticated:
        return Response({})
    return Response(
        dict(
            id=user.pk,
            name=user.profile.display,
            staff=user.is_staff,
            favorites=list(user.favorite_set.values_list("work_id", flat=True)),
        )
    )


@api_view(["GET", "POST"])
def works(request):
    if request.method == "POST":
        d = request.data
        if not isinstance(d, dict) or not isinstance(d.get("id"), str):
            raise ValidationError("Invalid manifest")
        key = d.get("id", "")
        if not re.fullmatch(r"[a-z][a-z0-9-]{0,30}([.][a-z][a-z0-9-]{0,30}){1,3}", key) or d.get(
            "type"
        ) not in ("cursor", "motion", "bundle"):
            raise ValidationError("Invalid identity")
        work, _ = Work.objects.get_or_create(
            id=key,
            defaults=dict(owner=request.user, category=d["type"], name=str(d.get("name", key))[:128]),
        )
        if work.owner != request.user or work.category != d["type"]:
            raise PermissionDenied()
        return Response({"id": work.id}, 201)
    p = request.query_params
    rows = Work.objects.filter(versions__state="published").distinct()
    if p.get("category"):
        rows = rows.filter(category=p["category"])
    if p.get("author"):
        if not re.fullmatch("[0-9]{1,18}", p["author"]):
            raise ValidationError("Invalid author")
        rows = rows.filter(owner_id=p["author"])
    if p.get("q"):
        rows = rows.filter(
            Q(name__icontains=p["q"]) | Q(tags__icontains=p["q"]) | Q(id__icontains=p["q"])
        )
    if p.get("favorites"):
        if not request.user.is_authenticated:
            raise PermissionDenied()
        rows = rows.filter(favorite__user_id=request.user.id)
    if p.get("featured"):
        rows = rows.filter(featured=True)
    order = {"popular": "-downloads", "favorites": "-stars"}.get(p.get("sort"), "-updated")
    rows = rows.annotate(
        downloads=Count("versions__audit", filter=Q(versions__audit__action="download"), distinct=True),
        stars=Count("favorite", distinct=True),
    ).order_by(order, "id")
    if not re.fullmatch("[0-9]{1,6}", p.get("offset", "0")):
        raise ValidationError("Invalid offset")
    start = min(100000, int(p.get("offset", 0)))
    saved = (
        set(request.user.favorite_set.values_list("work_id", flat=True))
        if request.user.is_authenticated
        else set()
    )
    out = []
    for w in rows[start : start + 48]:
        v = latest(w)
        out.append(
            dict(
                info(v),
                downloads=w.downloads,
                stars=w.stars,
                featured=w.featured,
                thumbnail=v.preview.get("cover", ""),
                # Keep textures and full sampled timelines off catalog pages.
                accent=v.preview.get("motion", {}).get("color", "#ff679c"),
                effects=[fx["type"] for fx in v.preview.get("motion", {}).get("effects", [])],
                saved=request.user.is_authenticated and w.pk in saved,
            )
        )
    return Response(out)


def latest(work):
    return max(
        work.versions.filter(state="published"), key=lambda v: tuple(map(int, v.number.split(".")))
    )


@api_view(["GET"])
def detail(request, key):
    work = get_object_or_404(Work.objects.filter(versions__state="published").distinct(), pk=key)
    return Response(info(latest(work), True))


@api_view(["GET", "POST"])
def versions(request, key):
    work = get_object_or_404(Work, pk=key)
    if request.method == "GET":
        return Response([info(v) for v in work.versions.filter(state="published").order_by("-created")])
    if work.owner != request.user:
        raise PermissionDenied()
    file = request.FILES.get("file")
    number = request.data.get("version", "")
    if (
        not file
        or file.size > 50 * 1024**2
        or not re.fullmatch(r"(0|[1-9][0-9]{0,4})([.](0|[1-9][0-9]{0,4})){2}", number)
    ):
        raise ValidationError("Invalid upload")
    if request.data.get("permission") != "yes":
        raise ValidationError("Distribution consent required")
    h = hashlib.sha256()
    for chunk in file.chunks():
        h.update(chunk)
    file.seek(0)
    try:
        with transaction.atomic():
            v = Version.objects.create(
                work=work,
                number=number,
                asset=uuid.uuid4().hex,
                sha256=h.hexdigest(),
                notes=request.data.get("notes", "")[:4000],
            )
            tasks.save(v.asset, file)
            Audit.objects.create(actor=request.user, version=v, action="consent")
            transaction.on_commit(lambda: tasks.check.delay(v.pk))
    except IntegrityError:
        raise ValidationError("Use a new version number")
    return Response(info(v), 201)


@api_view(["GET"])
def version(request, pk):
    v = get_object_or_404(Version, pk=pk)
    allowed(request, v)
    return Response(info(v, True))


@api_view(["GET"])
def download(request, pk):
    v = get_object_or_404(Version, pk=pk, state="published")
    Audit.objects.create(
        actor=request.user if request.user.is_authenticated else None, version=v, action="download"
    )
    body = tasks.stream(v.asset)
    response = FileResponse(
        body,
        as_attachment=True,
        filename=f"{v.work_id}-{v.number}.mochira",
        content_type="application/zip",
    )
    response["X-Checksum-SHA256"] = v.sha256
    return response


@api_view(["PUT", "DELETE"])
def favorite(request, key):
    work = get_object_or_404(Work.objects.filter(versions__state="published").distinct(), pk=key)
    if request.method == "PUT":
        Favorite.objects.get_or_create(user=request.user, work=work)
    else:
        Favorite.objects.filter(user=request.user, work=work).delete()
    return Response({})


@api_view(["GET"])
@permission_classes([IsAuthenticated])
def dashboard(request):
    if request.query_params.get("queue"):
        if not request.user.is_staff:
            raise PermissionDenied()
        rows = Version.objects.filter(Q(state="pending") | Q(audit__action="report")).distinct()
    else:
        rows = Version.objects.filter(work__owner=request.user)
    if request.query_params.get("filter") == "reports":
        rows = rows.filter(audit__action="report").distinct()
    elif request.query_params.get("filter"):
        rows = rows.filter(state=request.query_params["filter"])
    offset = request.query_params.get("offset", "0")
    if not re.fullmatch(r"[0-9]{1,6}", offset):
        raise ValidationError("Invalid offset")
    start = int(offset)
    return Response(
        [
            dict(
                info(v),
                thumbnail=v.preview.get("cover", ""),
                reports=(
                    list(v.audit_set.filter(action="report").values_list("message", flat=True))
                    if request.user.is_staff
                    else []
                ),
            )
            for v in rows.select_related("work__owner__profile").order_by("-created")[
                start : start + 100
            ]
        ]
    )


@api_view(["POST"])
@transaction.atomic
def decision(request, pk=None):
    v = get_object_or_404(Version.objects.select_for_update(), pk=pk or request.data.get("version"))
    work = Work.objects.select_for_update().get(pk=v.work_id)
    action = (
        "report"
        if not pk
        else ("submit" if request.path.endswith("/submit") else request.data.get("decision"))
    )
    if request.path.endswith("/decision") and action not in ("approve", "reject", "remove", "feature"):
        raise ValidationError("Unknown review decision")
    reason = str(request.data.get("reason", "")).strip()[:2000]
    if action == "report":
        if v.state != "published" or not reason:
            raise ValidationError("Report needs a published version and a reason")
    elif action == "submit":
        if work.owner != request.user or v.state not in ("draft", "rejected"):
            raise PermissionDenied()
        v.state = "pending"
        v.reason = ""
    else:
        if not request.user.is_staff or request.user == work.owner:
            raise PermissionDenied()
        if action == "feature" and v.state == "published":
            work.featured = not work.featured
        elif action in ("approve", "reject") and v.state == "pending":
            v.state = "published" if action == "approve" else "rejected"
        elif action == "remove" and v.state == "published":
            v.state = "removed"
        else:
            raise ValidationError("Invalid transition")
        if action in ("reject", "remove") and not reason:
            raise ValidationError("Reason required")
        v.reason = reason
    v.save()
    Audit.objects.create(actor=request.user, version=v, action=action, message=reason)
    if action in ("approve", "remove", "feature"):
        if work.versions.filter(state="published").exists():
            m = latest(work).manifest
            work.name = m["name"]
            work.tags = m.get("tags", [])
        work.save()
    return Response(info(v))


@api_view(["GET"])
@permission_classes([IsAuthenticated])
def stats(request):
    works = Work.objects.filter(owner=request.user)
    return Response(
        dict(
            works=works.filter(versions__isnull=False).distinct().count(),
            pending=Version.objects.filter(work__in=works, state="pending").count(),
            downloads=Audit.objects.filter(version__work__in=works, action="download").count(),
            stars=Favorite.objects.filter(work__in=works).count(),
        )
    )


urlpatterns = [
    path("auth/start", auth.begin),
    path("auth/callback", auth.callback),
    path("auth/config", auth.config),
    path("auth/exchange", csrf_exempt(auth.exchange)),
]
for route, view in [
    ("me", me),
    ("client/releases", client_releases),
    ("works", works),
    ("works/<str:key>", detail),
    ("works/<str:key>/versions", versions),
    ("versions/<int:pk>", version),
    ("versions/<int:pk>/download", download),
    ("versions/<int:pk>/submit", decision),
    ("favorites/<str:key>", favorite),
    ("reviews/<int:pk>/decision", decision),
    ("reports", decision),
    ("dashboard", dashboard),
    ("dashboard/stats", stats),
]:
    urlpatterns.append(path("api/v1/" + route, view))
