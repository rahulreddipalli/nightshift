package com.nightshift.gaming;

import android.app.Activity;
import android.content.Intent;
import android.os.Handler;
import android.os.Looper;
import java.util.UUID;
import io.flutter.plugin.common.MethodChannel;

/** Reports one startup outcome from the native activities to the Flutter launcher. */
public final class EchoLaunch {
    private static final String EXTRA = "com.nightshift.echo.LAUNCH_ATTEMPT";
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static String pendingId;
    private static MethodChannel.Result pending;
    private static Activity owner;

    private EchoLaunch() {}

    // EchoActivity's method channel runs on the main thread.
    public static boolean begin(Activity activity, Intent intent, MethodChannel.Result result) {
        if (pending != null) {
            result.error("launch_busy", "A game is already connecting.", null);
            return false;
        }
        pendingId = UUID.randomUUID().toString();
        pending = result;
        owner = activity;
        intent.putExtra(EXTRA, pendingId);
        return true;
    }

    public static boolean isManaged(Activity activity) {
        return activity.getIntent().hasExtra(EXTRA);
    }

    public static void inherit(Activity from, Intent to) {
        String id = from.getIntent().getStringExtra(EXTRA);
        if (id != null) to.putExtra(EXTRA, id);
    }

    public static void report(Activity activity, String outcome, String message) {
        report(activity.getIntent(), outcome, message);
    }

    public static void report(Intent intent, String outcome, String message) {
        String id = intent.getStringExtra(EXTRA);
        if (id == null) return;
        if (Looper.myLooper() == Looper.getMainLooper()) finish(id, outcome, message);
        else MAIN.post(() -> finish(id, outcome, message));
    }

    public static void dispose(Activity activity) {
        if (owner == activity) finish(pendingId, "cancelled", null);
    }

    private static void finish(String id, String outcome, String message) {
        if (pending == null || !id.equals(pendingId)) return;
        MethodChannel.Result result = pending;
        pending = null;
        pendingId = null;
        owner = null;
        if ("failed".equals(outcome)) result.error("launch_failed", message, null);
        else result.success(outcome);
    }
}
