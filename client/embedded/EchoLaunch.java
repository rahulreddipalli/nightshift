package com.nightshift.gaming;

import android.app.Activity;
import android.app.ActivityManager;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Build;
import android.view.View;
import android.view.ViewGroup;
import android.graphics.Color;
import android.graphics.drawable.ColorDrawable;
import androidx.core.view.OneShotPreDrawListener;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import android.view.animation.AccelerateDecelerateInterpolator;
import android.widget.ImageView;
import java.io.File;
import java.io.IOException;
import android.os.Handler;
import android.os.Looper;
import java.lang.ref.WeakReference;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import com.limelight.Game;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodChannel;

/** Reports one startup outcome from the native activities to the Flutter launcher. */
public final class EchoLaunch {
    private static final String EXTRA = "com.nightshift.echo.LAUNCH_ATTEMPT";
    private static final String ARTWORK = "com.nightshift.echo.LAUNCH_ARTWORK";
    private static final String CINEMATIC = "com.nightshift.echo.CINEMATIC_LAUNCH";
    private static final String REDUCED_MOTION = "com.nightshift.echo.REDUCED_MOTION";
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static String pendingId;
    private static MethodChannel.Result pending;
    private static Activity owner;

    private static final Set<EventChannel.EventSink> PLAYBACK_LISTENERS = new HashSet<>();
    private static WeakReference<Activity> player = new WeakReference<>(null);

    private static Map<String, Object> playbackState() {
        Activity active = player.get();
        if (active == null || active.isFinishing() || active.isDestroyed()) return null;
        Intent session = active.getIntent();
        String host = session.getStringExtra(Game.EXTRA_PC_UUID);
        int id = session.getIntExtra(Game.EXTRA_APP_ID, 0);
        String uuid = session.getStringExtra(Game.EXTRA_APP_UUID);
        if (host == null || (id <= 0 && (uuid == null || uuid.isEmpty()))) return null;
        Map<String, Object> result = new HashMap<>();
        result.put("hostUuid", host);
        result.put("appId", id);
        result.put("appUuid", uuid);
        return result;
    }

    static void addPlaybackListener(EventChannel.EventSink listener) {
        PLAYBACK_LISTENERS.add(listener);
        listener.success(playbackState());
    }

    static void removePlaybackListener(EventChannel.EventSink listener) {
        PLAYBACK_LISTENERS.remove(listener);
    }

    private static void publishPlaybackState() {
        Map<String, Object> state = playbackState();
        for (EventChannel.EventSink listener : PLAYBACK_LISTENERS) listener.success(state);
    }

    public static void playbackStarted(Activity activity) {
        if (!isManaged(activity)) return;
        MAIN.post(() -> {
            if (activity.isFinishing() || activity.isDestroyed()) return;
            player = new WeakReference<>(activity);
            publishPlaybackState();
        });
    }

    public static void playbackEnded(Activity activity) {
        MAIN.post(() -> {
            if (player.get() == activity) {
                player.clear();
                publishPlaybackState();
            }
        });
    }

    static boolean resume(Activity caller, String host, Integer id, String uuid) {
        Activity active = player.get();
        Map<String, Object> session = playbackState();
        if (active == null || session == null || host == null || !host.equals(session.get("hostUuid")))
            return false;
        String activeUuid = (String) session.get("appUuid");
        boolean sameGame = uuid != null && !uuid.isEmpty() && activeUuid != null &&
            !activeUuid.isEmpty() ? uuid.equals(activeUuid) : id != null && id > 0 &&
            id.equals(session.get("appId"));
        if (!sameGame) return false;

        // Bring forward the task already holding this player. Never dispatch another launch.
        ActivityManager manager = (ActivityManager) caller.getSystemService(Context.ACTIVITY_SERVICE);
        if (manager == null) return false;
        for (ActivityManager.AppTask task : manager.getAppTasks()) {
            ActivityManager.RecentTaskInfo info = task.getTaskInfo();
            if ((Build.VERSION.SDK_INT >= 29 ? info.taskId : info.id) == active.getTaskId() && active.getComponentName().equals(info.topActivity)) {
                task.moveToFront();
                return true;
            }
        }
        return false;
    }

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

    public static boolean isCinematic(Intent intent) {
        return intent.getBooleanExtra(CINEMATIC, false);
    }

    public static void coverWindow(Activity activity) {
        if (!isCinematic(activity.getIntent())) return;
        activity.getWindow().setBackgroundDrawable(new ColorDrawable(Color.BLACK));
        WindowInsetsControllerCompat bars = WindowCompat.getInsetsController(
            activity.getWindow(), activity.getWindow().getDecorView());
        bars.setSystemBarsBehavior(WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        bars.hide(WindowInsetsCompat.Type.systemBars());
    }

    public static void inherit(Activity from, Intent to) {
        String id = from.getIntent().getStringExtra(EXTRA);
        if (id == null) return;
        to.putExtra(EXTRA, id);
        to.putExtra(CINEMATIC, isCinematic(from.getIntent()));
        to.putExtra(ARTWORK, from.getIntent().getStringExtra(ARTWORK));
        to.putExtra(REDUCED_MOTION, from.getIntent().getBooleanExtra(REDUCED_MOTION, false));
    }

    public static void attachArtwork(Activity activity, Intent intent, String path, boolean reduceMotion, boolean cinematic) {
        intent.putExtra(REDUCED_MOTION, reduceMotion);
        intent.putExtra(CINEMATIC, cinematic);
        if (path == null) return;
        try {
            File root = new File(activity.getFilesDir(), "echo-catalog-v1").getCanonicalFile();
            File file = new File(path).getCanonicalFile();
            if (root.equals(file.getParentFile()) && file.getName().startsWith("art-") &&
                file.isFile() && file.length() <= 10 * 1024 * 1024) {
                intent.putExtra(ARTWORK, file.getPath());
            }
        } catch (IOException ignored) {
            // The cache may be cleared between selecting and launching the game.
        }
    }

    /** A window-level overlay on top of the existing Artemis rendering surface. */
    public static final class PlaybackArtwork {
        private final Activity activity;
        private final ImageView overlay;
        private final long duration;
        private final boolean cinematic;
        private Bitmap artworkBitmap;
        private boolean presented;
        private boolean revealed;
        private boolean closing;
        private boolean disposed;

        private PlaybackArtwork(Activity activity, ViewGroup content) {
            this.activity = activity;
            cinematic = isCinematic(activity.getIntent());
            duration = activity.getIntent().getBooleanExtra(REDUCED_MOTION, false) ||
                (Build.VERSION.SDK_INT >= 26 && !android.animation.ValueAnimator.areAnimatorsEnabled()) ? 0 : 500;
            overlay = new ImageView(activity);
            overlay.setScaleType(ImageView.ScaleType.CENTER_CROP);
            overlay.setBackgroundColor(cinematic ? Color.BLACK : 0xff101726);
            overlay.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
            overlay.setFocusable(false);
            overlay.setClickable(cinematic);
            content.addView(overlay, new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        }

        public static PlaybackArtwork show(Activity activity) {
            if (!isManaged(activity) || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null;
            ViewGroup content = activity.findViewById(android.R.id.content);
            if (content == null) return null;
            PlaybackArtwork artwork = new PlaybackArtwork(activity, content);
            String path = activity.getIntent().getStringExtra(ARTWORK);
            if (path != null) artwork.load(path);
            return artwork;
        }

        private void load(String path) {
            new Thread(() -> {
                BitmapFactory.Options options = new BitmapFactory.Options();
                options.inJustDecodeBounds = true;
                BitmapFactory.decodeFile(path, options);
                if (options.outWidth <= 0 || options.outHeight <= 0 ||
                    options.outWidth > 8192 || options.outHeight > 8192) return;
                options.inJustDecodeBounds = false;
                options.inSampleSize = 1;
                while (Math.max(options.outWidth, options.outHeight) / options.inSampleSize > 1920) {
                    options.inSampleSize *= 2;
                }
                Bitmap bitmap = BitmapFactory.decodeFile(path, options);
                if (bitmap != null) MAIN.post(() -> {
                    if (disposed) bitmap.recycle();
                    else {
                        artworkBitmap = bitmap;
                        if (!cinematic || closing) overlay.setImageBitmap(bitmap);
                    }
                });
            }, "Echo artwork").start();
        }

        public void firstFrame() {
            if (presented || disposed || closing) return;
            presented = true;
            if (cinematic) {
                coverWindow(activity);
                // Wait for the native fullscreen layout traversal after the codec frame.
                OneShotPreDrawListener.add(overlay, this::reveal);
                overlay.requestLayout();
                return;
            }
            reveal();
        }

        public boolean blocksInput() {
            return cinematic && !disposed && !closing && !revealed;
        }

        private void uncover() {
            overlay.setVisibility(View.INVISIBLE);
            overlay.setClickable(false);
            revealed = true;
        }

        private void reveal() {
            if (disposed || closing) return;
            if (duration == 0) {
                uncover();
                return;
            }
            overlay.animate().alpha(0).setDuration(duration)
                .setInterpolator(new AccelerateDecelerateInterpolator())
                .withEndAction(this::uncover).start();
        }

        public boolean beforeFinish(Runnable finish) {
            if (closing) return true;
            if (!presented || disposed || duration == 0 ||
                (Build.VERSION.SDK_INT >= 26 && activity.isInPictureInPictureMode())) return false;
            closing = true;
            overlay.animate().cancel();
            if (cinematic) {
                overlay.setBackgroundColor(0xff101726);
                overlay.setImageBitmap(artworkBitmap);
            }
            overlay.setVisibility(View.VISIBLE);
            overlay.animate().alpha(1).setDuration(duration)
                .setInterpolator(new AccelerateDecelerateInterpolator())
                .withEndAction(finish).start();
            return true;
        }

        public void dispose() {
            disposed = true;
            overlay.animate().cancel();
            overlay.setImageDrawable(null);
            artworkBitmap = null;
        }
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
