package com.limelight.preferences;

import android.content.SharedPreferences;
import android.net.ConnectivityManager;
import android.os.Bundle;
import androidx.fragment.app.Fragment;
import com.limelight.EditProfileActivity;
import java.util.Collections;
import java.util.Objects;
import androidx.fragment.app.FragmentActivity;
import androidx.preference.EditTextPreference;
import androidx.preference.ListPreference;
import androidx.preference.Preference;
import androidx.preference.PreferenceManager;
import androidx.preference.TwoStatePreference;

import com.limelight.R;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/** Uses the original preference tree as a model; Flutter owns the visible UI.
 * No second settings store, and no Android settings activity is launched. */
public final class EchoSettingsBridge {
    private static final String TAG = "nightshift.settings.model";
    private final FragmentActivity activity;
    private StreamSettings.SettingsFragment fragment;
    private boolean dirty;
    private String profile;
    private static final String[] BUTTON_LABELS = {
        "A", "B", "X", "Y", "Left bumper", "Right bumper", "Left stick", "Right stick"
    };
    private static final int[] BUTTON_CODES = {96, 97, 99, 100, 102, 103, 106, 107};

    public static final class ProfileFragment extends StreamSettings.SettingsFragment {
        private SharedPreferences prefs;

        @Override public void onCreatePreferences(Bundle state, String root) {
            prefs = EchoGameProfile.editor(requireActivity(), requireArguments().getString("profile"));
            getPreferenceManager().setPreferenceDataStore(
                new EditProfileActivity.ProfilePreferenceFragment.InMemoryPreferenceDataStore(prefs));
            super.onCreatePreferences(state, root);
        }

        @Override protected SharedPreferences getPrefs() { return prefs; }
        @Override protected void reloadSettings() { }
    }

    private void scope(String id) {
        if (id != null) EchoGameProfile.stored(activity, id);
        if (!Objects.equals(profile, id)) {
            profile = id;
            dirty = true;
        }
    }
    public EchoSettingsBridge(FragmentActivity activity) { this.activity = activity; }
    public void invalidate() { dirty = true; }

    private StreamSettings.SettingsFragment model() {
        if (fragment == null) {
            Fragment restored = activity.getSupportFragmentManager().findFragmentByTag(TAG);
            if (restored instanceof StreamSettings.SettingsFragment)
                fragment = (StreamSettings.SettingsFragment) restored;
            if (fragment instanceof ProfileFragment) dirty = true;
        }
        if (dirty || fragment == null || !fragment.isAdded()
                || fragment.getPreferenceScreen() == null) {
            if (fragment != null && fragment.isAdded())
                activity.getSupportFragmentManager().beginTransaction()
                    .remove(fragment).commitNowAllowingStateLoss();
            if (profile == null) {
                fragment = new StreamSettings.SettingsFragment(
                    PreferenceConfiguration.readPreferences(activity,
                        PreferenceManager.getDefaultSharedPreferences(activity)));
            } else {
                fragment = new ProfileFragment();
                Bundle args = new Bundle();
                args.putString("profile", profile);
                fragment.setArguments(args);
            }
            // A headless Fragment has no container. The original PreferenceScreen
            // initializes the same defaults, dependencies and change callbacks.
            activity.getSupportFragmentManager().beginTransaction()
                .add(fragment, TAG).commitNowAllowingStateLoss();
            dirty = false;
        }
        return fragment;
    }

    private static String str(CharSequence s) { return s == null ? "" : s.toString(); }
    private static boolean merged(String key) {
        return "edit_diy_bitrate".equals(key) || "edit_diy_w_h".equals(key)
            || "custom_refresh_rate".equals(key);
    }
    private static boolean bitrate(String key) {
        return "seekbar_bitrate_kbps".equals(key) || "seekbar_metered_bitrate_kbps".equals(key);
    }
    private static String customKey(String key) {
        if ("list_resolution".equals(key)) return "edit_diy_w_h";
        if ("list_fps".equals(key)) return "custom_refresh_rate";
        return null;
    }
    private List<Map<String,Object>> rows(StreamSettings.SettingsFragment f, String[] keys) {
        List<Map<String,Object>> out = new ArrayList<>();
        for (String key : keys) {
            if (merged(key) || (profile != null && !EchoGameProfile.allowsOverride(key))) continue;
            Preference p = f.findPreference(key);
            if (p == null || !p.isVisible()) continue;
            Map<String,Object> row = new HashMap<>();
            row.put("key", key);
            row.put("title", str(p.getTitle()));
            row.put("summary", str(p.getSummary()));
            row.put("enabled", p.isEnabled());
            if (p instanceof SeekBarPreference) {
                SeekBarPreference slider = (SeekBarPreference) p;
                row.put("kind", "slider");
                row.put("value", slider.echoValue());
                row.put("min", slider.echoMin());
                row.put("max", slider.echoMax());
                row.put("step", slider.echoStep());
                row.put("divisor", slider.echoDivisor());
                row.put("suffix", slider.echoSuffix());
                row.put("manualMax", bitrate(key) ? 9999000 : slider.echoMax());
            } else if (p instanceof ListPreference) {
                ListPreference list = (ListPreference) p;
                row.put("kind", "choice");
                row.put("value", list.getValue());
                if ("list_resolution".equals(key))
                    row.put("configured", PreferenceManager.getDefaultSharedPreferences(activity).contains(key));
                List<Map<String,Object>> options = new ArrayList<>();
                CharSequence[] labels = list.getEntries(), values = list.getEntryValues();
                if (labels != null && values != null) {
                    for (int i = 0; i < Math.min(labels.length, values.length); i++) {
                        Map<String,Object> option = new HashMap<>();
                        option.put("label", str(labels[i]));
                        option.put("value", str(values[i]));
                        option.put("warning", f.echoNativeWarning(key, str(values[i])));
                        options.add(option);
                    }
                }
                row.put("options", options);
                String custom = customKey(key);
                if (custom != null && f.findPreference(custom) != null) {
                    row.put("customKey", custom);
                    row.put("customValue", f.getPrefs().getString(custom, ""));
                    row.put("warning", activity.getString(R.string.text_native_res_dialog));
                }
            } else if (p instanceof TwoStatePreference) {
                row.put("kind", "toggle");
                row.put("value", ((TwoStatePreference)p).isChecked());
            } else if (p instanceof EditTextPreference) {
                row.put("kind", "text");
                row.put("value", ((EditTextPreference)p).getText());
            } else {
                if (profile != null) continue;
                row.put("kind", "action");
            }
            if (profile != null) {
                SharedPreferences overrides = EchoGameProfile.stored(activity, profile);
                row.put("overridden", overrides.contains(key) ||
                    (customKey(key) != null && overrides.contains(customKey(key))));
            }
            out.add(row);
        }
        return out;
    }

    private Map<String,Object> page(String id, String title, String summary,
                                    List<Map<String,Object>> basic, List<Map<String,Object>> advanced) {
        Map<String,Object> data = new HashMap<>();
        data.put("id", id);
        data.put("title", title);
        data.put("summary", summary);
        data.put("basic", basic);
        data.put("advanced", advanced);
        return data;
    }

    private List<Map<String,Object>> snapshot() {
        StreamSettings.SettingsFragment f = model();
        List<Map<String,Object>> pages = new ArrayList<>();
        if (profile != null) {
            pages.add(page("video", "Video", "Resolution, frame rate and HDR",
                rows(f, EchoGameProfile.VIDEO), Collections.emptyList()));
            pages.add(page("performance", "Streaming", "Bitrate, codec and frame pacing",
                rows(f, EchoGameProfile.STREAMING), Collections.emptyList()));
            List<Map<String,Object>> controls = rows(f, EchoGameProfile.CONTROLS);
            appendMappings(controls);
            pages.add(page("controller", "Controls", "Controller, touch, mouse and keyboard",
                controls, Collections.emptyList()));
            return pages;
        }
        for (EchoSettingsPages.Page page : EchoSettingsPages.ALL) {
            List<Map<String,Object>> basic = rows(f, page.basic);
            List<Map<String,Object>> advanced = rows(f, page.advanced);
            if ("controller".equals(page.id)) appendMappings(advanced);
            if (basic.isEmpty() && advanced.isEmpty()) continue;
            pages.add(page(page.id, page.title, page.summary, basic, advanced));
        }
        return pages;
    }

    private SharedPreferences mappingStore() {
        return profile == null ? PreferenceManager.getDefaultSharedPreferences(activity)
                               : EchoGameProfile.stored(activity, profile);
    }

    private int mapped(SharedPreferences prefs, int source) {
        SharedPreferences defaults = PreferenceManager.getDefaultSharedPreferences(activity);
        return prefs.getInt("echo_button_" + source, defaults.getInt("echo_button_" + source, source));
    }

    private void appendMappings(List<Map<String,Object>> rows) {
        for (int i = 0; i < BUTTON_CODES.length; i++) {
            int source = BUTTON_CODES[i];
            String key = "echo_button_" + source;
            List<Map<String,Object>> choices = new ArrayList<>();
            for (int j = 0; j < BUTTON_CODES.length; j++)
                choices.add(new HashMap<>(Map.of("label", BUTTON_LABELS[j],
                                                "value", Integer.toString(BUTTON_CODES[j]))));
            Map<String,Object> row = new HashMap<>(Map.of(
                "key", key, "title", BUTTON_LABELS[i] + " button mapping", "kind", "choice",
                "value", Integer.toString(mapped(mappingStore(), source)), "options", choices));
            if (profile != null) row.put("overridden", mappingStore().contains(key));
            rows.add(row);
        }
    }

    private void mapButton(String key, Object value) {
        int source = Integer.parseInt(key.substring("echo_button_".length()));
        int target = Integer.parseInt(String.valueOf(value));
        if (java.util.Arrays.stream(BUTTON_CODES).noneMatch(code -> code == source) ||
            java.util.Arrays.stream(BUTTON_CODES).noneMatch(code -> code == target))
            throw new IllegalArgumentException("Invalid controller button");
        SharedPreferences prefs = mappingStore();
        SharedPreferences.Editor edit = prefs.edit();
        int oldTarget = mapped(prefs, source);
        for (int code : BUTTON_CODES) {
            int mappedCode = mapped(prefs, code);
            if (code == source) mappedCode = target;
            else if (mappedCode == target) mappedCode = oldTarget;
            edit.putInt("echo_button_" + code, mappedCode);
        }
        if (!edit.commit()) throw new IllegalStateException("Could not save button mapping");
    }

    private void changeProfile(String key, Object value) {
        Map<String, ?> before = model().getPrefs().getAll();
        change(key, value);
        Map<String, ?> after = model().getPrefs().getAll();
        SharedPreferences.Editor edit = EchoGameProfile.stored(activity, profile).edit();
        for (Map.Entry<String, ?> entry : after.entrySet()) {
            String changedKey = entry.getKey();
            if (EchoGameProfile.allowsOverride(changedKey) &&
                (changedKey.equals(key) || !Objects.equals(before.get(changedKey), entry.getValue())))
                EchoGameProfile.put(edit, changedKey, entry.getValue());
        }
        for (String removed : before.keySet()) {
            if (!after.containsKey(removed)) edit.remove(removed);
        }
        if (!edit.commit()) throw new IllegalStateException("Could not save game profile");
        dirty = true;
    }

    private Preference accessible(StreamSettings.SettingsFragment f, String key) {
        if (key == null) throw new IllegalArgumentException("Missing setting key");
        if (profile != null && !EchoGameProfile.allowsOverride(key))
            throw new IllegalArgumentException("This setting is managed in global Settings.");
        boolean known = false;
        for (EchoSettingsPages.Page page : EchoSettingsPages.ALL) {
            for (String k : page.basic) if (key.equals(k)) known = true;
            for (String k : page.advanced) if (key.equals(k)) known = true;
        }
        Preference p = known ? f.findPreference(key) : null;
        if (p == null || !p.isVisible() || !p.isEnabled())
            throw new IllegalArgumentException("This setting is unavailable on this device.");
        return p;
    }

    private static void approve(Preference p, Object value) {
        Preference.OnPreferenceChangeListener listener = p.getOnPreferenceChangeListener();
        if (listener != null && !listener.onPreferenceChange(p, value))
            throw new IllegalArgumentException("The streaming engine rejected this value.");
    }

    private void select(ListPreference p, String value) {
        if (value == null || p.findIndexOfValue(value) < 0)
            throw new IllegalArgumentException("This option is unavailable.");
        if (!value.equals(p.getValue())) {
            approve(p, value);
            p.setValue(value);
        }
    }

    private void custom(String key, Object input) {
        StreamSettings.SettingsFragment f = model();
        String raw = String.valueOf(input).trim();
        Preference p = accessible(f, key);
        if (!(p instanceof EditTextPreference))
            throw new IllegalArgumentException("Custom setting is unavailable.");
        String target;
        if ("edit_diy_w_h".equals(key)) {
            String[] parts = raw.toLowerCase(java.util.Locale.ROOT).replace('×','x').split("x");
            if (parts.length != 2) throw new IllegalArgumentException("Enter width × height.");
            int w = Integer.parseInt(parts[0].trim()), h = Integer.parseInt(parts[1].trim());
            if (w < 1 || h < 1 || w > 16384 || h > 16384)
                throw new IllegalArgumentException("Enter a resolution between 1 and 16384 pixels per side.");
            raw = w + "x" + h;
            target = "list_resolution";
        } else if ("custom_refresh_rate".equals(key)) {
            double fps = Double.parseDouble(raw);
            if (!Double.isFinite(fps) || fps <= 0 || fps > 1000)
                throw new IllegalArgumentException("Enter a refresh rate from 0 to 1000 Hz.");
            raw = String.format(java.util.Locale.ROOT, "%.3f", fps).replaceAll("0+$", "").replaceAll("\\.$", "");
            if (Double.parseDouble(raw) <= 0) throw new IllegalArgumentException("Enter a positive refresh rate.");
            target = "list_fps";
        } else throw new IllegalArgumentException("Unknown custom setting.");
        // Run the original custom validation/storage callback. It marks the
        // embedded model dirty so its dynamic resolution/FPS list is rebuilt.
        approve(p, raw);
        // The original FPS callback formats with the device locale; store a
        // locale-independent value for its parser, as the engine expects.
        ((EditTextPreference)p).setText(raw);
        f.getPrefs().edit().putString(key, raw).apply();
        if (profile == null) {
            dirty = true;
            f = model();
        }
        ListPreference list = (ListPreference) accessible(f, target);
        String selected = raw;
        if ("list_fps".equals(target)) {
            selected = Float.toString(Float.parseFloat(raw));
            if (list.findIndexOfValue(selected) < 0 && list.findIndexOfValue(raw) >= 0)
                selected = raw;
        }
        if (profile != null && list.findIndexOfValue(selected) < 0) {
            // The profile stores a custom dimension/FPS alongside its selected value.
            // Rebuilding the preference tree after saving restores its dynamic entry.
            f.getPrefs().edit().putString(target, selected).apply();
        } else select(list, selected);
    }

    private void change(String key, Object value) {
        if ("edit_diy_w_h".equals(key) || "custom_refresh_rate".equals(key)) {
            custom(key, value);
            return;
        }
        if (merged(key)) throw new IllegalArgumentException("Use the inline control.");
        Preference p = accessible(model(), key);
        if (p instanceof SeekBarPreference && value instanceof Number) {
            SeekBarPreference slider = (SeekBarPreference)p;
            double d = ((Number)value).doubleValue();
            int max = bitrate(key) ? 9999000 : slider.echoMax();
            if (!Double.isFinite(d) || d != Math.rint(d) || d < slider.echoMin() || d > max)
                throw new IllegalArgumentException("Value is outside the supported range.");
            if (!slider.echoSetValue((int)d))
                throw new IllegalArgumentException("The streaming engine rejected this value.");
        } else if (p instanceof ListPreference && value instanceof String) {
            select((ListPreference)p, (String)value);
        } else if (p instanceof TwoStatePreference && value instanceof Boolean) {
            approve(p, value);
            ((TwoStatePreference)p).setChecked((Boolean)value);
        } else if (p instanceof EditTextPreference && value instanceof String) {
            approve(p, value);
            ((EditTextPreference)p).setText((String)value);
        } else throw new IllegalArgumentException("Invalid setting value.");
    }

    public String validateLaunchResolution(String id, int width, int height) {
        if (width < 2 || height < 2 || width > 5120 || height > 2400
                || (width & 1) != 0 || (height & 1) != 0)
            throw new IllegalArgumentException("Select a supported stream resolution.");
        if (!supportsResolution(decoderLimits(id), width, height))
            throw new IllegalArgumentException("The selected codec or device cannot decode "
                + width + " × " + height + ". Choose a lower resolution or another codec.");
        return width + "x" + height;
    }

    private List<Map.Entry<String, android.media.MediaCodecInfo.VideoCapabilities>> decoderLimits(String id) {
        SharedPreferences prefs = id == null
            ? PreferenceManager.getDefaultSharedPreferences(activity)
            : EchoGameProfile.editor(activity, id);
        PreferenceConfiguration quality = PreferenceConfiguration.readPreferences(activity, prefs);
        String mime;
        switch (quality.videoFormat) {
            case FORCE_H264: mime = "video/avc"; break;
            case FORCE_HEVC: mime = "video/hevc"; break;
            case FORCE_AV1: mime = "video/av01"; break;
            default: mime = null;
        }
        List<Map.Entry<String, android.media.MediaCodecInfo.VideoCapabilities>> limits = new ArrayList<>();
        for (android.media.MediaCodecInfo codec : new android.media.MediaCodecList(
                android.media.MediaCodecList.REGULAR_CODECS).getCodecInfos()) {
            if (codec.isEncoder() || (android.os.Build.VERSION.SDK_INT >= 29
                    && !codec.isHardwareAccelerated())) continue;
            for (String type : codec.getSupportedTypes()) {
                if (mime != null ? !mime.equals(type)
                        : !type.equals("video/avc") && !type.equals("video/hevc") && !type.equals("video/av01"))
                    continue;
                android.media.MediaCodecInfo.VideoCapabilities caps =
                    codec.getCapabilitiesForType(type).getVideoCapabilities();
                if (caps != null) limits.add(new java.util.AbstractMap.SimpleImmutableEntry<>(type, caps));
            }
        }
        return limits;
    }

    private boolean supportsResolution(List<Map.Entry<String, android.media.MediaCodecInfo.VideoCapabilities>> limits,
                                       int width, int height) {
        for (Map.Entry<String, android.media.MediaCodecInfo.VideoCapabilities> limit : limits) {
            if (width > 4096 && "video/avc".equals(limit.getKey())) continue;
            if (limit.getValue().isSizeSupported(width, height)) return true;
        }
        return false;
    }

    private List<Integer> fitResolution(String profile, int width, int height, int x, int y) {
        if (!(x == 16 && y == 9 || x == 8 && y == 5 ||
              x == 64 && y == 27 || x == 4 && y == 3) ||
              width <= 0 || height <= 0 || width > 5120 || height > 2400)
            throw new IllegalArgumentException("Invalid display resolution.");
        List<Map.Entry<String, android.media.MediaCodecInfo.VideoCapabilities>> limits = decoderLimits(profile);
        for (int step = Math.min(width / (2 * x), height / (2 * y)); step > 0; step--) {
            int candidateWidth = step * 2 * x;
            int candidateHeight = step * 2 * y;
            if (supportsResolution(limits, candidateWidth, candidateHeight))
                return java.util.Arrays.asList(candidateWidth, candidateHeight);
        }
        throw new IllegalArgumentException("No compatible resolution for this codec and display.");
    }

    public boolean handle(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "settingsFitResolution":
                    result.success(fitResolution(call.argument("profile"), call.argument("width"),
                        call.argument("height"), call.argument("x"), call.argument("y")));
                    return true;
                case "settingsLaunchQuality":
                    SharedPreferences launchPrefs = EchoGameProfile.editor(activity, call.argument("profile"));
                    PreferenceConfiguration quality = PreferenceConfiguration.readPreferences(activity, launchPrefs);
                    Map<String, Object> launchQuality = new HashMap<>();
                    launchQuality.put("resolutionOverridden",
                        EchoGameProfile.stored(activity, call.argument("profile")).contains("list_resolution"));
                    launchQuality.put("resolutionConfigured",
                        PreferenceManager.getDefaultSharedPreferences(activity).contains("list_resolution"));
                    launchQuality.put("width", quality.width);
                    launchQuality.put("height", quality.height);
                    launchQuality.put("fps", (double) quality.fps);
                    String encoding = "Auto";
                    switch (quality.videoFormat) {
                        case FORCE_AV1: encoding = "AV1"; break;
                        case FORCE_HEVC: encoding = "HEVC"; break;
                        case FORCE_H264: encoding = "H.264"; break;
                        default: break;
                    }
                    launchQuality.put("encoding", encoding);
                    launchQuality.put("hdr", quality.enableHdr);
                    ConnectivityManager network = activity.getSystemService(ConnectivityManager.class);
                    boolean metered = network != null && network.isActiveNetworkMetered();
                    launchQuality.put("bitrate", metered ? quality.meteredBitrate : quality.bitrate);
                    result.success(launchQuality); return true;
                case "settingsSnapshot":
                    scope(call.argument("profile"));
                    result.success(snapshot()); return true;
                case "settingsChange":
                    scope(call.argument("profile"));
                    String key = call.argument("key");
                    if (key != null && key.startsWith("echo_button_"))
                        mapButton(key, call.argument("value"));
                    else if (profile != null) changeProfile(key, call.argument("value"));
                    else change(key, call.argument("value"));
                    result.success(snapshot()); return true;
                case "settingsResetProfile":
                    scope(call.argument("profile"));
                    if (!EchoGameProfile.stored(activity, profile).edit().clear().commit())
                        throw new IllegalStateException("Could not reset game profile");
                    dirty = true;
                    result.success(snapshot()); return true;
                case "settingsAction":
                    scope(null);
                    Preference p = accessible(model(), call.argument("key"));
                    if (p instanceof SeekBarPreference || p instanceof ListPreference
                            || p instanceof TwoStatePreference || p instanceof EditTextPreference)
                        throw new IllegalArgumentException("Use the inline control.");
                    // Original file pickers, confirmation dialogs, help links, etc.
                    p.performClick();
                    result.success(snapshot()); return true;
                default: return false;
            }
        } catch (Exception ex) {
            dirty = true;
            android.util.Log.e("EchoSettings", "Native preferences", ex);
            result.error("settings", ex instanceof IllegalArgumentException ?
                ex.getMessage() : "Unable to load or save streaming settings.", null);
            return true;
        }
    }
}
