package com.nightshift.gaming;

import android.content.Intent;
import android.os.Bundle;
import androidx.annotation.NonNull;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import com.limelight.Game;
import com.limelight.ShortcutTrampoline;
import com.limelight.preferences.EchoSettingsBridge;
import io.flutter.embedding.android.FlutterFragmentActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodChannel;

/** Echo's Flutter library and the native Artemis activities live in one application. */
public class EchoActivity extends FlutterFragmentActivity {
    private static final String CHANNEL = "nightshift/stream";
    private EchoHostBridge origins;
    private EventChannel.EventSink playbackEvents;
    private boolean playerFullscreen;
    private EchoSettingsBridge settingsModel;
    private androidx.window.java.layout.WindowInfoTrackerCallbackAdapter foldTracker;
    private androidx.core.util.Consumer<androidx.window.layout.WindowLayoutInfo> foldListener;
    private EventChannel.EventSink resolutionEvents;
    private Boolean unfolded;
    private boolean foldLayoutReady;

    private java.util.Map<String, Object> resolutionDisplay() {
        android.view.Display display = getWindow().getDecorView().getDisplay();
        java.util.Map<String, Object> info = new java.util.HashMap<>();
        if (display != null) {
            android.view.Display.Mode mode = display.getMode();
            info.put("width", mode.getPhysicalWidth());
            info.put("height", mode.getPhysicalHeight());
        }
        boolean foldable = getPackageManager().hasSystemFeature("android.hardware.sensor.hinge_angle")
            || getPreferences(0).getBoolean("echo_detected_fold", false);
        if (foldable && foldLayoutReady && unfolded != null)
            info.put("posture", unfolded ? "unfolded" : "folded");
        return info;
    }
    public void invalidateSettingsModel() {
        if (settingsModel != null) settingsModel.invalidate();
    }
    @Override protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
        getWindow().setStatusBarColor(android.graphics.Color.TRANSPARENT);
        getWindow().setNavigationBarColor(android.graphics.Color.TRANSPARENT);
        if (android.os.Build.VERSION.SDK_INT >= 29) {
            getWindow().setStatusBarContrastEnforced(false);
            getWindow().setNavigationBarContrastEnforced(false);
        }
        WindowInsetsControllerCompat controller =
            WindowCompat.getInsetsController(getWindow(), getWindow().getDecorView());
        controller.setAppearanceLightStatusBars(false);
        controller.setAppearanceLightNavigationBars(false);
        foldTracker = new androidx.window.java.layout.WindowInfoTrackerCallbackAdapter(
            androidx.window.layout.WindowInfoTracker.getOrCreate(this));
        foldListener = layout -> {
            boolean foldingFeature = false;
            for (androidx.window.layout.DisplayFeature feature : layout.getDisplayFeatures()) {
                if (feature instanceof androidx.window.layout.FoldingFeature) {
                    foldingFeature = true;
                    break;
                }
            }
            if (foldingFeature && !getPreferences(0).getBoolean("echo_detected_fold", false))
                getPreferences(0).edit().putBoolean("echo_detected_fold", true).apply();
            foldLayoutReady = true;
            unfolded = foldingFeature;
            if (resolutionEvents != null) resolutionEvents.success(null);
        };
        foldTracker.addWindowLayoutInfoListener(this,
            androidx.core.content.ContextCompat.getMainExecutor(this), foldListener);
    }

    @Override public void onConfigurationChanged(@NonNull android.content.res.Configuration config) {
        super.onConfigurationChanged(config);
        invalidateSettingsModel();
    }

    private void applyPlayerFullscreen() {
        WindowInsetsControllerCompat controller =
            WindowCompat.getInsetsController(getWindow(), getWindow().getDecorView());
        if (playerFullscreen) {
            controller.setSystemBarsBehavior(
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            controller.hide(WindowInsetsCompat.Type.systemBars());
        } else {
            controller.setSystemBarsBehavior(WindowInsetsControllerCompat.BEHAVIOR_DEFAULT);
            controller.show(WindowInsetsCompat.Type.systemBars());
        }
    }

    @Override public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus && playerFullscreen) applyPlayerFullscreen();
    }

    @Override protected void onResume() {
        super.onResume();
        if (origins != null) origins.resume();
    }
    @Override protected void onPause() {
        if (origins != null) origins.pause();
        super.onPause();
    }
    @Override protected void onDestroy() {
        EchoLaunch.removePlaybackListener(playbackEvents);
        if (foldTracker != null && foldListener != null)
            foldTracker.removeWindowLayoutInfoListener(foldListener);
        resolutionEvents = null;
        EchoLaunch.dispose(this);
        if (origins != null) origins.close();
        super.onDestroy();
    }

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        origins = new EchoHostBridge(this);
        settingsModel = new EchoSettingsBridge(this);
        new EventChannel(engine.getDartExecutor().getBinaryMessenger(), "nightshift/playback")
            .setStreamHandler(new EventChannel.StreamHandler() {
                @Override public void onListen(Object arguments, EventChannel.EventSink events) {
                    playbackEvents = events;
                    EchoLaunch.addPlaybackListener(events);
                }

                @Override public void onCancel(Object arguments) {
                    EchoLaunch.removePlaybackListener(playbackEvents);
                    playbackEvents = null;
                }
            });
        new EventChannel(engine.getDartExecutor().getBinaryMessenger(), "nightshift/resolution-display")
            .setStreamHandler(new EventChannel.StreamHandler() {
                @Override public void onListen(Object arguments, EventChannel.EventSink events) {
                    resolutionEvents = events;
                    events.success(null);
                }
                @Override public void onCancel(Object arguments) { resolutionEvents = null; }
            });
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), CHANNEL)
            .setMethodCallHandler((call, result) -> {
                try {
                    if (settingsModel.handle(call, result) || origins.handle(call, result)) return;
                    switch (call.method) {
                        case "isEmbedded":
                            result.success(true);
                            return;
                        case "resolutionDisplay":
                            result.success(resolutionDisplay());
                            return;
                        case "setPlayerFullscreen":
                            playerFullscreen = Boolean.TRUE.equals(call.argument("fullscreen"));
                            applyPlayerFullscreen();
                            result.success(null);
                            return;
                        case "openArtworkKeyPage":
                            startActivity(new Intent(Intent.ACTION_VIEW, android.net.Uri.parse(
                                "https://www.steamgriddb.com/profile/preferences/api")));
                            result.success(null);
                            return;
                        case "resumeActiveStream":
                            result.success(EchoLaunch.resume(this, call.argument("hostUuid"),
                                call.argument("appId"), call.argument("appUuid")));
                            return;
                        case "launch":
                            String host = call.argument("hostName");
                            String hostUuid = call.argument("hostUuid");
                            String game = call.argument("gameName");
                            String gameUuid = call.argument("gameUuid");
                            if (host == null || host.trim().isEmpty() ||
                                game == null || game.trim().isEmpty()) {
                                result.error("invalid", "Missing host or game name", null);
                                return;
                            }
                            Intent intent = new Intent(this, ShortcutTrampoline.class);
                            intent.putExtra("Name", host);
                            intent.putExtra("AppName", game);
                            EchoLaunch.attachArtwork(this, intent, call.argument("artworkPath"),
                                Boolean.TRUE.equals(call.argument("reduceMotion")),
                                Boolean.TRUE.equals(call.argument("cinematicLaunch")));
                            if (hostUuid != null && !hostUuid.trim().isEmpty())
                                intent.putExtra("UUID", hostUuid);
                            if (gameUuid != null && !gameUuid.trim().isEmpty())
                                intent.putExtra("AppUUID", gameUuid);
                            Integer gameId = call.argument("gameId");
                            if (gameId != null && gameId > 0)
                                intent.putExtra(Game.EXTRA_APP_ID, String.valueOf(gameId));
                            Boolean hdr = call.argument("hdr");
                            if (hdr != null) intent.putExtra(Game.EXTRA_APP_HDR, hdr);
                            String profile = call.argument("profile");
                            if (profile != null) {
                                intent.putExtra(com.limelight.preferences.EchoGameProfile.EXTRA, profile);
                                Integer width = call.argument("streamWidth");
                                Integer height = call.argument("streamHeight");
                                if (width != null && height != null) {
                                    String resolution = settingsModel.validateLaunchResolution(profile, width, height);
                                    intent.putExtra(com.limelight.preferences.EchoGameProfile.RESOLUTION, resolution);
                                }
                            }
                            // Release the discovery poller before ShortcutTrampoline takes over.
                            origins.releaseForStream();
                            if (!EchoLaunch.begin(this, intent, result)) return;
                            try {
                                startActivity(intent);
                                if (EchoLaunch.isCinematic(intent)) overridePendingTransition(0, 0);
                            } catch (RuntimeException error) {
                                EchoLaunch.report(intent, "failed", "Could not open the streaming player.");
                            }
                            return;
                        default:
                            result.notImplemented();
                    }
                } catch (IllegalArgumentException e) {
                    result.error("stream_resolution", e.getMessage(), null);
                } catch (Exception e) {
                    result.error("stream_client", "Echo could not open the streaming engine: " +
                        e.getClass().getSimpleName(), null);
                }
            });
    }
}
