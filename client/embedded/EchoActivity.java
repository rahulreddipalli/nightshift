package com.nightshift.gaming;

import android.content.Intent;
import androidx.annotation.NonNull;
import com.limelight.PcView;
import com.limelight.ShortcutTrampoline;
import com.limelight.preferences.StreamSettings;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/** Echo's Flutter library and the native Artemis activities live in one application. */
public class EchoActivity extends FlutterActivity {
    private static final String CHANNEL = "nightshift/stream";

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), CHANNEL)
            .setMethodCallHandler((call, result) -> {
                try {
                    switch (call.method) {
                        case "isEmbedded":
                            result.success(true);
                            return;
                        case "openClient":
                            startActivity(new Intent(this, StreamSettings.class));
                            result.success(null);
                            return;
                        case "manageHosts":
                            startActivity(new Intent(this, PcView.class));
                            result.success(null);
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
                            if (hostUuid != null && !hostUuid.trim().isEmpty())
                                intent.putExtra("UUID", hostUuid);
                            if (gameUuid != null && !gameUuid.trim().isEmpty())
                                intent.putExtra("AppUUID", gameUuid);
                            startActivity(intent);
                            result.success(null);
                            return;
                        default:
                            result.notImplemented();
                    }
                } catch (Exception e) {
                    result.error("stream_client", "Echo could not open the streaming engine: " +
                        e.getClass().getSimpleName(), null);
                }
            });
    }
}
