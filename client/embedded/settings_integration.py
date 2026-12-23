"""Patch the native settings presentation and Echo defaults."""
from pathlib import Path
import shutil
import subprocess
import tempfile
from settings_pages import generate_routes

DIR = Path(__file__).resolve().parent


def once(text: str, old: str, new: str) -> str:
    if text.count(old) != 1:
        raise ValueError(f"Upstream settings changed: expected one {old!r}")
    return text.replace(old, new, 1)


def patch_stream_defaults(main: Path) -> None:
    java = main / "java/com/limelight/preferences/PreferenceConfiguration.java"
    xml = main / "res/xml/preferences.xml"
    config, preferences = java.read_text(), xml.read_text()
    for constant, key in (
        ("DEFAULT_USE_VIRTUAL_DISPLAY", "checkbox_use_virtual_display"),
        ("DEFAULT_ENABLE_PIP", "checkbox_enable_pip"),
    ):
        config = once(config, f"{constant} = false;", f"{constant} = true;")
        attr = f'android:key="{key}"'
        start = preferences.rfind("<CheckBoxPreference", 0, preferences.index(attr))
        end = preferences.index("/>", preferences.index(attr)) + 2
        element = preferences[start:end]
        preferences = once(preferences, element, once(element, 'android:defaultValue="false"', 'android:defaultValue="true"'))
    java.write_text(config)
    xml.write_text(preferences)


def patch_settings(artemis: Path) -> None:
    main = artemis / "app/src/main"
    java = main / "java/com/limelight/preferences"
    path = java / "StreamSettings.java"
    text = path.read_text()
    text = once(text, "    private SettingsFragment prefsFragment;", """    private SettingsFragment prefsFragment;
    private String echoPage = EchoSettingsNavigator.HUB;

    String getEchoPage() {
        return echoPage;
    }

    void showEchoPage(String page) {
        echoPage = page;
        updateEchoToolbar();
        if (prefsFragment != null) prefsFragment.showEchoPage(page);
    }

    private void updateEchoToolbar() {
        androidx.appcompat.widget.Toolbar toolbar = findViewById(R.id.echo_settings_toolbar);
        if (toolbar != null) {
            toolbar.setTitle(EchoSettingsNavigator.title(echoPage));
            toolbar.setSubtitle(EchoSettingsNavigator.subtitle(echoPage));
            toolbar.setNavigationContentDescription("Back");
            toolbar.setNavigationOnClickListener(v -> onBackPressed());
        }
    }""")
    text = once(text, """    protected void onCreate(Bundle savedInstanceState) {
//        setTheme(R.style.AppTheme);
        super.onCreate(savedInstanceState);""", """    protected void onCreate(Bundle savedInstanceState) {
        if (savedInstanceState != null)
            echoPage = savedInstanceState.getString("echo.settings.page", EchoSettingsNavigator.HUB);
        super.onCreate(savedInstanceState);""")
    text = once(text, "        setContentView(R.layout.activity_stream_settings);", """        setContentView(R.layout.activity_stream_settings);
        getWindow().setStatusBarColor(android.graphics.Color.rgb(23, 28, 40));
        getWindow().setNavigationBarColor(android.graphics.Color.rgb(13, 16, 24));
        updateEchoToolbar();""")
    text = once(text, "    @Override\n    public void onConfigurationChanged(Configuration newConfig) {", """    @Override
    protected void onSaveInstanceState(@NonNull Bundle outState) {
        outState.putString("echo.settings.page", echoPage);
        super.onSaveInstanceState(outState);
    }

    @Override
    public void onConfigurationChanged(Configuration newConfig) {""")
    text = once(text, "    public void onBackPressed() {\n        finish();", """    public void onBackPressed() {
        if (!EchoSettingsNavigator.HUB.equals(echoPage)) {
            showEchoPage(EchoSettingsNavigator.parent(echoPage));
            return;
        }
        finish();""")
    text = once(text, "        private PreferenceConfiguration prevPrefConfig;", """        private PreferenceConfiguration prevPrefConfig;
        private EchoSettingsNavigator echoNavigator;

        // Android can recreate this fragment after configuration/process changes.
        public SettingsFragment() {}

        void showEchoPage(String route) {
            if (echoNavigator != null) echoNavigator.show(route);
        }""")
    text = once(text, """        public void onCreatePreferences(Bundle bundle, String s) {
            initializePreferences();
        }""", """        public void onCreatePreferences(Bundle bundle, String s) {
            if (prevPrefConfig == null)
                prevPrefConfig = PreferenceConfiguration.readPreferences(requireActivity(), getPrefs());
            initializePreferences();
            // ProfilePreferenceFragment overrides the preference store and view;
            // keep that separate in-memory profile editor untouched.
            if (requireActivity() instanceof StreamSettings) {
                StreamSettings host = (StreamSettings) requireActivity();
                echoNavigator = new EchoSettingsNavigator(host, this, getPreferenceScreen());
                echoNavigator.show(host.getEchoPage());
            }
        }""")
    # The same fragment is a headless model under Echo's FlutterFragmentActivity.
    text = once(text, "AppCompatActivity activity = (AppCompatActivity) requireActivity();",
                "Activity activity = requireActivity();")
    text = once(text, "        protected void reloadSettings() {", """        protected void reloadSettings() {
            if (getActivity() instanceof com.nightshift.gaming.EchoActivity) {
                ((com.nightshift.gaming.EchoActivity)getActivity()).invalidateSettingsModel();
                return;
            }""")
    text = once(text, "if (isNativeRes) {", "if (isNativeRes && !(getActivity() instanceof com.nightshift.gaming.EchoActivity)) {")
    text = once(text, "if (nativeFramerateShown && values[values.length - 1].toString().equals(newValue.toString())) {",
                "if (!(getActivity() instanceof com.nightshift.gaming.EchoActivity) && nativeFramerateShown && values[values.length - 1].toString().equals(newValue.toString())) {")
    text = once(text, "        private void resetBitrateToDefault(SharedPreferences prefs, String res, String fps) {", """        boolean echoNativeWarning(String key, String value) {
            ListPreference p = findPreference(key);
            if (p == null) return false;
            int index = p.findIndexOfValue(value);
            if (PreferenceConfiguration.RESOLUTION_PREF_STRING.equals(key))
                return index >= nativeResolutionStartIndex;
            return PreferenceConfiguration.FPS_PREF_STRING.equals(key)
                && nativeFramerateShown && index >= 0 && index == p.getEntryValues().length - 1;
        }

        private void resetBitrateToDefault(SharedPreferences prefs, String res, String fps) {""")
    # Keep offline logging and Android sharing, but never pre-address Echo
    # diagnostics to an unrelated upstream community account.
    text = once(text, "                        String emailRecipient = context.getString(R.string.email_recipient);\n", "")
    text = once(text, "                            emailIntent.putExtra(Intent.EXTRA_EMAIL, new String[]{emailRecipient});\n", "")
    text = once(text, '"artemistics_logs.txt"', '"nightshift_echo_performance.txt"')
    path.write_text(text)
    shutil.copyfile(DIR / "EchoSettingsNavigator.java", java / "EchoSettingsNavigator.java")
    shutil.copyfile(DIR / "EchoSettingsBridge.java", java / "EchoSettingsBridge.java")
    slider = java / "SeekBarPreference.java"
    source = slider.read_text()
    source = once(source, "    public void showDialog() {", """    public int echoMin() { return minValue; }
    public int echoMax() { return maxValue; }
    public int echoStep() { return stepSize; }
    public int echoDivisor() { return divisor; }
    public String echoSuffix() { return suffix == null ? "" : suffix; }
    public int echoValue() { return shouldPersist() ? getPersistedInt(defaultValue) : currentValue; }
    public boolean echoSetValue(int value) {
        if (!callChangeListener(value)) return false;
        currentValue = value;
        if (shouldPersist()) persistInt(value);
        notifyChanged();
        return true;
    }

    public void showDialog() {""")
    slider.write_text(source)

    xml = main / "res/xml/preferences.xml"
    patch_stream_defaults(main)
    generate_routes(xml, java / "EchoSettingsPages.java")
    # Verify the exact Java routes assembled into the app before Gradle builds.
    with tempfile.TemporaryDirectory() as out:
        subprocess.run(["javac", "-d", out, str(java / "EchoSettingsPages.java"),
                        str(DIR / "SettingsPagesTest.java")], check=True)
        subprocess.run(["java", "-cp", out, "com.limelight.preferences.SettingsPagesTest"], check=True)
    # The software-update control should not recommend installing upstream over Echo.
    preferences = once(xml.read_text(),
                       'url="https://github.com/ClassicOldSong/moonlight-android/releases"',
                       'url="https://github.com/rahulreddipalli/nightshift/releases"')
    preferences = once(preferences, 'url="@string/obtainium_app_url"',
                       'url="https://github.com/rahulreddipalli/nightshift"')
    xml.write_text(preferences)
    shutil.copytree(DIR / "res", main / "res", dirs_exist_ok=True)
