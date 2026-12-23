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
    shortcut.write_text(source.replace(error, "echoStartupError("))

    game = java / "Game.java"
    source = game.read_text()
    started = "public void connectionStarted() {"
    source = once(source, started, started +
        '\n        com.nightshift.gaming.EchoLaunch.report(this, "connected", null);')
    destroyed = "protected void onDestroy() {"
    source = once(source, destroyed, destroyed + """
        if (!isChangingConfigurations())
            com.nightshift.gaming.EchoLaunch.report(this, "cancelled", null);
""")
    terminated = "public void connectionTerminated(final int errorCode) {"
    source = once(source, terminated, terminated + """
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
    game.write_text(source)
