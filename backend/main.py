"""Optional SoundBloom Backend Service (Phase 11).

Provides account authentication (PBKDF2-HMAC-SHA256 + HMAC token),
playlist/favorites sync, and Community SoundBloom Workshop (.sbtheme) publishing/downloading.
Never required for offline local playback.
"""

from __future__ import annotations

import hashlib
import hmac
import json
import os
import secrets
import sqlite3
import time
from pathlib import Path
from typing import Any

from fastapi import Depends, FastAPI, Header, HTTPException
from pydantic import BaseModel, Field

DB_PATH = Path(os.environ.get("SOUNDBLOOM_DB_PATH", "soundbloom_backend.sqlite3"))
TOKEN_SECRET = os.environ.get("SOUNDBLOOM_JWT_SECRET", secrets.token_hex(32)).encode("utf-8")

app = FastAPI(title="SoundBloom Optional Sync & Workshop API", version="0.1.0")


def get_conn() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.executescript(
        """
        CREATE TABLE IF NOT EXISTS users (
            id TEXT PRIMARY KEY,
            email TEXT UNIQUE NOT NULL,
            display_name TEXT NOT NULL,
            password_hash TEXT NOT NULL,
            created_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS workshop_themes (
            id TEXT PRIMARY KEY,
            author_id TEXT NOT NULL,
            author_name TEXT NOT NULL,
            name TEXT NOT NULL,
            theme_json TEXT NOT NULL,
            downloads INTEGER NOT NULL DEFAULT 0,
            published_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS synced_playlists (
            user_id TEXT NOT NULL,
            playlist_id TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (user_id, playlist_id)
        );
        """
    )
    return conn


def _hash_password(password: str, salt: str | None = None) -> str:
    salt = salt or secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), 120_000).hex()
    return f"{salt}${digest}"


def _verify_password(password: str, stored: str) -> bool:
    salt, expected = stored.split("$", 1)
    return hmac.compare_digest(_hash_password(password, salt), stored)


def _issue_token(user_id: str) -> str:
    exp = int(time.time()) + 86400
    payload = f"{user_id}.{exp}"
    sig = hmac.new(TOKEN_SECRET, payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return f"{payload}.{sig}"


def _require_user(authorization: str | None = Header(default=None)) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token")
    token = authorization.split(" ", 1)[1].strip()
    parts = token.split(".")
    if len(parts) != 3:
        raise HTTPException(status_code=401, detail="Invalid token format")
    user_id, exp_s, sig = parts
    expected = hmac.new(TOKEN_SECRET, f"{user_id}.{exp_s}".encode("utf-8"), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(sig, expected) or int(exp_s) < int(time.time()):
        raise HTTPException(status_code=401, detail="Expired or invalid token")
    return user_id


class RegisterRequest(BaseModel):
    email: str = Field(min_length=4, max_length=120)
    display_name: str = Field(min_length=1, max_length=60)
    password: str = Field(min_length=8, max_length=128)


class LoginRequest(BaseModel):
    email: str
    password: str


class WorkshopPublishRequest(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    author: str = Field(min_length=1, max_length=60)
    themeJson: str = Field(min_length=2, max_length=32768)


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.post("/api/v1/auth/register")
def register(body: RegisterRequest) -> dict[str, Any]:
    uid = secrets.token_hex(12)
    with get_conn() as conn:
        try:
            conn.execute(
                "INSERT INTO users (id, email, display_name, password_hash, created_at) VALUES (?, ?, ?, ?, ?)",
                (uid, body.email.lower().strip(), body.display_name.strip(), _hash_password(body.password), int(time.time())),
            )
        except sqlite3.IntegrityError as exc:
            raise HTTPException(status_code=409, detail="Email already registered") from exc
    return {"userId": uid, "token": _issue_token(uid)}


@app.post("/api/v1/auth/login")
def login(body: LoginRequest) -> dict[str, Any]:
    with get_conn() as conn:
        row = conn.execute("SELECT id, password_hash FROM users WHERE email = ?", (body.email.lower().strip(),)).fetchone()
        if not row or not _verify_password(body.password, row["password_hash"]):
            raise HTTPException(status_code=401, detail="Invalid credentials")
        return {"userId": row["id"], "token": _issue_token(row["id"])}


@app.get("/api/v1/workshop/themes")
def list_workshop_themes() -> list[dict[str, Any]]:
    with get_conn() as conn:
        rows = conn.execute(
            "SELECT id, author_name, name, theme_json, downloads, published_at FROM workshop_themes ORDER BY published_at DESC LIMIT 100"
        ).fetchall()
    return [
        {
            "id": r["id"],
            "author": r["author_name"],
            "name": r["name"],
            "themeJson": r["theme_json"],
            "downloads": r["downloads"],
            "publishedAt": r["published_at"],
        }
        for r in rows
    ]


@app.post("/api/v1/workshop/themes")
def publish_workshop_theme(body: WorkshopPublishRequest, user_id: str = Depends(_require_user)) -> dict[str, Any]:
    # Strict declarative JSON validation — reject malformed or unsupported schemaVersion
    try:
        parsed = json.loads(body.themeJson)
    except json.JSONDecodeError as exc:
        raise HTTPException(status_code=400, detail="Invalid .sbtheme JSON") from exc
    if not isinstance(parsed, dict) or parsed.get("schemaVersion") != 1:
        raise HTTPException(status_code=400, detail="Unsupported .sbtheme schemaVersion")

    tid = secrets.token_hex(12)
    now = int(time.time())
    with get_conn() as conn:
        conn.execute(
            "INSERT INTO workshop_themes (id, author_id, author_name, name, theme_json, downloads, published_at) VALUES (?, ?, ?, ?, ?, 0, ?)",
            (tid, user_id, body.author.strip(), body.name.strip(), body.themeJson, now),
        )
    return {
        "id": tid,
        "author": body.author.strip(),
        "name": body.name.strip(),
        "themeJson": body.themeJson,
        "downloads": 0,
    }
