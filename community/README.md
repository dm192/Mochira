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

Use http://localhost:8080 with separate browser profiles for Demo creator and Demo reviewer. Demo roles are available to everyone in development when MOCK_LOGIN is enabled. Keep this instance private. Build a [sample](../motion/README.md), upload it and confirm distribution rights. Refresh My releases after validation. Submit the draft. Review the animation, credits, terms and version in the review queue, then approve or reject. The creator cannot approve their own versions. Visit Explore signed out to verify download availability. Studio can submit directly and uses the browser for login. In demo mode desktop login uses the creator account.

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
