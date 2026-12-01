-- SoundBloom Production PostgreSQL Hardening & Row-Level Security (Reference Migration)
-- Enforces least-privilege DB role separation and object-level isolation at the database layer.

DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'soundbloom_app') THEN
        CREATE ROLE soundbloom_app WITH LOGIN NOINHERIT;
    END IF;
END
$$;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO soundbloom_app;

ALTER TABLE IF EXISTS synced_playlists ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS synced_playlists_owner_isolation ON synced_playlists;
CREATE POLICY synced_playlists_owner_isolation ON synced_playlists
    USING (user_id = current_setting('app.current_user_id', true))
    WITH CHECK (user_id = current_setting('app.current_user_id', true));

ALTER TABLE IF EXISTS auth_sessions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS auth_sessions_owner_isolation ON auth_sessions;
CREATE POLICY auth_sessions_owner_isolation ON auth_sessions
    USING (user_id = current_setting('app.current_user_id', true))
    WITH CHECK (user_id = current_setting('app.current_user_id', true));
