"""Community .sbtheme Object Storage adapter (Supabase Storage or local directory)."""

from __future__ import annotations

import hashlib
import os
import re
from pathlib import Path

import httpx

_SAFE_ID_RE = re.compile(r"^[a-zA-Z0-9_\-]{6,64}$")
MAX_SBTHEME_BYTES = 65536


class WorkshopObjectStorage:
    """Stores validated .sbtheme JSON payloads in Supabase Storage over HTTPS
    when configured, or in an isolated local storage directory otherwise.
    """

    def __init__(self) -> None:
        self.supabase_url = os.environ.get("SUPABASE_URL", "").strip().rstrip("/")
        self.supabase_key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "").strip()
        self.bucket = os.environ.get("SUPABASE_STORAGE_BUCKET", "soundbloom-themes").strip()
        self.local_dir = Path(
            os.environ.get("SOUNDBLOOM_THEME_STORAGE_DIR", "workshop_objects")
        )

    @property
    def uses_supabase(self) -> bool:
        return bool(self.supabase_url and self.supabase_key and self.bucket)

    def _ensure_cloud_storage_in_serverless(self) -> None:
        is_serverless = os.environ.get("VERCEL", "").strip() == "1" or (
            os.environ.get("SOUNDBLOOM_STRICT_CLOUD", "").strip() == "1"
        )
        is_prod = os.environ.get("SOUNDBLOOM_ENV", "").strip().lower() == "production"
        if is_serverless and is_prod and not self.uses_supabase:
            raise RuntimeError(
                "Vercel/cloud production requires SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, and SUPABASE_STORAGE_BUCKET."
            )

    def put_theme(self, theme_id: str, theme_json: str, expected_sha256: str) -> str:
        if not _SAFE_ID_RE.match(theme_id):
            raise ValueError("Invalid theme_id for object storage key.")
        payload = theme_json.encode("utf-8")
        if len(payload) > MAX_SBTHEME_BYTES:
            raise ValueError("Theme payload exceeds 64 KB storage limit.")
        actual = hashlib.sha256(payload).hexdigest().lower()
        if actual != expected_sha256.lower():
            raise ValueError("Theme payload SHA-256 mismatch.")

        object_key = f"themes/{theme_id}.sbtheme"
        self._ensure_cloud_storage_in_serverless()
        if self.uses_supabase:
            if not self.supabase_url.startswith("https://"):
                raise RuntimeError("SUPABASE_URL must use https://")
            url = f"{self.supabase_url}/storage/v1/object/{self.bucket}/{object_key}"
            headers = {
                "Authorization": f"Bearer {self.supabase_key}",
                "apikey": self.supabase_key,
                "Content-Type": "application/json",
                "x-upsert": "true",
            }
            resp = httpx.post(url, content=payload, headers=headers, timeout=10.0)
            resp.raise_for_status()
            return object_key

        self.local_dir.mkdir(parents=True, exist_ok=True)
        target = (self.local_dir / f"{theme_id}.sbtheme").resolve()
        if target.parent != self.local_dir.resolve():
            raise ValueError("Path traversal blocked in theme object storage.")
        target.write_bytes(payload)
        return object_key

    def get_theme(self, theme_id: str, expected_sha256: str) -> str | None:
        if not _SAFE_ID_RE.match(theme_id):
            return None
        object_key = f"themes/{theme_id}.sbtheme"
        self._ensure_cloud_storage_in_serverless()
        if self.uses_supabase:
            url = f"{self.supabase_url}/storage/v1/object/{self.bucket}/{object_key}"
            headers = {
                "Authorization": f"Bearer {self.supabase_key}",
                "apikey": self.supabase_key,
            }
            resp = httpx.get(url, headers=headers, timeout=10.0)
            if resp.status_code == 404:
                return None
            resp.raise_for_status()
            payload = resp.content
        else:
            target = (self.local_dir / f"{theme_id}.sbtheme").resolve()
            if not target.exists():
                return None
            payload = target.read_bytes()

        if len(payload) > MAX_SBTHEME_BYTES:
            return None
        if hashlib.sha256(payload).hexdigest().lower() != expected_sha256.lower():
            return None
        return payload.decode("utf-8")

    def delete_theme(self, theme_id: str) -> None:
        if not _SAFE_ID_RE.match(theme_id):
            return
        object_key = f"themes/{theme_id}.sbtheme"
        self._ensure_cloud_storage_in_serverless()
        if self.uses_supabase:
            url = f"{self.supabase_url}/storage/v1/object/{self.bucket}/{object_key}"
            headers = {
                "Authorization": f"Bearer {self.supabase_key}",
                "apikey": self.supabase_key,
            }
            httpx.delete(url, headers=headers, timeout=10.0)
        else:
            target = (self.local_dir / f"{theme_id}.sbtheme").resolve()
            if target.exists():
                target.unlink()
