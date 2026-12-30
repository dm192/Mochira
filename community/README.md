# Mochira Community

A self-hosted free catalog. The website and Flutter use the same HTTP API. The default Compose stack binds only to localhost. Caddy routes the Next.js site and Django REST API under the same origin. PostgreSQL stores revisions and decisions. Redis dispatches validation to Celery. Private assets are streamed through the API after approval.

## Local demo

From this directory, create a private .env once. Keep the generated values across restarts.

```sh
umask 077
test -e .env || (printf 'SECRET_KEY=%s\nDB_PASSWORD=%s\nMOCK_LOGIN=1\n' "$(openssl rand -hex 48)" "$(openssl rand -hex 24)" > .env)
docker compose up --build -d
docker compose logs init worker
```

Use http://localhost:8080 with separate browser profiles and choose Demo creator and Demo reviewer in the login dialog. Demo roles are available to everyone in development when MOCK_LOGIN is enabled. Keep this instance private. Build a [sample](../motion/README.md), upload it and confirm distribution rights. The creator dashboard refreshes while packages are being checked. Submit the draft. Review the animation, credits, terms and version in the review queue, then approve or reject. The creator cannot approve their own versions. Visit Explore signed out to verify download availability. Studio can submit directly and uses the browser for login. In demo mode desktop login uses the creator account.

### Using the site

Explore supports search, sorting and category filters. Share a listing via `/works/<work-id>` or open its author via `/authors/<user-id>`. Click a version in the history to share that revision. Favorites live at `/favorites`. Language and light, dark or system appearance preferences stay in the browser.

On a motion preview, press, hold, drag and release inside the canvas. With keyboard focus use Space. The browser plays the validated timeline, including decorative effects. Native services may display fewer effects. Older packages can lack individual cursor thumbnails until a new version is validated.

Drag a .mochira file into the upload dialog at `/studio`, check its metadata and add release notes. The browser reads the manifest for convenience. The server validates the package before submission. Staff can filter pending or reported releases at `/review` and inspect the package alongside the queue.

A publication can be featured or removed. Reports require a reason. Each accepted version is separately downloadable. The latest public version is selected by numeric version, so removing the newest version restores the previous listing. A rejected revision can be resubmitted unchanged. For changed files use a new version number. Shut down with `docker compose down`. Retain the volumes for the next run.

## GitHub OAuth

Use a separate deployment and fresh volumes for real accounts. Configure a GitHub OAuth App with the callback `https://YOUR-HOST/auth/callback`. Set MOCHIRA_ENV=production, MOCK_LOGIN=0, HOSTS to the host name, ORIGIN to its full HTTPS origin, GITHUB_ID and GITHUB_SECRET to the credentials and strong unique SECRET_KEY and DB_PASSWORD values. Provide TLS in front of the loopback port. Keep API, worker, storage and database ports private. After a reviewer signs in, verify the numeric GitHub ID and grant staff access using the Django shell.

```sh
docker compose exec api python manage.py shell
```

```python
from store.models import Profile
reviewer = Profile.objects.get(github=int(input("Verified GitHub user ID "))).user
reviewer.is_staff = True
reviewer.save(update_fields=["is_staff"])
```

The app uses a loopback HTTP listener, one-time two-minute authorization code and SHA-256 verifier. The 30-day bearer token is stored in the platform keyring when available. Logout revokes the token. No GitHub client secret goes in Flutter. Set MOCHIRA_STORE to the HTTPS origin when running the desktop build. Plain HTTP is accepted only on localhost and 127.0.0.1.

## Storage and operations

Default local storage uses a shared private volume. To try MinIO set OBJECT_PASSWORD, S3_ENDPOINT=http://objects:9000 and run `docker compose --profile minio up --build -d`. For external S3-compatible storage set S3_ENDPOINT, OBJECT_USER and OBJECT_PASSWORD. The init job checks for a private bucket called mochira and creates it when absent. Do not change storage modes without migrating the objects. Back up database and assets together.

This is an experimental service. The Linux validator limits CPU, address space and network-related syscalls. It shares the worker container. Before accepting untrusted public traffic, isolate workers, review dependency versions, set ingress quotas and shared rate limits, establish moderation policies and test restore procedures. Do not expose mock login. Web upload and desktop submission both require explicit consent.

## Verification

Run the API suite on Linux with libseccomp2, a Python virtual environment and `pip install -r server/requirements.txt`. It uses SQLite, temporary asset storage and synchronous jobs when REDIS_URL and POSTGRES_HOST are unset.

```sh
(cd server && SECRET_KEY=local-test MOCHIRA_ENV=development python manage.py test)
(cd web && npm ci && npm run build)
```

[OpenAPI](openapi.json) lists endpoints. GET /auth/config sets the CSRF cookie for browser sessions. Supply X-CSRFToken on mutations. Desktop clients send an Authorization bearer header. POST works accepts a manifest, then POST works/{key}/versions accepts multipart fields file, permission=yes, version and optional notes. Poll versions/{pk} for draft status before submission. GET works accepts q, author, category, favorites, featured, sort and an offset in pages of 48 records. All writes require authentication.

For a live integration check in a private demo stack, run `docker compose exec api python smoke.py`. This creates a uniquely named demo revision, exercises the desktop code exchange, submits and reviews the revision, verifies the anonymous download and removes the listing. The moderation audit remains in the test database.


For the browser test, install Python Playwright alongside the [motion tooling](../motion/README.md) dependencies. Use system Chromium or run `python -m playwright install chromium`. With the local demo running, execute `python tests/ui.py` from this directory. The test uses isolated creator, reviewer and guest sessions to upload, publish, download, favorite, report and remove a unique work. It leaves the removed revision and audit entries in the demo database.

## Desktop downloads and web installation

The public `/download` page uses `GET /api/v1/client/releases`. The API reads the latest 100 GitHub releases from dm192/Mochira, selecting the newest stable desktop client per platform, architecture and package format with a GitHub SHA-256 digest. Allow outbound HTTPS to api.github.com. Successful results are cached for 15 minutes. If the index fails, the API returns the last cached result with `stale: true` and retries after one minute. The default Django cache is per process. Downloads go directly to GitHub.

The desktop workflow runs on stable release publication or manual dispatch against a published tag. Manual builds default to artifacts only. Enable upload to attach the inspected packages and CLIENT-SHA256SUMS to the matching release. Set the GitHub repository variable MOCHIRA_STORE to the HTTPS origin for the built-in store. Without it the development store defaults to localhost. Web installation works independently using the [desktop link protocol](../apps/mochira/README.md#web-installation). Older release assets cannot handle install links.

For a local smoke test, select a published version in a desktop browser and choose Install in Mochira. Check the trust prompt, cancel the preview, reopen the same link with the app running and confirm import. Check that the library contains the selected version and the active settings have not changed. Revoke trust and verify the next launch asks again.

### Motion v2 (experimental)

The validator and website consume the same compiled layer samples as Studio. Deploy the API, worker and website together. Upload the source .mochira archive, including sprite images. The detail page identifies Motion v2 and previews its layers. Windows requires the 0.3.0 desktop service for these overlays. Linux applies the compatible cursor scale and tint track. See the [creator guide](../motion/README.md) for limits and example packages.
