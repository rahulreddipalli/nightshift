"""Create a private host configuration and self-signed TLS identity."""
import argparse
from datetime import datetime, timedelta, timezone
import hashlib
import json
from pathlib import Path
import secrets
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import NameOID

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--apps", required=True, type=Path)
    parser.add_argument("--name", default="Gaming PC")
    parser.add_argument("--uuid", default="")
    parser.add_argument("--address", required=True, help="Host LAN IP or DNS name")
    parser.add_argument("--mac", required=True, help="Ethernet MAC address")
    parser.add_argument("--artwork-root", action="append", default=[])
    parser.add_argument("--config", default="config.json", type=Path)
    args = parser.parse_args()
    path = args.config.resolve()
    cert_path, key_path = path.with_suffix(".pem"), path.with_suffix(".key")
    if any(p.exists() for p in (path, cert_path, key_path)):
        parser.error("Configuration or certificate already exists; refusing to overwrite")
    if not args.apps.is_file():
        parser.error("apps.json not found")
    path.parent.mkdir(parents=True, exist_ok=True)
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Nightshift host")])
    now = datetime.now(timezone.utc)
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name)
        .public_key(key.public_key()).serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(minutes=5)).not_valid_after(now + timedelta(days=1825))
        .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
        .sign(key, hashes.SHA256()))
    key_path.write_bytes(key.private_bytes(serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
    cert_path.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
    token = secrets.token_urlsafe(32)
    config = {
        "bind": args.address, "port": 8765, "host_name": args.name,
        "host_uuid": args.uuid, "host_address": args.address, "mac": args.mac,
        "apps_path": str(args.apps.resolve()),
        "artwork_roots": [str(args.apps.resolve().parent)] + args.artwork_root,
        "hidden_apps": ["Desktop", "Virtual Display"],
        "token": token, "hook_token": secrets.token_urlsafe(32),
        "cert": str(cert_path), "key": str(key_path),
        "auto_sleep": False, "grace_seconds": 300,
        "remote_commands": [], "local_commands": [], "before_sleep_commands": []
    }
    path.write_text(json.dumps(config, indent=2), encoding="utf-8")
    for p in (path, key_path):
        p.chmod(0o600)
    print("Enter these connection details privately into Nightshift:")
    print(json.dumps({"url": f"https://{args.address}:8765", "token": token,
        "fingerprint": hashlib.sha256(cert.public_bytes(serialization.Encoding.DER)).hexdigest(),
        "mac": args.mac, "host_name": args.name}, indent=2))
    print("Do not commit the generated config, key or token.")

if __name__ == "__main__":
    main()
