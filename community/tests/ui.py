"""Browser publication smoke test. Run only against the local mock-login stack."""

import json
from pathlib import Path
import secrets
import shutil
import sys
import tempfile
from urllib.request import urlopen
from urllib.parse import urlparse, parse_qs

from playwright.sync_api import expect, sync_playwright

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "motion"))
import pack

SITE = "http://localhost:8080"


def decision(page, action, reason=None):
    page.get_by_role("button", name=action, exact=True).click()
    dialog = page.get_by_role("dialog")
    if reason:
        dialog.locator("textarea").fill(reason)
    dialog.get_by_role("button", name="Confirm").click()
    expect(dialog).not_to_be_visible()
    expect(page.get_by_role("status")).to_have_text("Done")


def publish(browser, folder):
    errors = []

    def visit(role=None):
        page = browser.new_page(locale="en-US")
        page.on("pageerror", lambda error: errors.append(str(error)))
        if role:
            page.goto(SITE + "/auth/start?demo=" + role)
        return page

    project = folder / "source"
    pack.init(project, "bloom")
    manifest = project / "manifest.json"
    key = "demo.ui-" + secrets.token_hex(5)
    manifest.write_text(json.dumps(dict(json.loads(manifest.read_bytes()), id=key, name=key)))
    archive = folder / "sample.mochira"
    pack.build(project, archive)

    author = visit("creator")
    author.goto(SITE + "/studio")
    author.locator("main button.primary").first.click()
    author.locator("dialog input[type=file]").set_input_files(archive)
    author.locator("dialog input[type=checkbox]").check()
    author.locator("dialog button.primary").click()
    author.locator(".entry", has_text=key).click()
    decision(author, "Submit for review")
    expect(author.locator(".compact .state")).to_have_text("Pending review")

    staff = visit("reviewer")
    staff.goto(SITE + "/review")
    staff.locator(".entry", has_text=key).click()
    expect(staff.locator(".compact h1")).to_have_text(key)
    decision(staff, "Approve")
    url = SITE + "/works/" + key
    guest = visit()
    guest.goto(url)
    expect(guest.get_by_text("Motion v2", exact=True)).to_be_visible()
    canvas = guest.locator(".detail canvas")
    canvas.focus()
    initial = canvas.evaluate("c=>c.toDataURL()")
    guest.keyboard.down("Space")
    guest.wait_for_timeout(150)
    assert initial != canvas.evaluate("c=>c.toDataURL()")
    guest.keyboard.up("Space")
    binary = guest.locator(".info a[href$=download]")
    revision = binary.get_attribute("href").split("/")[-2]
    guest.goto(url + "?version=" + revision)
    guest.get_by_role("button", name="Install in Mochira").click()
    dialog = guest.get_by_role("dialog")
    link = dialog.locator("input").input_value()
    assert guest.url == url + "?version=" + revision
    assert link.startswith("mochira://install?")
    assert parse_qs(urlparse(link).query) == dict(store=[SITE], work=[key], version=[revision])
    expect(guest.locator("iframe[title=Mochira]")).to_have_attribute("src", link)
    expect(dialog.locator('a[href="/download"]')).to_be_visible()
    guest.keyboard.press("Escape")
    with guest.expect_download() as download:
        binary.click()
    assert download.value.path().read_bytes() == archive.read_bytes()

    author.goto(url)
    author.locator(".info button.soft").click()
    author.get_by_role("button", name="Unsave").click()
    expect(author.get_by_role("button", name="Unsave")).to_have_count(0)
    author.goto(url)
    decision(author, "Report", "Browser smoke test")
    staff.goto(url)
    decision(staff, "Remove", "End browser smoke test")
    assert guest.request.get(SITE + binary.get_attribute("href")).status == 404
    # Exercise an available client without publishing or downloading a real installer.
    asset = dict(
        platform="linux",
        arch="amd64",
        format="deb",
        version="1.2.3",
        size=1048576,
        published="2026-01-01",
        sha256="a" * 64,
        url="https://github.com/dm192/Mochira/releases/download/v1.2.3/Mochira-Client-1.2.3-linux-amd64.deb",
    )
    guest.route("**/api/v1/client/releases", lambda r: r.fulfill(json=dict(items=[asset], stale=False)))
    guest.goto(SITE + "/download")
    guest.get_by_role("button", name="Linux", exact=True).click()
    expect(guest.locator(".downloadHero a")).to_have_attribute("href", asset["url"])
    expect(guest.locator(".package code")).to_have_text(asset["sha256"])
    assert not errors, errors


if __name__ == "__main__":
    with urlopen(SITE + "/auth/config", timeout=5) as response:
        if not json.load(response).get("demo"):
            raise SystemExit("Requires MOCK_LOGIN=1")
    with tempfile.TemporaryDirectory() as td, sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=shutil.which("chromium"))
        publish(browser, Path(td))
        browser.close()
    print("PASS browser publication, download, favorites, report and removal")
