package com.nightshift.gaming;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Build;
import android.view.View;
import android.view.ViewGroup;
import android.view.animation.AccelerateDecelerateInterpolator;
import android.widget.ImageView;
import java.io.File;
import java.io.IOException;
import android.os.Handler;
import android.os.Looper;
import java.util.UUID;
import io.flutter.plugin.common.MethodChannel;

/** Reports one startup outcome from the native activities to the Flutter launcher. */
public final class EchoLaunch {
    private static final String EXTRA = "com.nightshift.echo.LAUNCH_ATTEMPT";
    private static final String ARTWORK = "com.nightshift.echo.LAUNCH_ARTWORK";
    private static final String REDUCED_MOTION = "com.nightshift.echo.REDUCED_MOTION";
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
        if (id == null) return;
        to.putExtra(EXTRA, id);
        to.putExtra(ARTWORK, from.getIntent().getStringExtra(ARTWORK));
        to.putExtra(REDUCED_MOTION, from.getIntent().getBooleanExtra(REDUCED_MOTION, false));
    }

    public static void attachArtwork(Activity activity, Intent intent, String path, boolean reduceMotion) {
        intent.putExtra(REDUCED_MOTION, reduceMotion);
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
        private boolean presented;
        private boolean closing;
        private boolean disposed;

        private PlaybackArtwork(Activity activity, ViewGroup content) {
            this.activity = activity;
            duration = activity.getIntent().getBooleanExtra(REDUCED_MOTION, false) ||
                !android.animation.ValueAnimator.areAnimatorsEnabled() ? 0 : 500;
            overlay = new ImageView(activity);
            overlay.setScaleType(ImageView.ScaleType.CENTER_CROP);
            overlay.setBackgroundColor(0xff101726);
            overlay.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
            overlay.setFocusable(false);
            overlay.setClickable(false);
            content.addView(overlay, new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        }

        public static PlaybackArtwork show(Activity activity) {
            if (!isManaged(activity) || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null;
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
                    else overlay.setImageBitmap(bitmap);
                });
            }, "Echo artwork").start();
        }

        public void firstFrame() {
            if (presented || disposed || closing) return;
            presented = true;
            if (duration == 0) {
                overlay.setVisibility(View.INVISIBLE);
                return;
            }
            overlay.animate().alpha(0).setDuration(duration)
                .setInterpolator(new AccelerateDecelerateInterpolator())
                .withEndAction(() -> overlay.setVisibility(View.INVISIBLE)).start();
        }

        public boolean beforeFinish(Runnable finish) {
            if (closing) return true;
            if (!presented || disposed || duration == 0 || activity.isInPictureInPictureMode()) return false;
            closing = true;
            overlay.animate().cancel();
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
