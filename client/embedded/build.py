"""Build Echo as the launcher of an embedded non-root Artemis Android application.

The supplied Artemis checkout must be the pinned revision, including its recursive
submodules. Nothing inside the renderer, GameStream protocol, preference logic,
pairing, or controllers is reimplemented.
"""
from __future__ import annotations

import argparse
import pathlib
import re
import shutil
import subprocess
import xml.etree.ElementTree as ET

from settings_integration import patch_settings
from host_integration import patch_hosts
from game_profiles import patch_game_profiles
from launch_integration import patch_launch
from branding import patch_branding

CLIENT = pathlib.Path(__file__).resolve().parents[1]
ARTEMIS_REVISION = "c5cf27f4dc822db0e863c4691e7a70c74bea977a"
NS = "http://schemas.android.com/apk/res/android"
A = f"{{{NS}}}"
ET.register_namespace("android", NS)


def run(*args: str, cwd: pathlib.Path) -> None:
    subprocess.run(args, cwd=cwd, check=True)


def replace_once(text: str, old: str, new: str) -> str:
    if text.count(old) != 1:
        raise ValueError(f"Upstream changed: expected exactly one {old!r}")
    return text.replace(old, new, 1)


def prepare_module(module: pathlib.Path) -> str:
    if module.exists():
        raise ValueError("Use a new directory for the Flutter module")
    run("flutter", "create", "--template=module", "--org=com.nightshift",
        "--project-name=echo_module", "--no-pub", str(module), cwd=module.parent)
    generated = (module / "pubspec.yaml").read_text()
    match = re.search(r"(?m)^  module:\s*\n(?:^    .*\n?)+", generated)
    if not match:
        raise ValueError("Flutter did not generate a module configuration")
    pubspec = (CLIENT / "pubspec.yaml").read_text()
    (module / "pubspec.yaml").write_text(pubspec.rstrip() + "\n" + match.group())
    shutil.copytree(CLIENT / "lib", module / "lib", dirs_exist_ok=True)
    assets = CLIENT / "assets"
    if assets.is_dir():
        shutil.copytree(assets, module / "assets", dirs_exist_ok=True)
    if (CLIENT / "pubspec.lock").is_file():
        shutil.copyfile(CLIENT / "pubspec.lock", module / "pubspec.lock")
    run("flutter", "pub", "get", cwd=module)
    run("flutter", "build", "aar", "--no-debug", "--no-profile",
        "--target-platform=android-arm64", cwd=module)
    repo = module / "build/host/outputs/repo"
    poms = list(repo.rglob("flutter_release-*.pom"))
    if len(poms) != 1:
        raise ValueError("Expected one Flutter release AAR POM")
    pom = ET.parse(poms[0]).getroot()
    def field(name: str) -> str:
        element = pom.find("{*}" + name)
        if element is None or not element.text:
            raise ValueError(f"Missing {name} in Flutter AAR POM")
        return element.text
    return ":".join(field(k) for k in ("groupId", "artifactId", "version"))


def patch_artemis(artemis: pathlib.Path, module: pathlib.Path, coordinates: str) -> None:
    root_gradle = artemis / "build.gradle"
    build = root_gradle.read_text()
    # Keep upstream repositories, adding the local Flutter AAR and its engine.
    target = 'maven { url = uri("https://jitpack.io") }'
    local = (module / "build/host/outputs/repo").as_posix()
    local = local.replace("'", "\\'")
    build = replace_once(build, target, target + "\n" +
                         f"        maven {{ url = uri('{local}') }}\n" +
                         '        maven { url = uri("https://storage.googleapis.com/download.flutter.io") }')
    root_gradle.write_text(build)

    app_gradle = artemis / "app/build.gradle"
    build = app_gradle.read_text()
    build = replace_once(build, "minSdk 21", "minSdk 24")
    build = replace_once(build, 'versionName "20.2.6"', 'versionName "0.6.0"')
    build = replace_once(build, "versionCode = 57", "versionCode = 8")
    # Separate package from upstream Artemis and the old Echo handoff preview.
    build = replace_once(build, 'applicationId "com.limelight"', 'applicationId "com.nightshift.echo"')
    build = replace_once(build, 'applicationId "com.limelight.root"', 'applicationId "com.nightshift.echo.root"')
    build = replace_once(build, 'applicationIdSuffix ".noir"', 'signingConfig signingConfigs.debug')
    build = build.replace('resValue "string", "app_label", "Artemis"', 'resValue "string", "app_label", "Nightshift Echo"')
    build = build.replace('resValue "string", "app_label_game", "Artemis (Game)"', 'resValue "string", "app_label_game", "Nightshift Echo"')
    build = build.replace('resValue "string", "app_label_root", "Artemis (Root)"', 'resValue "string", "app_label_root", "Nightshift Echo (Root)"')
    # Initially avoid an extra R8 pass over the Flutter engine/plugins.
    build = build.replace("minifyEnabled true", "minifyEnabled false")
    build = replace_once(build, 'include "x86", "x86_64", "armeabi-v7a", "arm64-v8a"', 'include "arm64-v8a"')
    build = re.sub(r'("obtainium_app_url",\s*)"https://apps\.obtainium[^"]+"',
                   r'\1"https://github.com/rahulreddipalli/nightshift"', build)
    build = replace_once(build, "dependencies {", f"dependencies {{\n    implementation '{coordinates}'\n    implementation 'androidx.window:window-java:1.3.0'")
    app_gradle.write_text(build)

    manifest = artemis / "app/src/main/AndroidManifest.xml"
    tree = ET.parse(manifest)
    app = tree.getroot().find("application")
    if app is None:
        raise ValueError("Artemis application declaration missing")
    app.set(A + "allowBackup", "false")
    app.set(A + "icon", "@drawable/echo_launcher_icon")
    pc = next(node for node in app.findall("activity") if node.get(A + "name") == ".PcView")
    pc.set(A + "exported", "false")
    for node in pc.findall("intent-filter"):
        if any(c.get(A + "name") == "android.intent.action.MAIN" for c in node.findall("action")):
            pc.remove(node)
    # StreamSettings handles category/advanced navigation before exiting.
    stream_settings = next(node for node in app.findall("activity")
                           if node.get(A + "name") == ".preferences.StreamSettings")
    stream_settings.set(A + "enableOnBackInvokedCallback", "false")
    echo = ET.SubElement(app, "activity", {
        A + "name": "com.nightshift.gaming.EchoActivity",
        A + "exported": "true",
        A + "label": "Nightshift Echo",
        A + "theme": "@style/EchoLaunchTheme",
        A + "hardwareAccelerated": "true",
        A + "resizeableActivity": "true",
        A + "windowSoftInputMode": "adjustResize",
        A + "configChanges": "orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode",
    })
    intent = ET.SubElement(echo, "intent-filter")
    ET.SubElement(intent, "action", {A + "name": "android.intent.action.MAIN"})
    ET.SubElement(intent, "category", {A + "name": "android.intent.category.LAUNCHER"})
    ET.SubElement(intent, "category", {A + "name": "android.intent.category.LEANBACK_LAUNCHER"})
    ET.SubElement(app, "meta-data", {A + "name": "flutterEmbedding", A + "value": "2"})
    tree.write(manifest, encoding="utf-8", xml_declaration=True)

    java = artemis / "app/src/main/java/com/nightshift/gaming"
    java.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(CLIENT / "embedded/EchoActivity.java", java / "EchoActivity.java")
    res = artemis / "app/src/main/res/values"
    (res / "echo_theme.xml").write_text("""<resources>
  <style name="EchoLaunchTheme" parent="SettingsTheme">
    <item name="android:windowBackground">#0D1018</item>
    <item name="android:statusBarColor">#0D1018</item>
    <item name="android:navigationBarColor">#0D1018</item>
    <item name="android:windowLightStatusBar">false</item>
  </style>
</resources>
""")
    drawable = artemis / "app/src/main/res/drawable"
    (drawable / "echo_launcher_icon.xml").write_text("""<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
  <path android:fillColor="#0D1018" android:pathData="M0,0h108v108h-108z"/>
  <path android:fillColor="#A4B9FF" android:pathData="M66,17 A38,38 0,1 0,88 81 A35,35 0,0 1,66 17Z"/>
  <path android:strokeColor="#E7EDFF" android:strokeWidth="4" android:strokeLineCap="round"
      android:pathData="M68,48 L75,48 L80,39 L86,58 L91,48 L96,48"/>
</vector>
""")
    # Keep original PreferenceFragments and dialogs, but harmonize their accent.
    styles = res / "styles.xml"
    text = styles.read_text()
    theme = '<style name="SettingsTheme" parent="Theme.AppCompat.NoActionBar">'
    text = replace_once(text, theme, theme + '''
        <item name="colorAccent">#A4B9FF</item>
        <item name="android:colorAccent">#A4B9FF</item>''')
    styles.write_text(text)
    patch_branding(artemis)
    patch_settings(artemis)
    patch_hosts(artemis)
    patch_game_profiles(artemis)
    patch_launch(artemis)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--artemis", type=pathlib.Path, required=True)
    parser.add_argument("--module", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--from-source-archive", action="store_true",
                        help="Use the extracted complete release source without Git metadata")
    args = parser.parse_args()
    artemis, module = args.artemis.resolve(), args.module.resolve()
    if not args.from_source_archive:
        revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=artemis, text=True).strip()
        if revision != ARTEMIS_REVISION:
            raise ValueError(f"Expected Artemis {ARTEMIS_REVISION}, got {revision}")
        run("git", "submodule", "status", "--recursive", cwd=artemis)
    coordinates = prepare_module(module)
    patch_artemis(artemis, module, coordinates)
    run("bash", "gradlew", ":app:assembleNonRoot_gameRelease", cwd=artemis)
    apks = list((artemis / "app/build/outputs/apk").rglob("*arm64-v8a*release.apk"))
    if len(apks) != 1:
        raise ValueError(f"Expected one signed ARM64 release APK; found {apks}")
    shutil.copyfile(apks[0], args.output.resolve())


if __name__ == "__main__":
    main()
