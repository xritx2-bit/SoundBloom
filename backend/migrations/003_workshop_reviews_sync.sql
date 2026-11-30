-- Workshop theme versions, ratings & reviews, user profiles, and favorites/theme sync
ALTER TABLE IF EXISTS workshop_themes
    ADD COLUMN IF NOT EXISTS version TEXT NOT NULL DEFAULT '1.0.0';

ALTER TABLE IF EXISTS workshop_themes
    ADD COLUMN IF NOT EXISTS rating_avg DOUBLE PRECISION NOT NULL DEFAULT 0.0;

ALTER TABLE IF EXISTS workshop_themes
    ADD COLUMN IF NOT EXISTS rating_count INTEGER NOT NULL DEFAULT 0;

CREATE TABLE IF NOT EXISTS workshop_reviews (
    id TEXT PRIMARY KEY,
    theme_id TEXT NOT NULL REFERENCES workshop_themes(id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    author_name TEXT NOT NULL,
    rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
    comment TEXT NOT NULL DEFAULT '',
    created_at BIGINT NOT NULL,
    UNIQUE(theme_id, user_id)
);

CREATE TABLE IF NOT EXISTS synced_favorites (
    user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    payload_json TEXT NOT NULL,
    updated_at BIGINT NOT NULL
);

CREATE TABLE IF NOT EXISTS synced_themes (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    theme_id TEXT NOT NULL,
    payload_json TEXT NOT NULL,
    updated_at BIGINT NOT NULL,
    PRIMARY KEY (user_id, theme_id)
);
