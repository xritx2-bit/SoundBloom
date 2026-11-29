"""Basic security & Workshop API validation tests for SoundBloom optional backend."""

import os
import tempfile
from pathlib import Path

os.environ["SOUNDBLOOM_DB_PATH"] = str(Path(tempfile.gettempdir()) / "soundbloom_backend_test.sqlite3")

from fastapi.testclient import TestClient  # noqa: E402
from main import app  # noqa: E402


def test_register_login_and_workshop_publish() -> None:
    db_file = Path(os.environ["SOUNDBLOOM_DB_PATH"])
    if db_file.exists():
        db_file.unlink()

    client = TestClient(app)
    assert client.get("/health").json() == {"status": "ok"}

    reg = client.post(
        "/api/v1/auth/register",
        json={"email": "audiophile@example.com", "display_name": "Listener", "password": "strong-password-123"},
    )
    assert reg.status_code == 200
    token = reg.json()["token"]

    pub = client.post(
        "/api/v1/workshop/themes",
        headers={"Authorization": f"Bearer {token}"},
        json={
            "name": "Ice Bloom",
            "author": "Listener",
            "themeJson": '{"schemaVersion": 1, "name": "Ice Bloom"}',
        },
    )
    assert pub.status_code == 200
    assert pub.json()["name"] == "Ice Bloom"

    listed = client.get("/api/v1/workshop/themes")
    assert listed.status_code == 200
    assert len(listed.json()) == 1
