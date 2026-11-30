"""PostgreSQL / Supabase migration runner for SoundBloom backend."""

from __future__ import annotations

import os
from pathlib import Path


def run_migrations(database_url: str | None = None) -> list[str]:
    url = (database_url or os.environ.get("SOUNDBLOOM_DATABASE_URL", "")).strip()
    if not url.startswith(("postgresql://", "postgres://")):
        raise RuntimeError(
            "SOUNDBLOOM_DATABASE_URL must be a postgresql:// connection string."
        )
    import psycopg  # type: ignore[import-not-found]

    migrations_dir = Path(__file__).resolve().parent / "migrations"
    sql_files = sorted(migrations_dir.glob("*.sql"))
    applied: list[str] = []

    sslmode = os.environ.get("SOUNDBLOOM_PG_SSLMODE", "require")
    with psycopg.connect(url, sslmode=sslmode) as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                CREATE TABLE IF NOT EXISTS schema_migrations (
                    filename TEXT PRIMARY KEY,
                    applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                )
                """
            )
            cur.execute("SELECT filename FROM schema_migrations")
            already = {row[0] for row in cur.fetchall()}

            for sql_path in sql_files:
                if sql_path.name in already:
                    continue
                cur.execute(sql_path.read_text(encoding="utf-8"))
                cur.execute(
                    "INSERT INTO schema_migrations (filename) VALUES (%s)",
                    (sql_path.name,),
                )
                applied.append(sql_path.name)
        conn.commit()
    return applied


if __name__ == "__main__":
    done = run_migrations()
    print("Applied migrations:", done or "up-to-date")
