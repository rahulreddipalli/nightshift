import tempfile
import unittest
from pathlib import Path
import xml.etree.ElementTree as ET

from branding import BRAND, NAME_ONLY, OVERRIDES, patch_branding


class BrandingTest(unittest.TestCase):
    def test_rewrite_and_locale_fallback(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            res = root / "app/src/main/res"
            (res / "values").mkdir(parents=True)
            (res / "values-fr").mkdir()
            base = res / "values/strings.xml"
            base.write_text("<resources><!-- Upstream Artemis copyright -->" + "".join(
                f'<string name="{name}">Artemis / Apollo</string>'
                if name in OVERRIDES else f'<string name="{name}">Artemis</string>'
                for name in sorted(set(OVERRIDES) | NAME_ONLY)
            ) + '<string name="unrelated">Unchanged</string></resources>', encoding="utf-8")
            local = res / "values-fr/strings.xml"
            local.write_text("""<resources>
                <string name="summary_language_list">Langue pour Artemis</string>
                <string name="summary_software_update">Artemis</string>
                <string name="summary_custom_refresh_rate">Apollo</string>
                <string name="unrelated">Inchangé</string>
                </resources>""", encoding="utf-8")
            patch_branding(root)
            self.assertIn("Upstream Artemis copyright", base.read_text())
            values = {el.attrib["name"]: el.text or "" for el in ET.parse(base).getroot()}
            self.assertFalse(any(BRAND.search(v) for v in values.values()))
            self.assertIn("Nightshift Echo", values["summary_software_update"])
            self.assertEqual(values["email_recipient"], "")
            self.assertIn("host support", values["summary_custom_refresh_rate"])
            translated = {el.attrib["name"]: el.text for el in ET.parse(local).getroot()}
            self.assertEqual(translated["summary_language_list"], "Langue pour Echo")
            self.assertNotIn("summary_software_update", translated)
            self.assertNotIn("summary_custom_refresh_rate", translated)
            self.assertEqual(translated["unrelated"], "Inchangé")


if __name__ == "__main__":
    unittest.main()
