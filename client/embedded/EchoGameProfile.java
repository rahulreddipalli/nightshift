package com.limelight.preferences;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import androidx.preference.PreferenceManager;
import com.limelight.EditProfileActivity;
import java.util.Collections;
import java.util.HashMap;
import java.util.Map;
import java.util.Set;

public final class EchoGameProfile {
    public static final String EXTRA = "com.nightshift.echo.GAME_PROFILE";

    public static final String RESOLUTION = "com.nightshift.echo.STREAM_RESOLUTION";

    static final String[] VIDEO = {
        "list_resolution", "list_fps", "checkbox_enable_hdr"
    };
    static final String[] STREAMING = {
        "seekbar_bitrate_kbps", "video_format", "frame_pacing"
    };
    static final String[] CONTROLS = {
        "checkbox_show_onscreen_controls", "checkbox_onscreen_style_official",
        "mouse_mode_list", "checkbox_enable_keyboard", "keyboard_axi_list",
        "checkbox_enable_keyboard_square", "checkbox_enable_clear_default_special_button",
        "seekbar_deadzone", "checkbox_multi_controller",
        "seekbar_trackpad_sensitivity_x", "seekbar_trackpad_sensitivity_y"
    };

    private static final Set<String> OVERRIDES = overrideKeys();

    private static Set<String> overrideKeys() {
        Set<String> keys = new java.util.HashSet<>();
        Collections.addAll(keys, VIDEO);
        Collections.addAll(keys, STREAMING);
        Collections.addAll(keys, CONTROLS);
        Collections.addAll(keys, "edit_diy_w_h", "custom_refresh_rate", "edit_diy_bitrate");
        return keys;
    }

    static boolean allowsOverride(String key) {
        return key != null && (OVERRIDES.contains(key) || key.startsWith("echo_button_"));
    }

    private static Map<String, ?> gameValues(Context context, String id) {
        Map<String, Object> values = new HashMap<>(stored(context, id).getAll());
        // Retain older saved preferences on disk while taking global values for retired overrides.
        values.keySet().removeIf(key -> !allowsOverride(key));
        return values;
    }

    public static SharedPreferences stored(Context context, String id) {
        if (id == null || !id.matches("[0-9a-f]{64}"))
            throw new IllegalArgumentException("Invalid game profile");
        return context.getSharedPreferences("echo_game_" + id, Context.MODE_PRIVATE);
    }

    public static SharedPreferences editor(Context context, String id) {
        Map<String, Object> values = new HashMap<>(PreferenceManager
            .getDefaultSharedPreferences(context).getAll());
        values.putAll(gameValues(context, id));
        return new EditProfileActivity.InMemorySharedPreferences(values);
    }

    public static Map<String, ?> overrides(Context context) {
        if (!(context instanceof Activity)) return Collections.emptyMap();
        String id = ((Activity) context).getIntent().getStringExtra(EXTRA);
        if (id == null) return Collections.emptyMap();
        Map<String, Object> values = new HashMap<>(gameValues(context, id));
        String resolution = ((Activity) context).getIntent().getStringExtra(RESOLUTION);
        if (resolution != null) values.put("list_resolution", resolution);
        return values;
    }

    @SuppressWarnings("unchecked")
    static void put(SharedPreferences.Editor editor, String key, Object value) {
        if (value instanceof String) editor.putString(key, (String) value);
        else if (value instanceof Boolean) editor.putBoolean(key, (Boolean) value);
        else if (value instanceof Integer) editor.putInt(key, (Integer) value);
        else if (value instanceof Float) editor.putFloat(key, (Float) value);
        else if (value instanceof Long) editor.putLong(key, (Long) value);
        else if (value instanceof Set) editor.putStringSet(key, (Set<String>) value);
        else if (value == null) editor.remove(key);
        else throw new IllegalArgumentException("Unsupported setting type");
    }
}
