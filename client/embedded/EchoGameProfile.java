package com.limelight.preferences;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import androidx.preference.PreferenceManager;
import com.limelight.EditProfileActivity;
import java.util.HashMap;
import java.util.Map;
import java.util.Set;

public final class EchoGameProfile {
    public static final String EXTRA = "com.nightshift.echo.GAME_PROFILE";

    public static SharedPreferences stored(Context context, String id) {
        if (id == null || !id.matches("[0-9a-f]{64}"))
            throw new IllegalArgumentException("Invalid game profile");
        return context.getSharedPreferences("echo_game_" + id, Context.MODE_PRIVATE);
    }

    public static SharedPreferences editor(Context context, String id) {
        Map<String, Object> values = new HashMap<>(PreferenceManager
            .getDefaultSharedPreferences(context).getAll());
        values.putAll(stored(context, id).getAll());
        return new EditProfileActivity.InMemorySharedPreferences(values);
    }

    public static Map<String, ?> overrides(Context context) {
        if (!(context instanceof Activity)) return java.util.Collections.emptyMap();
        String id = ((Activity) context).getIntent().getStringExtra(EXTRA);
        return id == null ? java.util.Collections.emptyMap() : stored(context, id).getAll();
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
