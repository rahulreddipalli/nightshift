"""Route game overrides through the pinned engine's existing preference overlay."""
import shutil
from pathlib import Path
from host_integration import once


def patch_game_profiles(artemis: Path) -> None:
    java = artemis / "app/src/main/java/com/limelight"

    def patch(path, before, after):
        file = java / path
        file.write_text(once(file.read_text(), before, after))

    patch("EditProfileActivity.java",
          "private static class InMemorySharedPreferences",
          "public static class InMemorySharedPreferences")
    patch("EditProfileActivity.java",
          "private static class InMemoryPreferenceDataStore",
          "public static class InMemoryPreferenceDataStore")
    patch("EditProfileActivity.java",
          "            InMemoryPreferenceDataStore(SharedPreferences prefs)",
          "            public InMemoryPreferenceDataStore(SharedPreferences prefs)")
    patch("profiles/ProfilesManager.java",
          "        SettingsProfile active = getActive();\n        if",
          """        Map<String, ?> echo = com.limelight.preferences.EchoGameProfile.overrides(context);
        if (context instanceof android.app.Activity && ((android.app.Activity) context).getIntent()
                .hasExtra(com.limelight.preferences.EchoGameProfile.EXTRA))
            return new OverlaySharedPreferences(base, new LinkedHashMap<>(echo));
        SettingsProfile active = getActive();
        if""")
    patch("utils/ServerHelper.java",
          "        gameIntent.putExtra(Game.EXTRA_HOST,",
          """        String echoProfile = parent.getIntent().getStringExtra(
            com.limelight.preferences.EchoGameProfile.EXTRA);
        if (echoProfile != null)
            gameIntent.putExtra(com.limelight.preferences.EchoGameProfile.EXTRA, echoProfile);
        String echoResolution = parent.getIntent().getStringExtra(
            com.limelight.preferences.EchoGameProfile.RESOLUTION);
        if (echoResolution != null)
            gameIntent.putExtra(com.limelight.preferences.EchoGameProfile.RESOLUTION, echoResolution);
        gameIntent.putExtra(Game.EXTRA_HOST,""")
    handler = java / "binding/input/ControllerHandler.java"
    code = handler.read_text()
    anchor = "        if (prefConfig.flipFaceButtons) {\n            keyCode = handleFlipFaceButtons(keyCode);\n        }"
    if code.count(anchor) != 2:
        raise ValueError("Expected matching controller down and up paths")
    code = code.replace(anchor, anchor + """
        keyCode = echoButtonMap.getOrDefault(keyCode, keyCode);""")
    code = once(code, "    public boolean handleButtonUp(KeyEvent event) {", """    public void setEchoButtonMap(Map<String, ?> profile) {
        echoButtonMap.clear();
        for (Map.Entry<String, ?> entry : profile.entrySet()) {
            if (entry.getKey().startsWith("echo_button_") && entry.getValue() instanceof Integer) {
                int source = Integer.parseInt(entry.getKey().substring("echo_button_".length()));
                echoButtonMap.put(source, (Integer) entry.getValue());
            }
        }
    }

    private final Map<Integer, Integer> echoButtonMap = new java.util.HashMap<>();

    public boolean handleButtonUp(KeyEvent event) {""")
    handler.write_text(code)
    patch("Game.java",
          "        controllerHandler = new ControllerHandler(this, conn, this, prefConfig);",
          """        controllerHandler = new ControllerHandler(this, conn, this, prefConfig);
        controllerHandler.setEchoButtonMap(
            ProfilesManager.getInstance().getOverlayingSharedPreferences(this).getAll());""")
    shutil.copyfile(Path(__file__).with_name("EchoGameProfile.java"),
                    java / "preferences/EchoGameProfile.java")
