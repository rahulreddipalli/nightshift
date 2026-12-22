"""Validate the settings inventory against the pinned native XML and generate Java routing."""
from __future__ import annotations

from collections import Counter
import json
from pathlib import Path
import xml.etree.ElementTree as ET

DIR = Path(__file__).resolve().parent
A = "{http://schemas.android.com/apk/res/android}"


def validate_pages(xml: Path, pages: list[dict]) -> None:
    root = ET.parse(xml).getroot()
    inventory = Counter(node.get(A + "key") for node in root.iter()
                        if node.tag not in ("PreferenceScreen", "PreferenceCategory") and node.get(A + "key"))
    assigned = Counter(key for page in pages for level in ("basic", "advanced") for key in page[level])
    if inventory != assigned:
        raise ValueError(f"Settings inventory mismatch: unassigned {inventory - assigned}; duplicate/unknown {assigned - inventory}")
    ids = [page["id"] for page in pages]
    if len(ids) != len(set(ids)) or any(not page["basic"] or not page["advanced"] for page in pages):
        raise ValueError("Each unique category must have both basic and advanced pages")
    print(f"Settings routing covers all {sum(inventory.values())} upstream preferences exactly once")


def generate_routes(xml: Path, java: Path) -> None:
    pages = json.loads((DIR / "settings_pages.json").read_text())
    validate_pages(xml, pages)
    quoted = lambda value: json.dumps(value, ensure_ascii=True)
    def array(values):
        return "new String[]{" + ", ".join(quoted(v) for v in values) + "}"
    lines = ["package com.limelight.preferences;", "", "final class EchoSettingsPages {",
             "    static final class Page {",
             "        final String id, title, summary;",
             "        final String[] basic, advanced;",
             "        Page(String id, String title, String summary, String[] basic, String[] advanced) {",
             "            this.id = id; this.title = title; this.summary = summary;",
             "            this.basic = basic; this.advanced = advanced;",
             "        }", "    }", "    static final Page[] ALL = {"]
    for p in pages:
        lines.append("        new Page(" + ", ".join([quoted(p[k]) for k in ("id", "title", "summary")]
                                                      + [array(p[k]) for k in ("basic", "advanced")]) + "),")
    lines += ["""    };
    static final String HUB = "hub";
    static Page find(String route) {
        String id = route.split("/", 2)[0];
        for (Page p : ALL) if (p.id.equals(id)) return p;
        return null;
    }
    static String title(String route) {
        Page p = find(route);
        return p == null ? "Streaming settings" : route.endsWith("/advanced")
            ? "Advanced settings" : p.title;
    }
    static String subtitle(String route) {
        Page p = find(route);
        return p == null ? "Nightshift Echo" : route.endsWith("/advanced") ? p.title : "Streaming settings";
    }
    static String parent(String route) {
        if (route.endsWith("/advanced")) return route.substring(0, route.indexOf('/'));
        return HUB;
    }
    private EchoSettingsPages() {}
}
"""]
    java.write_text("\n".join(lines))
