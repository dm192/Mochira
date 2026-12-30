import base64, hashlib, tempfile
from pathlib import Path
from urllib.parse import urlparse, parse_qs
from django.test import TransactionTestCase, Client, override_settings
from django.core.files.uploadedfile import SimpleUploadedFile
import pack
import json
from .models import User


@override_settings(MOCK=True)
class Publication(TransactionTestCase):
    def login_as(self, role):
        client = Client()
        start = client.get("/auth/start", {"demo": role})
        self.assertEqual(client.get(start.url).url, "/")
        return client

    def test_code(self):
        proof = base64.urlsafe_b64encode(hashlib.sha256(b"xyz").digest()).decode().rstrip("=")
        start = self.client.get("/auth/start", {"port": 4321, "challenge": proof})
        code = parse_qs(urlparse(self.client.get(start.url).url).query)["code"][0]
        data = {"code": code, "verifier": "xyz"}
        self.assertEqual(self.client.post("/auth/exchange", data).status_code, 200)
        self.assertEqual(self.client.post("/auth/exchange", data).status_code, 400)

    def test_review(self):
        with tempfile.TemporaryDirectory() as td, self.settings(MEDIA_ROOT=td):
            project = Path(td) / "demo"
            pack.init(project, "ripple")
            file = Path(td) / "demo.mochira"
            manifest = pack.build(project, file)
            creator = self.login_as("creator")
            staff = self.login_as("reviewer")
            works = "/api/v1/works"
            self.assertEqual(
                creator.post(works, manifest, content_type="application/json").status_code, 201
            )
            v = creator.post(
                works + "/local.ripple/versions",
                dict(
                    file=SimpleUploadedFile(file.name, file.read_bytes()),
                    version="1.0.0",
                    permission="yes",
                ),
            ).json()
            url = "/api/v1/versions/" + str(v["id"])
            review = "/api/v1/reviews/" + str(v["id"]) + "/decision"
            self.assertEqual(self.client.get(url + "/download").status_code, 404)
            detail = creator.get(url).json()
            self.assertEqual(detail["state"], "draft", detail.get("reason"))
            self.assertEqual(creator.post(url + "/submit").json()["state"], "pending")
            self.assertEqual(creator.get("/api/v1/dashboard?queue=1").status_code, 403)
            User.objects.filter(username="github--1").update(is_staff=True)
            self.assertEqual(creator.post(review, dict(decision="approve")).status_code, 403)
            self.assertEqual(staff.post(review, dict(decision="approve")).json()["state"], "published")
            self.assertEqual(self.client.get(works).json()[0]["work"], manifest["id"])
            self.assertEqual(
                b"".join(self.client.get(url + "/download").streaming_content), file.read_bytes()
            )
            # A higher number only replaces a public listing after its own
            # approval. Removing it must expose the prior approved revision.
            manifest["version"] = "1.1.0"
            (project / "manifest.json").write_text(json.dumps(manifest))
            pack.build(project, file)
            second = creator.post(
                works + "/local.ripple/versions",
                dict(
                    file=SimpleUploadedFile(file.name, file.read_bytes()),
                    version="1.1.0",
                    permission="yes",
                ),
            ).json()
            latest = works + "/local.ripple"
            next_url = "/api/v1/versions/" + str(second["id"])
            next_review = "/api/v1/reviews/" + str(second["id"]) + "/decision"
            self.assertEqual(creator.post(next_url + "/submit").status_code, 200)
            self.assertEqual(self.client.get(latest).json()["version"], "1.0.0")
            self.assertEqual(self.client.get(next_url + "/download").status_code, 404)
            self.assertEqual(staff.post(next_review, dict(decision="approve")).status_code, 200)
            self.assertEqual(self.client.get(latest).json()["version"], "1.1.0")
            self.assertEqual(
                staff.post(next_review, dict(decision="remove", reason="test")).status_code, 200
            )
            self.assertEqual(self.client.get(latest).json()["version"], "1.0.0")
            self.assertEqual(creator.put("/api/v1/favorites/local.ripple").status_code, 200)
            self.assertTrue(creator.get(works).json()[0]["saved"])
            self.assertFalse(self.client.get(works).json()[0]["saved"])
            self.assertIn("ripple", self.client.get(works).json()[0]["effects"])
            self.assertEqual(creator.get("/api/v1/dashboard/stats").json()["stars"], 1)
            self.assertEqual(staff.get("/api/v1/dashboard?queue=1&filter=pending").json(), [])
            self.assertEqual(
                creator.post("/api/v1/reports", dict(version=v["id"], reason="test")).status_code, 200
            )
            self.assertEqual(staff.post(review, dict(decision="remove", reason="test")).status_code, 200)
            self.assertEqual(self.client.get(url + "/download").status_code, 404)
