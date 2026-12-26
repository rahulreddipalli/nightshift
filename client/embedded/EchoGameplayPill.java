package com.nightshift.gaming;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.Rect;
import android.graphics.drawable.GradientDrawable;
import android.hardware.input.InputManager;
import android.view.InputDevice;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import android.widget.LinearLayout;

import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;

/** Native controls layered over the existing player without replacing its surface. */
public final class EchoGameplayPill extends LinearLayout implements InputManager.InputDeviceListener {
    private final Activity activity;
    private final FrameLayout root;
    private final View video;
    private final InputManager input;
    private final Runnable keyboard, gamepad, releaseGamepad, minimise;
    public interface MouseMode { void set(int mode); }
    public interface GamepadState { boolean isEnabled(); }

    private final MouseMode setMouse;
    private final GamepadState gamepadEnabled;
    private final int cell, clearance, slop;
    private boolean physical, pointerDown, dragging, ready, closed, vertical;
    private final Runnable hide = () -> animate().alpha(0).setDuration(220)
        .withEndAction(() -> { if (!pointerDown) setVisibility(INVISIBLE); }).start();
    private final View.OnLayoutChangeListener reposition =
        (v, l, t, r, b, ol, ot, or, ob) -> place();
    private int mouseMode, animatedLength;
    private float startX, startY, dragX, dragY;
    private float userX = 1, userY = 1;
    private ValueAnimator resize;
    private boolean fits = true, pendingRebuild;

    public EchoGameplayPill(Activity activity, FrameLayout root, View video,
            MouseMode setMouse, Runnable keyboard, Runnable gamepad,
            Runnable releaseGamepad, GamepadState gamepadEnabled, Runnable minimise) {
        super(activity);
        this.activity = activity;
        this.root = root;
        this.video = video;
        this.setMouse = setMouse;
        this.keyboard = keyboard;
        this.gamepad = gamepad;
        this.releaseGamepad = releaseGamepad;
        this.gamepadEnabled = gamepadEnabled;
        this.minimise = minimise;
        input = (InputManager) activity.getSystemService(Context.INPUT_SERVICE);
        cell = dp(72);
        clearance = dp(4);
        slop = ViewConfiguration.get(activity).getScaledTouchSlop();
        GradientDrawable capsule = new GradientDrawable();
        capsule.setColor(0xff303030);
        capsule.setCornerRadius(cell / 2f);
        setBackground(capsule);
        setClipToOutline(true);
        setAlpha(0);
        setVisibility(INVISIBLE);
        setClickable(true);
        setElevation(dp(3));
        mouseMode = activity.getSharedPreferences("echo-gameplay", 0).getInt("touch-mode", 0);
        setMouse.set(engineMode());
        physical = hasController(input);
        if (physical) releaseGamepad.run();
        userX = activity.getSharedPreferences("echo-gameplay", 0).getFloat("pill-x", 1);
        userY = activity.getSharedPreferences("echo-gameplay", 0).getFloat("pill-y", 1);
        animatedLength = length();
        root.addView(this, new FrameLayout.LayoutParams(cell, cell, android.view.Gravity.TOP | android.view.Gravity.LEFT));
        root.addOnLayoutChangeListener(reposition);
        video.addOnLayoutChangeListener(reposition);
        if (input != null) input.registerInputDeviceListener(this, null);
        rebuild();
    }

    public static boolean hasController(InputManager input) {
        if (input == null) return false;
        for (int id : input.getInputDeviceIds()) {
            InputDevice device = input.getInputDevice(id);
            if (device == null || device.isVirtual()) continue;
            int sources = device.getSources();
            if ((sources & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD ||
                ((sources & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK &&
                 device.getMotionRange(MotionEvent.AXIS_X, InputDevice.SOURCE_JOYSTICK) != null &&
                 device.getMotionRange(MotionEvent.AXIS_Y, InputDevice.SOURCE_JOYSTICK) != null)) return true;
        }
        return false;
    }

    private int dp(int value) { return Math.round(value * getResources().getDisplayMetrics().density); }
    public boolean hasPhysicalController() { return physical; }

    private int count() { return physical ? 3 : 4; }
    private int engineMode() { return mouseMode == 0 ? 2 : mouseMode == 1 ? 1 : 4; }

    public void connected() {
        if (closed) return;
        ready = true;
        place();
    }

    @Override public WindowInsets onApplyWindowInsets(WindowInsets insets) {
        post(this::place);
        return super.onApplyWindowInsets(insets);
    }

    public boolean allowsAbsoluteGesture(MotionEvent event) {
        if (mouseMode != 1) return true;
        int[] location = new int[2];
        video.getLocationOnScreen(location);
        float x = event.getRawX() - location[0], y = event.getRawY() - location[1];
        return x >= 0 && y >= 0 && x < video.getWidth() && y < video.getHeight();
    }

    public void pictureInPictureChanged(boolean inPip) {
        if (closed || !inPip) return;
        pointerDown = dragging = false;
        removeCallbacks(hide);
        animate().cancel();
        setAlpha(0);
        setVisibility(INVISIBLE);
    }

    public void observeTouch(MotionEvent event) {
        if (!ready || closed || (android.os.Build.VERSION.SDK_INT >= 26 && activity.isInPictureInPictureMode())) return;
        int action = event.getActionMasked();
        pointerDown = action != MotionEvent.ACTION_UP && action != MotionEvent.ACTION_CANCEL;
        if (!pointerDown && pendingRebuild) resizeControls();
        if (fits) reveal();
    }

    private void reveal() {
        removeCallbacks(hide);
        animate().cancel();
        setVisibility(VISIBLE);
        setAlpha(.5f);
        if (!pointerDown) postDelayed(hide, 3000);
    }

    private void rebuild() {
        removeAllViews();
        addControl(mouseMode, new String[]{"Touchpad", "Touchscreen", "Touch mouse disabled"}[mouseMode], () -> {
            mouseMode = (mouseMode + 1) % 3;
            activity.getSharedPreferences("echo-gameplay", 0).edit().putInt("touch-mode", mouseMode).apply();
            setMouse.set(engineMode());
            rebuild();
        });
        addControl(3, "Keyboard", keyboard);
        if (!physical) addControl(gamepadEnabled.isEnabled() ? 5 : 4, "Virtual gamepad", () -> {
            gamepad.run();
            rebuild();
        });
        if (minimise != null) addControl(6, "Minimise", minimise);
    }

    private void addControl(int icon, String label, Runnable click) {
        View button = new IconView(getContext(), icon);
        button.setContentDescription(label);
        button.setFocusable(true);
        button.setOnClickListener(v -> click.run());
        addView(button, new LinearLayout.LayoutParams(cell, cell));
    }

    @Override public boolean onInterceptTouchEvent(MotionEvent event) {
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                startX = event.getRawX(); startY = event.getRawY();
                dragX = getTranslationX(); dragY = getTranslationY();
                dragging = false;
                return false;
            case MotionEvent.ACTION_MOVE:
                dragging |= Math.hypot(event.getRawX() - startX, event.getRawY() - startY) >= slop;
                return dragging;
            default: return dragging;
        }
    }

    @Override public boolean onTouchEvent(MotionEvent event) {
        if (dragging && event.getActionMasked() == MotionEvent.ACTION_MOVE) {
            int width = Math.max(1, root.getWidth() - getWidth());
            int height = Math.max(1, root.getHeight() - getHeight());
            userX = Math.max(0, Math.min(1, (dragX + event.getRawX() - startX) / width));
            userY = Math.max(0, Math.min(1, (dragY + event.getRawY() - startY) / height));
            place();
        }
        if (event.getActionMasked() == MotionEvent.ACTION_UP ||
            event.getActionMasked() == MotionEvent.ACTION_CANCEL) {
            if (dragging && event.getActionMasked() == MotionEvent.ACTION_UP)
                activity.getSharedPreferences("echo-gameplay", 0).edit()
                    .putFloat("pill-x", userX).putFloat("pill-y", userY).apply();
            dragging = false;
        }
        return true;
    }

    private void controllerChanged() {
        if (closed) return;
        boolean connected = hasController(input);
        if (connected == physical) return;
        physical = connected;
        if (physical) releaseGamepad.run();
        if (pointerDown) pendingRebuild = true;
        else resizeControls();
    }

    private void resizeControls() {
        pendingRebuild = false;
        rebuild();
        if (getVisibility() != VISIBLE) {
            if (resize != null) resize.cancel();
            animatedLength = length();
            place();
            return;
        }
        if (resize != null) resize.cancel();
        resize = ValueAnimator.ofInt(animatedLength, length());
        resize.setDuration(180);
        resize.addUpdateListener(animation -> {
            animatedLength = (Integer) animation.getAnimatedValue();
            place();
        });
        resize.start();
    }

    private int length() { return cell * (count() - (minimise == null ? 1 : 0)); }
    @Override public void onInputDeviceAdded(int id) { controllerChanged(); }
    @Override public void onInputDeviceChanged(int id) { controllerChanged(); }
    @Override public void onInputDeviceRemoved(int id) { controllerChanged(); }

    private static int clamp(int n, int min, int max) { return Math.max(min, Math.min(max, n)); }

    private void place() {
        if (closed || root.getWidth() == 0 || video.getWidth() == 0) return;
        WindowInsetsCompat insets = ViewCompat.getRootWindowInsets(root);
        Insets bars = insets == null ? Insets.NONE : insets.getInsets(WindowInsetsCompat.Type.systemBars() |
            WindowInsetsCompat.Type.displayCutout() | WindowInsetsCompat.Type.ime());
        Rect safe = new Rect(bars.left, bars.top, root.getWidth() - bars.right, root.getHeight() - bars.bottom);
        int[] origin = new int[2], image = new int[2];
        root.getLocationInWindow(origin);
        video.getLocationInWindow(image);
        Rect rendered = new Rect(image[0] - origin[0], image[1] - origin[1],
                image[0] - origin[0] + video.getWidth(), image[1] - origin[1] + video.getHeight());
        Rect[] bands = {
            new Rect(rendered.right, safe.top, safe.right, safe.bottom),
            new Rect(safe.left, rendered.bottom, safe.right, safe.bottom),
            new Rect(safe.left, safe.top, rendered.left, safe.bottom),
            new Rect(safe.left, safe.top, safe.right, rendered.top),
        };
        Rect selected = null;
        double nearest = Double.POSITIVE_INFINITY;
        for (int i = 0; i < bands.length; i++) {
            boolean v = i % 2 == 0;
            Rect band = bands[i];
            if (!band.intersect(safe)) continue;
            if (band.width() < (v ? cell : length()) + 2 * clearance ||
                band.height() < (v ? length() : cell) + 2 * clearance) continue;
            int w = v ? cell : length(), h = v ? length() : cell;
            int x = clamp(Math.round(userX * (root.getWidth() - w)),
                band.left + clearance, band.right - w - clearance);
            int y = clamp(Math.round(userY * (root.getHeight() - h)),
                band.top + clearance, band.bottom - h - clearance);
            double distance = Math.hypot(x - userX * (root.getWidth() - w),
                y - userY * (root.getHeight() - h));
            if (distance < nearest) { nearest = distance; selected = band; vertical = v; }
        }
        if (selected == null) {
            selected = safe;
            vertical = safe.width() < length() + 2 * clearance;
        }
        fits = selected.width() >= (vertical ? cell : length()) + 2 * clearance &&
            selected.height() >= (vertical ? length() : cell) + 2 * clearance;
        if (!fits) {
            animate().cancel();
            removeCallbacks(hide);
            setAlpha(0);
            setVisibility(INVISIBLE);
            return;
        }
        selected.inset(clearance, clearance);
        int availableLength = vertical ? selected.height() : selected.width();
        int visibleLength = Math.min(animatedLength, availableLength);
        int width = vertical ? cell : visibleLength, height = vertical ? visibleLength : cell;
        int left = clamp(Math.round(userX * (root.getWidth() - width)), selected.left, selected.right - width);
        int top = clamp(Math.round(userY * (root.getHeight() - height)), selected.top, selected.bottom - height);
        setOrientation(vertical ? VERTICAL : HORIZONTAL);
        FrameLayout.LayoutParams lp = (FrameLayout.LayoutParams) getLayoutParams();
        if (lp.width != width || lp.height != height) { lp.width = width; lp.height = height; setLayoutParams(lp); }
        setTranslationX(left);
        setTranslationY(top);
    }

    public void close() {
        if (closed) return;
        closed = true;
        removeCallbacks(hide);
        animate().cancel();
        if (resize != null) resize.cancel();
        if (input != null) input.unregisterInputDeviceListener(this);
        root.removeOnLayoutChangeListener(reposition);
        video.removeOnLayoutChangeListener(reposition);
        releaseGamepad.run();
        root.removeView(this);
    }

    private final class IconView extends View {
        private final Paint pen = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final int icon;
        IconView(Context context, int icon) { super(context); this.icon = icon; }
        @Override protected void onDraw(Canvas canvas) {
            float size = dp(36) / 24f;
            canvas.save();
            canvas.translate((getWidth() - 24 * size) / 2, (getHeight() - 24 * size) / 2);
            canvas.scale(size, size);
            pen.setColor(Color.WHITE);
            pen.setStyle(Paint.Style.STROKE);
            pen.setStrokeWidth(1.6f);
            pen.setStrokeCap(Paint.Cap.ROUND);
            pen.setStrokeJoin(Paint.Join.ROUND);
            switch (icon) {
                case 0:
                    canvas.drawRoundRect(3, 4, 21, 20, 2, 2, pen);
                    canvas.drawLine(3, 15, 21, 15, pen); canvas.drawLine(12, 15, 12, 20, pen);
                    break;
                case 1:
                    path(canvas, 7, 21, 3, 14, 4, 12, 8, 15, 8, 4, 10, 2, 12, 4, 12, 10,
                        17, 10, 20, 13, 19, 19, 17, 22, 7, 21);
                    break;
                case 2:
                    canvas.drawRoundRect(6, 3, 18, 21, 6, 6, pen);
                    canvas.drawLine(12, 4, 12, 9, pen); canvas.drawLine(3, 3, 21, 21, pen);
                    break;
                case 3:
                    canvas.drawRoundRect(2, 5, 22, 19, 2, 2, pen);
                    for (int y : new int[]{9, 12}) for (int x = 6; x <= 18; x += 4)
                        canvas.drawLine(x, y, x + 1, y, pen);
                    canvas.drawLine(7, 15, 17, 15, pen);
                    break;
                case 4: case 5:
                    path(canvas, 6, 7, 18, 7, 21, 10, 22, 17, 19, 19, 15, 15, 9, 15,
                        5, 19, 2, 17, 3, 10, 6, 7);
                    canvas.drawLine(6, 11, 10, 11, pen); canvas.drawLine(8, 9, 8, 13, pen);
                    canvas.drawCircle(16, 11, 1, pen);
                    if (icon == 5) canvas.drawCircle(12, 11, 1, pen);
                    break;
                default:
                    path(canvas, 3, 8, 8, 8, 8, 3); path(canvas, 21, 8, 16, 8, 16, 3);
                    path(canvas, 3, 16, 8, 16, 8, 21); path(canvas, 21, 16, 16, 16, 16, 21);
            }
            canvas.restore();
        }
        private void path(Canvas canvas, float... vertices) {
            Path path = new Path();
            path.moveTo(vertices[0], vertices[1]);
            for (int i = 2; i < vertices.length; i += 2) path.lineTo(vertices[i], vertices[i + 1]);
            canvas.drawPath(path, pen);
        }
    }
}
