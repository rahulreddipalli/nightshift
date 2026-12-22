"""Rebrand presentation resources of the pinned streaming engine, not its protocol.

Keep XML formatting, Android string escapes, resource identifiers, copyright
notices, and third-party endpoints intact. Changed descriptions fall back to the
new English version until their translations can be reviewed. Simple name-only
translations can retain their original wording.
"""
from pathlib import Path
import re
from xml.sax.saxutils import escape

BRAND = re.compile(r"\b(?:Artemis|Apollo|Moonlight)\b", re.IGNORECASE)
STRING = re.compile(
    r"<!--.*?-->|(?P<open><string\b[^>]*\bname\s*=\s*['\"](?P<name>[\w.]+)['\"][^>]*>)"
    r"(?P<body>.*?)</string\s*>", re.DOTALL
)
# Third-party names/addresses are deliberately retained wherever needed for
# attribution or a functioning, explicitly user-initiated upstream integration.
EXTERNAL = set()  # reserved for future explicitly attributed external resource strings

OVERRIDES = {
    "nettest_text_waiting": "Echo is testing your network connection for blocked streaming ports.\\n\\nThis may take a few seconds…",
    "nettest_text_success": r"Your network does not appear to be blocking streaming. If you still have trouble connecting, check your PC\'s firewall and host network settings.",
    "nettest_text_inconclusive": "The network test could not reach the connection testing servers. Check your Internet connection or try again later.",
    "nettest_text_failure": "Your device’s network appears to be blocking streaming. Internet streaming may not work on this network.\\n\\nThe following network ports were blocked:\\n",
    "nettest_text_blocked": "Your device’s current network is blocking streaming. Internet streaming may not work on this network.",
    "pair_pairing_help": "Open the host PC’s streaming server interface and enter the PIN.",
    "pair_otp_pairing_help": "One-time-password pairing requires host support. If it is unavailable, enter the PIN manually in the host web interface.",
    "searching_pc": "Searching for host PCs on your local network…\\n\\nMake sure your PC is awake and a compatible streaming server is running.",
    "summary_resolution_scale_factor": "Scales the requested virtual display resolution on the host without changing stream resolution.\\nFor example, 120% changes 2000×1000 to 2400×1200.\\nHigher scale factors can improve image quality in some games. Requires host-side virtual display scaling support.",
    "summary_custom_refresh_rate": "Enter a refresh rate manually. Requires host support for custom virtual display refresh rates.",
    "summary_smart_clipboard_sync": "Uploads clipboard content to the host when a stream starts or resumes and downloads it when the stream loses focus. Requires host-side clipboard sync support.",
    "summary_checkbox_use_virtual_display": "Use a virtual display by default, automatically matching client resolution and frame rate when supported. Requires a compatible host with virtual display support.",
    "game_dialog_message_server_cmd_empty": "Make sure your streaming host supports server commands and has granted this client Server Command permission.",
    "vdisplay_not_supported": "Virtual displays are not supported by this host. Use a compatible server with virtual display support.",
    "clipboard_sync_unsupported": "This host does not support clipboard sync. Check its streaming server version and permissions.",
    "message_export_sunshine_launcher_file": "The Sunshine launcher export format is experimental. Export again if you change the app name or image.",
    "summary_privacy_policy": "View the upstream engine’s privacy information.",
    "summary_performance_link": "View performance reports from the upstream streaming community. These are not managed by Nightshift.",
    "summary_special_key_help": "Read the upstream guide to configuring custom special keys.",
    "summary_share_performance_logs": "Share a local performance report with a recipient or app of your choice.",
    "email_prefix_message": "Nightshift Echo performance report. Review the attached log before sharing.",
    "email_recipient": "",
    "email_subject": "Nightshift Echo - Performance Log",
    "email_chooser_title": "Share performance report…",
    "toast_no_email_clients": "No compatible sharing apps installed.",
    "summary_software_update": "Check GitHub Releases for the latest standalone Nightshift Echo APK.",
    "title_follow_update": "Follow Nightshift",
    "summary_follow_update": "Watch the Nightshift GitHub repository for release notifications.",
    "accessibility_description_text": "Use this service to forward physical-keyboard shortcuts that Android otherwise intercepts to your streaming host. Enable it only if you need this functionality.",
}

NAME_ONLY = {
    "message_decoding_error", "summary_checkbox_usb_bind_all",
    "summary_language_list", "keyboard_service_label", "summary_device_rumble"
}


def name_only(text: str) -> str:
    return re.sub(r"\bArtemis\b", "Echo", text, flags=re.IGNORECASE)


def patch_branding(artemis: Path) -> None:
    root = artemis / "app/src/main/res"
    primary = root / "values/strings.xml"
    original = primary.read_text(encoding="utf-8")
    names = {m.group("name") for m in STRING.finditer(original) if m.group("name")}
    missing = (set(OVERRIDES) | NAME_ONLY) - names
    if missing:
        raise ValueError(f"Pinned engine string resources changed: {sorted(missing)}")

    def replace_default(match: re.Match) -> str:
        key, body = match.group("name"), match.group("body")
        if not key:
            return match.group()
        if key in OVERRIDES:
            return match.group("open") + escape(OVERRIDES[key]) + "</string>"
        if key in NAME_ONLY:
            return match.group("open") + name_only(body) + "</string>"
        if key in EXTERNAL:
            return match.group()
        # Do not quietly misbrand unknown links, credits, or compatibility claims.
        if BRAND.search(body):
            raise ValueError(f"Review inherited presentation resource: {key}")
        return match.group()

    primary.write_text(STRING.sub(replace_default, original), encoding="utf-8")
    for locale in sorted(root.glob("values-*")):
        for path in locale.glob("*.xml"):
            text = path.read_text(encoding="utf-8")

            def replace_locale(match: re.Match) -> str:
                key, body = match.group("name"), match.group("body")
                if not key:
                    return match.group()
                if key in OVERRIDES:
                    return ""  # fall back to corrected English semantics
                if key in NAME_ONLY:
                    if re.search(r"\bArtemis\b", body, re.IGNORECASE):
                        updated = name_only(body)
                        if not BRAND.search(updated):
                            return match.group("open") + updated + "</string>"
                    return ""  # do not retain untranslated brand aliases
                if key in EXTERNAL:
                    return match.group()
                if BRAND.search(body) and key in names:
                    return ""  # use verified default text, not stale translated branding
                return match.group()

            updated = STRING.sub(replace_locale, text)
            if updated != text:
                path.write_text(updated, encoding="utf-8")
    print("Echo presentation resources rebranded; upstream endpoints and notices retained.")
