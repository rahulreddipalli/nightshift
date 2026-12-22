package com.limelight.preferences;

/** A plain-Java routing contract test with no Android runtime dependency. */
public class SettingsPagesTest {
    public static void main(String[] args) {
        check(EchoSettingsPages.ALL.length == 8, "Eight categories");
        for (EchoSettingsPages.Page p : EchoSettingsPages.ALL) {
            String advanced = p.id + "/advanced";
            check(EchoSettingsPages.find(p.id) == p, "Basic route resolves");
            check(EchoSettingsPages.find(advanced) == p, "Advanced route resolves");
            check(p.id.equals(EchoSettingsPages.parent(advanced)), "Advanced backs to basic");
            check(EchoSettingsPages.HUB.equals(EchoSettingsPages.parent(p.id)), "Basic backs to hub");
            check("Advanced settings".equals(EchoSettingsPages.title(advanced)), "Advanced page title");
            check(p.title.equals(EchoSettingsPages.subtitle(advanced)), "Advanced category subtitle");
        }
        check(EchoSettingsPages.find(EchoSettingsPages.HUB) == null, "Hub has no preference category");
        System.out.println("All eight basic -> advanced -> basic -> hub routes passed");
    }

    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }
}
