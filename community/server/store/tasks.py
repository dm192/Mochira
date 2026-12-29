import subprocess, sys, tempfile, json, hashlib
from pathlib import Path
import boto3
from django.conf import settings
from django.core.files.storage import default_storage
from app import worker
from .models import Version


def bucket():
    return boto3.client("s3", endpoint_url=settings.S3)


def save(key, file):
    if settings.S3:
        bucket().upload_fileobj(file, "mochira", key)
    else:
        default_storage.save(key, file)


def stream(key):
    if settings.S3:
        return bucket().get_object(Bucket="mochira", Key=key)["Body"]
    return default_storage.open(key, "rb")


@worker.task
def check(pk):
    v = Version.objects.get(pk=pk)
    if v.state != "checking":
        return
    try:
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / "review.mochira"
            with stream(v.asset) as src, path.open("wb") as out:
                while data := src.read(1024 * 1024):
                    out.write(data)
            if hashlib.sha256(path.read_bytes()).hexdigest() != v.sha256:
                raise ValueError("Stored object mismatch")
            # Parse outside the credentials-bearing process. Linux seccomp blocks
            # socket creation in the validation subprocess.
            proc = subprocess.run(
                [sys.executable, settings.ROOT / "validate.py", path],
                capture_output=True,
                timeout=40,
                env={"PATH": "/usr/bin:/bin"},
            )
            if proc.returncode:
                raise ValueError(proc.stderr.decode(errors="replace")[:500])
            preview = json.loads(proc.stdout)
            m = preview["manifest"]
            if (m["id"], m["version"], m["type"]) != (v.work_id, v.number, v.work.category):
                raise ValueError("Manifest mismatch")
            v.manifest = m
            v.preview = preview
            v.state = "draft"
    except Exception as exc:
        v.state = "invalid"
        v.reason = str(exc)[:500] if isinstance(exc, ValueError) else "Validation unavailable"
    v.save()
