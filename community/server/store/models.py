from django.contrib.auth.models import User
from django.db import models as m


class Profile(m.Model):
    user = m.OneToOneField(User, on_delete=m.CASCADE)
    github = m.BigIntegerField(null=True, unique=True)
    display = m.CharField(max_length=100)


class Work(m.Model):
    id = m.CharField(max_length=128, primary_key=True)
    owner = m.ForeignKey(User, on_delete=m.PROTECT)
    name = m.CharField(max_length=128)
    category = m.CharField(max_length=12)
    featured = m.BooleanField(default=False)
    tags = m.JSONField(default=list)
    updated = m.DateTimeField(auto_now=True)


class Version(m.Model):
    work = m.ForeignKey(Work, on_delete=m.PROTECT, related_name="versions")
    number = m.CharField(max_length=20)
    sha256 = m.CharField(max_length=64)
    asset = m.CharField(max_length=150, unique=True)
    manifest = m.JSONField(default=dict)
    preview = m.JSONField(default=dict)
    notes = m.TextField(blank=True)
    state = m.CharField(max_length=20, default="checking")
    reason = m.TextField(blank=True)
    created = m.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = [("work", "number")]


class Favorite(m.Model):
    work = m.ForeignKey(Work, on_delete=m.CASCADE)
    user = m.ForeignKey(User, on_delete=m.CASCADE)

    class Meta:
        unique_together = [("user", "work")]


class Audit(m.Model):
    actor = m.ForeignKey(User, on_delete=m.PROTECT, null=True)
    version = m.ForeignKey(Version, on_delete=m.PROTECT)
    action = m.CharField(max_length=32)
    message = m.TextField(blank=True)
    created = m.DateTimeField(auto_now_add=True)


class Grant(m.Model):
    user = m.ForeignKey(User, on_delete=m.CASCADE)
    digest = m.CharField(max_length=64, unique=True)
    challenge = m.CharField(max_length=64, blank=True)
    expires = m.DateTimeField()
