# SoundBloom Deployment & Infrastructure Security Guide

**Status Classification:** Deployment-dependent controls (ready for provisioning; not yet deployed to external cloud servers).

---

## 1. Edge, TLS, WAF & DDoS Protection
When deploying `backend/main.py` publicly for account sync and Community Workshop:
- **HTTPS-Only + Modern TLS:** Terminate TLS at a managed reverse proxy (Cloudflare / Nginx / Envoy) enforcing **TLS 1.3** (minimum **TLS 1.2** with AEAD suites), HSTS (`max-age=31536000; includeSubDomains`), and automatic HTTP->HTTPS redirect.
- **Origin Isolation:** Restrict firewall ingress on backend port (`8000`) exclusively to trusted reverse-proxy / Cloudflare IP ranges or private VPC tunnels (`cloudflared`), blocking direct public internet access to origin IPs and blocking SSH/DB ports from `0.0.0.0/0`.
- **DDoS, WAF & Bot Mitigation:** Enable managed WAF rulesets (SQLi/XSS/protocol anomalies), bot challenges on `/api/v1/auth/register` and `/login`, upstream request timeouts (`15s`), connection caps, and Nginx/Cloudflare edge rate limits complementing the app-level middleware.

## 2. Database Hardening & Backups (PostgreSQL Production)
- **Private VPC Networking:** Never expose PostgreSQL port `5432` to the public internet. Require `sslmode=verify-full`.
- **Least Privilege & RLS:** Apply [001_security_rls.sql](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/migrations/001_security_rls.sql) so the application connects as restricted role `soundbloom_app` with row-level ownership isolation enabled.
- **Encryption & Backups:** Enable KMS/AES-256 disk & snapshot encryption at rest, automated daily encrypted backups (`pg_dump | age` / cloud KMS), and quarterly automated restore verification into isolated staging databases.

## 3. Code Signing & Release Infrastructure (Blocked Pending Keys)
- **Windows Authenticode:** Keep EV/OV signing certificates or Azure Trusted Signing HSM credentials strictly outside the repo and build runners; sign `soundbloom_audio.dll`, `soundbloom_desktop.exe`, and Inno Setup installer before public distribution.
- **Update Manifest Signing:** Sign update manifests offline using an asymmetric Ed25519 key matching the public key compiled into `UpdateSignatureVerifier`; `SoundBloomUpdateSecurity` fails closed when unsigned.
- **Secrets Management:** Inject `SOUNDBLOOM_JWT_SECRET`, DB DSN, and provider secrets strictly via runtime vault/environment variables (`SOUNDBLOOM_ENV=production` refuses startup without a >= 32-char secret).
