"""Only desktop clients have a protocol handler. Legacy release assets are unrelated."""

import re

import requests
from django.core.cache import cache
from rest_framework.decorators import api_view
from rest_framework.response import Response

REPO = "dm192/Mochira"
KEY = "desktop-releases-v1"
FORMATS = {
    "windows-x64-Setup.exe": "exe",
    "windows-x64.zip": "zip",
    "macos-universal.dmg": "dmg",
    "macos-arm64.dmg": "dmg",
    "macos-x64.dmg": "dmg",
    "linux-amd64.deb": "deb",
    "linux-amd64.tar.gz": "tar.gz",
}


def catalog(releases):
    if not isinstance(releases, list):
        raise ValueError("Invalid release index")
    latest = {}
    for release in releases:
        tag = release["tag_name"]
        if release["draft"] or release["prerelease"] or not re.fullmatch(r"v?\d+\.\d+\.\d+", tag):
            continue
        version = tag.removeprefix("v")
        prefix = f"Mochira-Client-{version}-"
        for asset in release["assets"]:
            name = asset["name"]
            suffix = name.removeprefix(prefix)
            digest = asset.get("digest") or ""
            if (
                not name.startswith(prefix)
                or suffix not in FORMATS
                or asset["state"] != "uploaded"
                or not re.fullmatch("sha256:[0-9a-f]{64}", digest)
            ):
                continue
            platform, arch = suffix.split(".")[0].split("-")[:2]
            rank = tuple(map(int, version.split(".")))
            if suffix not in latest or rank > latest[suffix][0]:
                latest[suffix] = (
                    rank,
                    dict(
                        platform=platform,
                        arch=arch,
                        format=FORMATS[suffix],
                        version=version,
                        size=asset["size"],
                        published=release["published_at"],
                        sha256=digest[7:],
                        url=f"https://github.com/{REPO}/releases/download/{tag}/{name}",
                    ),
                )
    return [item for _, item in latest.values()]


@api_view(["GET"])
def client_releases(request):
    cached = cache.get(KEY)
    if cached is not None:
        return Response(cached)
    try:
        response = requests.get(
            f"https://api.github.com/repos/{REPO}/releases", params={"per_page": 100}, timeout=(3, 6)
        )
        response.raise_for_status()
        items = catalog(response.json())
    except (requests.RequestException, ValueError, KeyError, TypeError, AttributeError):
        result = dict(items=cache.get(KEY + "-last", []), stale=True)
        cache.set(KEY, result, 60)
    else:
        result = dict(items=items, stale=False)
        cache.set(KEY + "-last", items, None)
        cache.set(KEY, result, 900)
    return Response(result)
