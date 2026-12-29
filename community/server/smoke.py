"""Opt-in integration test for a local demo stack. Creates a reviewed test release."""

import base64
import hashlib
import json
from pathlib import Path
import secrets
import tempfile
import time
from urllib.parse import urlsplit, parse_qs

import requests
import settings
import pack

if not settings.MOCK or settings.ORIGIN != "http://localhost:8080":
    raise SystemExit("Run inside a localhost development stack with MOCK_LOGIN=1")


def session():
    client = requests.Session()
    client.trust_env = False
    # Reach the Compose proxy internally while preserving the public origin.
    client.headers["Host"] = "localhost:8080"
    return client


def check(response, expected=200):
    if response.status_code != expected:
        raise RuntimeError(response.status_code, response.text[:150])
    return response


def main():
    site = "http://proxy"
    api = site + "/api/v1"
    author, reviewer, guest = session(), session(), session()
    assert check(guest.get(site + "/auth/config")).json()["demo"]
    verifier = secrets.token_urlsafe(36)
    challenge = (
        base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("=")
    )
    start = check(
        author.get(
            site + "/auth/start", params={"port": 41235, "challenge": challenge}, allow_redirects=False
        ),
        302,
    )
    callback = check(author.get(site + start.headers["Location"], allow_redirects=False), 302)
    location = urlsplit(callback.headers["Location"])
    assert location.netloc == "127.0.0.1:41235"
    code = parse_qs(location.query)["code"][0]
    desktop = session()
    token = check(
        desktop.post(site + "/auth/exchange", data={"code": code, "verifier": verifier})
    ).json()["token"]
    desktop.headers["Authorization"] = "Bearer " + token
    check(reviewer.get(site + "/auth/start?demo=reviewer"))
    check(reviewer.get(site + "/auth/config"))
    reviewer.headers["X-CSRFToken"] = reviewer.cookies["csrftoken"]
    with tempfile.TemporaryDirectory() as td:
        project = Path(td) / "sample"
        pack.init(project, "sparkle")
        manifest = project / "manifest.json"
        data = json.loads(manifest.read_bytes())
        data["id"] = "demo.test-" + secrets.token_hex(5)
        manifest.write_text(json.dumps(data))
        archive = Path(td) / "sample.mochira"
        pack.build(project, archive)
        check(desktop.post(api + "/works", json=data), 201)
        with archive.open("rb") as stream:
            upload = check(
                desktop.post(
                    api + "/works/" + data["id"] + "/versions",
                    files={"file": stream},
                    data={"permission": "yes", "version": data["version"]},
                ),
                201,
            ).json()
        version = api + "/versions/" + str(upload["id"])
        for _ in range(45):
            detail = check(desktop.get(version)).json()
            if detail["state"] != "checking":
                break
            time.sleep(1)
        assert detail["state"] == "draft", detail.get("reason")
        check(desktop.post(version + "/submit"))
        review = api + "/reviews/" + str(upload["id"]) + "/decision"
        check(guest.get(version + "/download"), 404)
        check(desktop.post(review, json={"decision": "approve"}), 403)
        check(reviewer.post(review, json={"decision": "approve"}))
        public = check(guest.get(api + "/works/" + data["id"])).json()
        binary = check(guest.get(version + "/download")).content
        assert public["sha256"] == hashlib.sha256(binary).hexdigest() == pack.digest(archive)
        check(desktop.put(api + "/favorites/" + data["id"]))
        check(desktop.post(api + "/reports", json={"version": upload["id"], "reason": "smoke test"}))
        check(reviewer.post(review, json={"decision": "remove", "reason": "end of smoke test"}))
        check(guest.get(version + "/download"), 404)
        check(desktop.post(api + "/me"))
        print(
            "PASS desktop authorization, upload, review, anonymous download, favorite, report and removal"
        )


if __name__ == "__main__":
    main()
