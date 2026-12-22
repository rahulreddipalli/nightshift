"""Generate Flutter's platform scaffolding and install the Android bridge."""
import os
import pathlib
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET

root = pathlib.Path(__file__).resolve().parent
flutter = shutil.which("flutter")
if flutter is None:
    raise SystemExit("Flutter SDK not found in PATH")
with tempfile.TemporaryDirectory() as temp:
    path = pathlib.Path(temp) / "gaming"
    subprocess.run([flutter, "create", "--platforms=android,windows,web",
                    "--org", "com.nightshift", "--project-name", "gaming", str(path)], check=True,
                    shell=os.name == "nt")
    for name in ("android", "windows", "web"):
        shutil.copytree(path / name, root / name, dirs_exist_ok=True)
    web_index = root / "web/index.html"
    raw = web_index.read_text(encoding="utf-8")
    raw = raw.replace("<title>gaming</title>", "<title>Nightshift Echo</title>")
    raw = raw.replace('content="gaming"', 'content="Nightshift Echo"')
    web_index.write_text(raw, encoding="utf-8")
    manifest_json = root / "web/manifest.json"
    import json
    web_manifest = json.loads(manifest_json.read_text(encoding="utf-8"))
    web_manifest.update(name="Nightshift Echo", short_name="Echo", theme_color="#0d1018", background_color="#0d1018")
    manifest_json.write_text(json.dumps(web_manifest, indent=2), encoding="utf-8")
    windows_rc = root / "windows/runner/Runner.rc"
    rc = windows_rc.read_text(encoding="utf-8")
    rc = rc.replace('VALUE "FileDescription", "gaming"', 'VALUE "FileDescription", "Nightshift Echo"').replace('VALUE "ProductName", "gaming"', 'VALUE "ProductName", "Nightshift Echo"')
    windows_rc.write_text(rc, encoding="utf-8")
    windows_cpp = root / "windows/runner/main.cpp"
    cpp = windows_cpp.read_text(encoding="utf-8").replace('L"gaming"', 'L"Nightshift Echo"')
    windows_cpp.write_text(cpp, encoding="utf-8")
    dest = root / "android/app/src/main/kotlin/com/nightshift/gaming/MainActivity.kt"
    shutil.copyfile(root / "native/MainActivity.kt", dest)
    manifest = root / "android/app/src/main/AndroidManifest.xml"
    ns = "http://schemas.android.com/apk/res/android"
    ET.register_namespace("android", ns)
    tree = ET.parse(manifest)
    doc = tree.getroot()
    ET.SubElement(doc, "uses-permission", {f"{{{ns}}}name": "android.permission.INTERNET"})
    queries = doc.find("queries")
    if queries is None:
        queries = ET.SubElement(doc, "queries")
    ET.SubElement(queries, "package", {f"{{{ns}}}name": "com.limelight.noir"})
    doc.find("application").set(f"{{{ns}}}label", "Nightshift Echo")
    tree.write(manifest, encoding="utf-8", xml_declaration=True)
subprocess.run([flutter, "pub", "get"], cwd=root, check=True, shell=os.name == "nt")
