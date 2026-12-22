package com.limelight.preferences;

import androidx.fragment.app.Fragment;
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
    public EchoSettingsBridge(FragmentActivity activity) { this.activity = activity; }
    public void invalidate() { dirty = true; }

    private StreamSettings.SettingsFragment model() {
        if (fragment == null) {
            Fragment restored = activity.getSupportFragmentManager().findFragmentByTag(TAG);
            if (restored instanceof StreamSettings.SettingsFragment)
                fragment = (StreamSettings.SettingsFragment) restored;
        }
        if (dirty || fragment == null || !fragment.isAdded()
                || fragment.getPreferenceScreen() == null) {
            if (fragment != null && fragment.isAdded())
                activity.getSupportFragmentManager().beginTransaction()
                    .remove(fragment).commitNowAllowingStateLoss();
            fragment = new StreamSettings.SettingsFragment(
                PreferenceConfiguration.readPreferences(activity,
                    PreferenceManager.getDefaultSharedPreferences(activity)));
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
            if (merged(key)) continue; // inline custom controls replace these three rows.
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
                row.put("kind", "action");
            }
            out.add(row);
        }
        return out;
    }

    private List<Map<String,Object>> snapshot() {
        StreamSettings.SettingsFragment f = model();
        List<Map<String,Object>> pages = new ArrayList<>();
        for (EchoSettingsPages.Page page : EchoSettingsPages.ALL) {
            List<Map<String,Object>> basic = rows(f, page.basic);
            List<Map<String,Object>> advanced = rows(f, page.advanced);
            if (basic.isEmpty() && advanced.isEmpty()) continue;
            Map<String,Object> data = new HashMap<>();
            data.put("id", page.id);
            data.put("title", page.title);
            data.put("summary", page.summary);
            data.put("basic", basic);
            data.put("advanced", advanced);
            pages.add(data);
        }
        return pages;
    }

    private Preference accessible(StreamSettings.SettingsFragment f, String key) {
        if (key == null) throw new IllegalArgumentException("Missing setting key");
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
        dirty = true;
        f = model();
        ListPreference list = (ListPreference) accessible(f, target);
        String selected = raw;
        if ("list_fps".equals(target)) {
            selected = Float.toString(Float.parseFloat(raw));
            if (list.findIndexOfValue(selected) < 0 && list.findIndexOfValue(raw) >= 0)
                selected = raw;
        }
        select(list, selected);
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

    public boolean handle(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "settingsSnapshot":
                    result.success(snapshot()); return true;
                case "settingsChange":
                    change(call.argument("key"), call.argument("value"));
                    result.success(snapshot()); return true;
                case "settingsAction":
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
            android.util.Log.e("EchoSettings", "Native preferences", ex);
            result.error("settings", ex instanceof IllegalArgumentException ?
                ex.getMessage() : "Unable to load or save streaming settings.", null);
            return true;
        }
    }
}
