package com.limelight.preferences;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import androidx.preference.PreferenceManager;
import com.limelight.EditProfileActivity;
import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

public final class EchoGameProfile {
    public static final String EXTRA = "com.nightshift.echo.GAME_PROFILE";

    private static final Set<String> GLOBAL_ONLY = new HashSet<>(Arrays.asList(
        "list_languages",
        "checkbox_small_icon_mode",
        "checkbox_usb_driver",
        "checkbox_usb_bind_all",
        "seekbar_metered_bitrate_kbps",
        "checkbox_resume_without_confirm",
        "checkbox_enable_quit_dialog",
        "checkbox_enable_post_stream_toast",
        "checkbox_smart_clipboard_sync_toast",
        "checkbox_hide_clipboard_content"
    ));

    static boolean allowsOverride(String key) {
        return !GLOBAL_ONLY.contains(key);
    }

    private static Map<String, ?> gameValues(Context context, String id) {
        Map<String, Object> values = new HashMap<>(stored(context, id).getAll());
        // Older Echo previews saved these keys in game profiles. The global
        // settings now take precedence in both the editor and live streams.
        values.keySet().removeAll(GLOBAL_ONLY);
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
        if (!(context instanceof Activity)) return java.util.Collections.emptyMap();
        String id = ((Activity) context).getIntent().getStringExtra(EXTRA);
        return id == null ? java.util.Collections.emptyMap() : gameValues(context, id);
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
