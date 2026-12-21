"""Verifica los APK descargados y los instaladores anteriores antes de preparar el portal."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

PACKAGES = dict(customer="cliente", merchant="restaurante", rider="repartidor", admin="admin")

def inspect_apk(path):
    def run(*args):
        return subprocess.check_output([*args, str(Path(path).resolve())], text=True)
    info = run("aapt", "dump", "badging")
    package = re.search(r"^package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'", info, re.M)
    certs = re.findall(r"^Signer #\d+ certificate SHA-256 digest: ([a-fA-F0-9]{64})$", run("apksigner", "verify", "--print-certs"), re.M)
    if not package or len(certs) != 1:
        raise ValueError("No se pudo verificar el paquete o su firma")
    return (*package.groups(), certs[0].lower(), "application-debuggable" in info)

def verify(entry):
    role = entry["role"]
    old_id, old_code, _, old_cert, _ = inspect_apk(entry["previousApk"])
    path = Path(entry["downloadedApk"])
    app_id, code, version, cert, debug = inspect_apk(path)
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    if not (old_id == app_id == "com.pachaeats."+PACKAGES[role] and int(code) > int(old_code)
            and int(code) == entry["versionCode"] and version == entry["version"]
            and cert == old_cert == entry["expectedCertificate"] and not debug
            and digest == entry["sha256"] and entry["url"].endswith("/"+path.name)):
        raise ValueError("Revisar identidad, firma, versión o integridad de "+role)
    return {**{k:entry[k] for k in ("role","version","versionCode","url","sha256","publishedAt","channel","draft","prerelease")}, "verified":True}

if __name__ == "__main__":
    manifest = json.loads(Path(sys.argv[1]).read_text())
    print(json.dumps({"credit":manifest["credit"],"records":[verify(e) for e in manifest["records"]]}))
