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
    subprocess.run([flutter, "create", "--platforms=android,windows",
                    "--org", "com.nightshift", "--project-name", "gaming", str(path)], check=True,
                    shell=os.name == "nt")
    for name in ("android", "windows"):
        shutil.copytree(path / name, root / name, dirs_exist_ok=True)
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
    doc.find("application").set(f"{{{ns}}}label", "Nightshift")
    tree.write(manifest, encoding="utf-8", xml_declaration=True)
subprocess.run([flutter, "pub", "get"], cwd=root, check=True, shell=os.name == "nt")
