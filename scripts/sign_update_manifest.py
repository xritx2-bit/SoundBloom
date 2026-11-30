"""Signs and verifies SoundBloom release update manifests using Ed25519 (PyNaCl)."""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path

from nacl.signing import SigningKey, VerifyKey


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def canonical_payload(
    *,
    version: str,
    version_code: int,
    min_supported_version_code: int,
    download_url: str,
    sha256_hex: str,
) -> str:
    return (
        f"soundbloom-update-v1|{version}|{version_code}|"
        f"{min_supported_version_code}|{download_url}|{sha256_hex}"
    )


def sign_manifest(
    *,
    artifact_path: Path,
    version: str,
    version_code: int,
    min_supported_version_code: int,
    download_url: str,
    private_key_path: Path,
    output_manifest_path: Path,
) -> dict[str, object]:
    raw_key = private_key_path.read_bytes()
    if len(raw_key) != 32:
        raise ValueError("Ed25519 seed key must be exactly 32 raw bytes.")
    sk = SigningKey(raw_key)
    digest = sha256_file(artifact_path)
    payload = canonical_payload(
        version=version,
        version_code=version_code,
        min_supported_version_code=min_supported_version_code,
        download_url=download_url,
        sha256_hex=digest,
    )
    sig_b64 = base64.b64encode(sk.sign(payload.encode("utf-8")).signature).decode("ascii")
    pub_b64 = base64.b64encode(sk.verify_key.encode()).decode("ascii")

    # Self-verify fail-closed
    VerifyKey(base64.b64decode(pub_b64)).verify(
        payload.encode("utf-8"), base64.b64decode(sig_b64)
    )

    manifest = {
        "version": version,
        "versionCode": version_code,
        "minSupportedVersionCode": min_supported_version_code,
        "downloadUrl": download_url,
        "sha256": digest,
        "signature": sig_b64,
        "publicKeyEd25519": pub_b64,
    }
    output_manifest_path.parent.mkdir(parents=True, exist_ok=True)
    output_manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    return manifest


def main() -> None:
    default_key = (
        Path(os.path.expanduser("~")) / ".soundbloom" / "signing" / "update_ed25519.key"
    )
    parser = argparse.ArgumentParser(description="Sign SoundBloom release update manifest")
    parser.add_argument("--artifact", required=True, type=Path)
    parser.add_argument("--version", required=True)
    parser.add_argument("--version-code", required=True, type=int)
    parser.add_argument("--min-supported", default=1, type=int)
    parser.add_argument("--download-url", required=True)
    parser.add_argument("--key", default=default_key, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()

    manifest = sign_manifest(
        artifact_path=args.artifact,
        version=args.version,
        version_code=args.version_code,
        min_supported_version_code=args.min_supported,
        download_url=args.download_url,
        private_key_path=args.key,
        output_manifest_path=args.out,
    )
    print(f"Signed update manifest written to {args.out} (sha256={manifest['sha256']})")


if __name__ == "__main__":
    main()
