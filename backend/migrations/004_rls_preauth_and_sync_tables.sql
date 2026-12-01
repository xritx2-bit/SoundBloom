-- PostgreSQL Row-Level Security updates for pre-auth refresh lookups,
-- synced_favorites / synced_themes isolation, and least-privilege role grants.

GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO soundbloom_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO soundbloom_app;

ALTER TABLE IF EXISTS auth_sessions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS auth_sessions_owner_isolation ON auth_sessions;
CREATE POLICY auth_sessions_owner_isolation ON auth_sessions
    USING (
        user_id = current_setting('app.current_user_id', true)
        OR (
            COALESCE(current_setting('app.current_refresh_hash', true), '') <> ''
            AND refresh_hash = current_setting('app.current_refresh_hash', true)
        )
    )
    WITH CHECK (user_id = current_setting('app.current_user_id', true));

ALTER TABLE IF EXISTS synced_favorites ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS synced_favorites_owner_isolation ON synced_favorites;
CREATE POLICY synced_favorites_owner_isolation ON synced_favorites
    USING (user_id = current_setting('app.current_user_id', true))
    WITH CHECK (user_id = current_setting('app.current_user_id', true));

ALTER TABLE IF EXISTS synced_themes ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS synced_themes_owner_isolation ON synced_themes;
CREATE POLICY synced_themes_owner_isolation ON synced_themes
    USING (user_id = current_setting('app.current_user_id', true))
    WITH CHECK (user_id = current_setting('app.current_user_id', true));
