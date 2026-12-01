# SoundBloom Community Workshop & Theme Security Specification

**Last Updated:** 2026-11-30  
**Implemented Modules:** [sb_theme.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/theme_studio/lib/src/sb_theme.dart), [workshop_validator.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/theme_studio/lib/src/workshop_validator.dart), [workshop_client.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/theme_studio/lib/src/workshop_client.dart), and [backend/main.py](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/main.py)

---

## 1. Declarative-Only Execution Guarantee
Themes in SoundBloom are strictly **declarative styling presets**:
- Zero scripts, templates, macros, WebViews, native DLLs, or custom user shader programs (`.glsl`, `.wgsl`, `.hlsl`, `.spv`) are ever loaded or executed.
- Themes cannot read credentials, touch local library files, inspect audio buffers, modify DSP filters, or make outbound network requests.

## 2. `.sbtheme` Schema v2 Validation & v1 Migration (Client & Server)
- **Payload Size Cap:** Strictly rejected above `64 KB` (`65,536` bytes).
- **Schema & Key Allowlist:** Both `backend/main.py` (`_ALLOWED_THEME_KEYS`) and `SoundBloomThemeConfig.parseSbThemeJson` support schema `v2` (and safe `v1` migration stripping legacy Aurora keys), reject `shaderCode`/`glsl`/`script`/`eval`/`command`/`webhook`/`networkUrl`, and clamp all numeric floats/integers (`glassBlurSigma`, `glassTintOpacity`, `panelRadius`, `effectIntensity`, `effectSpeed`, `artworkDiffusionBlur`, `lyricFontScale`, etc.).
- **Stored XSS Prevention:** Control characters, HTML angle brackets (`<`, `>`), `javascript:`, `vbscript:`, `data:text/html`, and `on\w+=` event attributes are rejected on publish and stripped by `WorkshopPackageValidator.sanitizeWorkshopMetadataText`.
- **Safe Recovery:** SoundBloom always keeps immutable built-in fallback presets (`softLight` default, `liquidGlass`, `midnightMinimal`, `amoled`) and supports one-click `resetDefaultTheme()`.

## 3. Packaged Bundle & Asset Limits (`WorkshopPackageValidator`)
When inspecting packaged ZIP bundles before extraction:
1. **ZIP Archive Limits:** Max `5 MB` compressed archive, max `10 MB` total extracted bytes, max `32` entries, max `2 MB` per asset, max compression ratio `20:1` (ZIP bomb rejection).
2. **Traversal & Symlink Blocking:** Normalizes slashes and rejects `..`, `.`, leading `/`, `C:`, NUL bytes, and POSIX symbolic links (`mode & 0170000 == 0120000`).
3. **File Extension Allowlist:** Permits `.json`, `.sbtheme`, `.svg`, `.png`, `.webp`, `.ttf`, `.otf`, `.txt`; explicitly blocks `.exe`, `.dll`, `.so`, `.dylib`, `.bat`, `.ps1`, `.js`, `.py`, `.sh`, `.glsl`, `.spv`, `.frag`, `.vert`.
4. **Asset Verification:**
   - **SVG (`validateSvgAsset`):** Rejects `<script>`, `<foreignObject>`, `<iframe>`, `<object>`, `<embed>`, `<animate>`, `on*=`, `javascript:`, and remote `http(s):`/`file:` URLs.
   - **PNG (`validatePngDimensions`):** Reads PNG `IHDR` header to enforce `1 <= width, height <= 4096`.
   - **Fonts (`validateFontBytes`):** Verifies TTF (`00 01 00 00` / `true`) or OTF (`OTTO`) magic headers.

## 4. Workshop Backend Controls & Moderation
- **Creator Quota:** Default `20` themes per user (`WORKSHOP_QUOTA_PER_USER`).
- **Integrity Digest:** Stores canonical SHA-256 (`package_sha256`) alongside each published theme.
- **Reporting & Quarantine:** Users can report abusive/malicious entries (`POST /api/v1/workshop/themes/{id}/report`); `>= 3` unique user reports automatically transition the item to `quarantined`, hiding it from public listings until reviewed by a `moderator`/`admin` via `POST /api/v1/admin/workshop/themes/{id}/moderation`.
