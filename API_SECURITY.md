# SoundBloom API Security Architecture

**Implementation:** [backend/main.py](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/main.py)  
**Test Suite:** [backend/test_backend.py](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/test_backend.py)  
**Production DB Reference:** [001_security_rls.sql](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/migrations/001_security_rls.sql)

---

## 1. Authentication & Session Lifecycle
- **Password Storage:** `Argon2id` (`PyNaCl nacl.pwhash.argon2id`) per user with automatic random salt; plaintext passwords are never logged or stored.
- **Access Tokens:** Short-lived HMAC-SHA256 tokens (`15 min` default TTL, `SOUNDBLOOM_ACCESS_TTL_SEC`), carrying `sub`, `sid`, `jti`, and `exp`.
- **Server-Side Session Verification:** Every authenticated request verifies both `revoked_access_tokens` (`jti`) and `auth_sessions` (`session_id`, `revoked == 0`, `expires_at > now`) in the database and reads `role` directly from `users` rather than trusting client claims.
- **Single-Use Refresh Token Rotation & Theft Detection:** `/api/v1/auth/refresh` marks the presented refresh row revoked and issues a new token in the same `family_id`. Replaying a previously rotated token immediately revokes the entire `family_id` (`auth.refresh_reuse_detected`) and logs an audit event.
- **Device Sessions & Revocation:** Users can inspect active device sessions (`GET /api/v1/auth/sessions`), revoke the current device (`POST /api/v1/auth/logout`), or revoke all sessions across devices (`POST /api/v1/auth/logout-all`).
- **MFA & Account Recovery:** Optional RFC 6238 TOTP setup/enable endpoints (`/api/v1/auth/mfa/setup`, `/api/v1/auth/mfa/enable`) with SHA-256 hashed backup recovery codes; single-use SHA-256 hashed verification & password-reset tokens (`30-60 min` expiry, revoking all sessions on reset).
- **Brute-Force & Anti-Enumeration:** Generic `200 OK` responses on `/register` duplicate emails and `/password-reset/request`; per-IP request limits (`180/min` global, `25/min` login) and 8-failure account lockout (`429`).

## 2. Authorization & Input Controls
- **BOLA / IDOR Prevention:** Synced playlists (`PUT`/`GET /api/v1/playlists/{id}`) scope strictly by `WHERE user_id = auth.user_id`. Theme deletion verifies `author_id == auth.user_id` unless server DB `role IN ('moderator', 'admin')`.
- **Strict RBAC:** Moderator routes verify `auth.role IN ('moderator', 'admin')` from the database row.
- **Request Limits & Headers:** Pydantic v2 field validation, pagination bounds (`limit 1..50`, `offset 0..5000`), middleware `413` rejection above `512 KB`, wildcard-free CORS allowlist (`SOUNDBLOOM_CORS_ORIGINS`), `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Cache-Control: no-store`, and `Content-Security-Policy: default-src 'none'`.
- **Fail-Closed Startup:** When `SOUNDBLOOM_ENV=production`, startup raises `RuntimeError` if `SOUNDBLOOM_JWT_SECRET` is unset, a placeholder, or `< 32` characters.
