# SoundBloom Security Monitoring & Incident Response Plan

**Last Updated:** 2026-11-30

---

## 1. Security Telemetry & Audit Logging
- **Backend Audit Log (`audit_logs` table):** Records `auth.register`, `auth.login` (success/failed), `auth.login_mfa`, `auth.refresh_reuse_detected`, `auth.logout`, `auth.logout_all`, `auth.pw_reset_confirm`, `workshop.publish`, `workshop.delete`, `workshop.report`, `admin.workshop.moderate`, `account.export`, and `account.delete` with timestamps, actor IDs, and outcome metadata (strictly excluding passwords and raw tokens).
- **Alert Triggers (for Production Log Forwarder):**
  - Alert immediately on any `auth.refresh_reuse_detected` burst (token theft replay).
  - Alert on sustained 429 IP/account lockouts (credential stuffing).
  - Alert on `workshop.report` quarantine threshold triggers (`>= 3` reports).
  - Restrict audit-log storage access strictly to security-ops roles (append-only in production).
- **Client Redaction:** Local/telemetry diagnostics pass through `PrivacySafeLogger.redact` before any formatting.

## 2. Incident Response Procedures
1. **Detection & Triage (T+0 to 30m):** Confirm scope via `audit_logs`, WAF logs, or dependency advisory; classify P0 (active exploit/key leak) vs P1/P2.
2. **Containment:**
   - **Account Compromise:** Trigger `POST /api/v1/auth/logout-all` for affected users or revoke rows directly in `auth_sessions` and reset `password_hash` via mandatory reset flow.
   - **Malicious Workshop Package:** Immediately set `moderation_status = 'rejected'` via `POST /api/v1/admin/workshop/themes/{id}/moderation` and purge CDN edge cache.
   - **Signing / JWT Secret Compromise:** Rotate `SOUNDBLOOM_JWT_SECRET` immediately (invalidating all active HMAC access tokens globally), rotate compromised provider/DB credentials, and publish revoked certificate CRL/update manifests if signing keys were impacted.
3. **Eradication & Recovery:** Patch root cause, add regression test, verify clean staging restore (if DB impacted) or push emergency signed update via `SoundBloomUpdateSecurity` bumping `minSupportedVersionCode` above the vulnerable build.
4. **Disclosure:** Publish coordinated security advisory with affected versions, SHA-256 checksums, and mitigation steps (`SECURITY.md` disclosure channel).
