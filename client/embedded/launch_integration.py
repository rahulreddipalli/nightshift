"""Report startup outcomes without changing Artemis playback."""
from pathlib import Path
import shutil
from host_integration import once

DIR = Path(__file__).resolve().parent


def patch_launch(artemis: Path) -> None:
    java = artemis / "app/src/main/java/com/limelight"
    shutil.copyfile(DIR / "EchoLaunch.java", java.parent / "nightshift/gaming/EchoLaunch.java")

    server = java / "utils/ServerHelper.java"
    anchor = "        gameIntent.putExtra(Game.EXTRA_HOST,"
    server.write_text(once(server.read_text(), anchor,
        "        com.nightshift.gaming.EchoLaunch.inherit(parent, gameIntent);\n" + anchor))

    shortcut = java / "ShortcutTrampoline.java"
    source = shortcut.read_text()
    anchor = "public class ShortcutTrampoline extends AppCompatActivity {"
    source = once(source, anchor, anchor + """
    private boolean echoHandedOff;

    private void echoStartActivities(Intent[] intents) {
        try {
            startActivities(intents);
            if (com.nightshift.gaming.EchoLaunch.isCinematic(getIntent()))
                overridePendingTransition(0, 0);
            echoHandedOff = true;
        } catch (RuntimeException error) {
            if (!com.nightshift.gaming.EchoLaunch.isManaged(this)) throw error;
            com.nightshift.gaming.EchoLaunch.report(this, "failed", "Could not open the streaming player.");
        }
    }

    private void echoStartupError(String title, String message, boolean finishAfterDismiss) {
        com.nightshift.gaming.EchoLaunch.report(this, "failed", message);
        Dialog.displayDialog(this, title, message, finishAfterDismiss);
    }

    @Override protected void onDestroy() {
        if (!echoHandedOff && !isChangingConfigurations())
            com.nightshift.gaming.EchoLaunch.report(this, "cancelled", null);
        super.onDestroy();
    }
""")
    start = "startActivities(intentStack.toArray(new Intent[]{}));"
    error = "Dialog.displayDialog(ShortcutTrampoline.this,"
    if source.count(start) != 3 or source.count(error) != 13:
        raise ValueError("Artemis shortcut launch paths changed")
    source = source.replace(start, "echoStartActivities(intentStack.toArray(new Intent[]{}));")
    source = source.replace(error, "echoStartupError(")
    anchor = "        super.onCreate(savedInstanceState);"
    source = once(source, anchor, anchor +
        "\n        com.nightshift.gaming.EchoLaunch.coverWindow(this);")
    anchor = "        blockingLoadSpinner = SpinnerDialog.displayDialog(this,"
    source = once(source, anchor,
        "        if (!com.nightshift.gaming.EchoLaunch.isCinematic(getIntent()))\n    " + anchor)
    shortcut.write_text(source)

    game = java / "Game.java"
    source = game.read_text()
    source = once(source, "        setContentView(R.layout.activity_game);",
        """        setContentView(R.layout.activity_game);
        com.nightshift.gaming.EchoLaunch.coverWindow(this);
        echoArtwork = com.nightshift.gaming.EchoLaunch.PlaybackArtwork.show(this);""")
    source = once(source, "// --- Force tight thresholds (prefConfig.forceTightThresholds) ---",
        """        if (echoArtwork != null) decoderRenderer.setEchoFirstFrameListener(echoArtwork::firstFrame);

// --- Force tight thresholds (prefConfig.forceTightThresholds) ---""")
    anchor = "    public void onBackPressed() {"
    index = source.index(anchor)
    annotation = source.rfind("    @Override", 0, index)
    source = source[:annotation] + """    private com.nightshift.gaming.EchoLaunch.PlaybackArtwork echoArtwork;

    @Override public void finish() {
        if (echoArtwork == null || !echoArtwork.beforeFinish(() -> super.finish()))
            super.finish();
    }

""" + source[annotation:]
    started = "public void connectionStarted() {"
    source = once(source, started, started +
        '\n        com.nightshift.gaming.EchoLaunch.playbackStarted(this);'
        '\n        com.nightshift.gaming.EchoLaunch.report(this, "connected", null);')
    destroyed = "protected void onDestroy() {"
    source = once(source, destroyed, destroyed + """
        com.nightshift.gaming.EchoLaunch.playbackEnded(this);
        if (echoArtwork != null) echoArtwork.dispose();
        if (!isChangingConfigurations())
            com.nightshift.gaming.EchoLaunch.report(this, "cancelled", null);
""")
    terminated = "public void connectionTerminated(final int errorCode) {"
    source = once(source, terminated, terminated + """
        com.nightshift.gaming.EchoLaunch.playbackEnded(this);
        if (errorCode == MoonBridge.ML_ERROR_GRACEFUL_TERMINATION)
            com.nightshift.gaming.EchoLaunch.report(this, "cancelled", null);
        else
            com.nightshift.gaming.EchoLaunch.report(this, "failed", "The stream disconnected while connecting.");
""")
    # Some stage failures are retried by the engine. Report only the terminal branch.
    start = source.index("public boolean stageFailed(")
    terminal = source.index("        runOnUiThread(new Runnable()", start)
    source = source[:terminal] + (
        '        com.nightshift.gaming.EchoLaunch.report(this, "failed", "Could not start the stream.");\n'
    ) + source[terminal:]
    anchor = "        spinner = SpinnerDialog.displayDialog(this,"
    source = once(source, anchor,
        "        if (!com.nightshift.gaming.EchoLaunch.isCinematic(getIntent()))\n    " + anchor)
    anchor = "            spinner.setMessage(getResources().getString(R.string.unlocking_or_starting));"
    source = once(source, anchor, "            if (spinner != null)\n    " + anchor)
    for method in ("onKeyDown", "onKeyUp"):
        anchor = f"    public boolean {method}(int keyCode, KeyEvent event) {{"
        source = once(source, anchor, anchor + """
        if (echoArtwork != null && echoArtwork.blocksInput() && keyCode != KeyEvent.KEYCODE_BACK)
            return true;""")
    anchor = "    public boolean onGenericMotionEvent(MotionEvent event) {"
    source = once(source, anchor, anchor + """
        if (echoArtwork != null && echoArtwork.blocksInput()) return true;""")
    game.write_text(source)

    renderer = java / "binding/video/MediaCodecDecoderRenderer.java"
    source = renderer.read_text()
    anchor = "    public void setRenderTarget(Surface renderTarget) {"
    source = once(source, anchor, """    private volatile Runnable echoFirstFrameListener;

    public void setEchoFirstFrameListener(Runnable listener) {
        echoFirstFrameListener = listener;
    }

""" + anchor)
    source = once(source,
        "if (USE_FRAME_RENDER_TIME && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {",
        "if ((USE_FRAME_RENDER_TIME || echoFirstFrameListener != null) && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {")
    anchor = "public void onFrameRendered(MediaCodec mediaCodec, long presentationTimeUs, long renderTimeNanos) {"
    source = once(source, anchor, anchor + """
                    Runnable callback = echoFirstFrameListener;
                    if (callback != null && mediaCodec == videoDecoder) {
                        echoFirstFrameListener = null;
                        if (!USE_FRAME_RENDER_TIME) mediaCodec.setOnFrameRenderedListener(null, null);
                        callback.run();
                    }""")
    anchor = """            }, null);
        }

        return 0;"""
    source = once(source, anchor,
        """            }, new android.os.Handler(android.os.Looper.getMainLooper()));
        }

        return 0;""")
    renderer.write_text(source)
