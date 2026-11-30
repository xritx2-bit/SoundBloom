-- Community Workshop Object Storage metadata columns & indexes
ALTER TABLE IF EXISTS workshop_themes
    ADD COLUMN IF NOT EXISTS storage_object_key TEXT NOT NULL DEFAULT '';

ALTER TABLE IF EXISTS workshop_themes
    ADD COLUMN IF NOT EXISTS package_size_bytes INTEGER NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_workshop_themes_approved_published
    ON workshop_themes (moderation_status, published_at DESC);

CREATE INDEX IF NOT EXISTS idx_auth_sessions_user_id
    ON auth_sessions (user_id);
