package com.valdiglass;

import android.content.Context;
import android.content.res.Configuration;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Build;
import android.os.Trace;
import android.provider.Settings;
import android.text.Editable;
import android.text.InputFilter;
import android.text.InputType;
import android.text.TextWatcher;
import android.util.Log;
import android.view.Choreographer;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.WindowInsets;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.TextView;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.util.Arrays;

/**
 * Shows the root component of an app whose modules are linked into libvaldi_glass_android.so with
 * the host: see neovaldi_android_library.bzl.
 */
public class ValdiGlassSurfaceView extends SurfaceView
        implements SurfaceHolder.Callback, Choreographer.FrameCallback, SensorEventListener {

    static {
        System.loadLibrary("valdi_glass_android");
    }

    private static final String TAG = "ValdiGlass";

    private long nativeHandle = 0L;
    private long lastFrameNanos = 0L;
    private SensorManager sensorManager = null;
    private float gyroLightX = 0.5f;
    private float gyroLightY = 0.45f;
    private float sentGyroX = 0.5f;
    private float sentGyroY = 0.45f;
    private int activePointerId = MotionEvent.INVALID_POINTER_ID;
    private long lastTouchReleaseMs = 0L;

    // valdi_glass::host::TextInputKind.
    private static final int TEXT_INPUT_PASSWORD = 1;
    private static final int TEXT_INPUT_MULTILINE = 2;

    private EditText imeProxy = null;
    private int imeKind = 0;
    private boolean syncingIme = false;

    /** Hears what the root component says by its {@code onEvent(type, value)}. */
    public interface OnEventListener {
        /** On the main thread. A value that is not a string is given as JSON, and none as "". */
        void onEvent(String type, String value);
    }

    private final String rootComponentPath;
    private String propertiesJson;
    private OnEventListener onEventListener = null;

    /**
     * @param rootComponentPath the component, as in "App@my_module/src/App"
     * @param propertiesJson the component's properties, a JSON object, or null for none. The host adds
     *     its own to them; valdi_glass_host/AppRoot.hpp lists those.
     */
    public ValdiGlassSurfaceView(Context context, String rootComponentPath, String propertiesJson) {
        super(context);
        this.rootComponentPath = rootComponentPath;
        this.propertiesJson = propertiesJson;
        getHolder().addCallback(this);
        setFocusable(true);
        setFocusableInTouchMode(true);
    }

    /** Replaces the root component's properties. They are kept for when the surface is made anew. */
    public void setPropertiesJson(String propertiesJson) {
        this.propertiesJson = propertiesJson;
        if (nativeHandle != 0L && !nativeSetPropertiesJson(nativeHandle, propertiesJson)) {
            Log.e(TAG, "The root component's properties are not a JSON object");
        }
    }

    public void setOnEventListener(OnEventListener listener) {
        this.onEventListener = listener;
    }

    /** Ends the editing of a field, if one is being edited, and puts the keyboard away. */
    public void dismissKeyboard() {
        if (nativeHandle != 0L) nativeTextInputCancel(nativeHandle);
        hostEndTextInput();
    }

    // Called from C++ AndroidHostPlatform::emitHostEvent via JNI.
    public void hostOnEvent(final String type, final String value) {
        // Not from inside the component's call, which the app may answer with new properties.
        post(() -> {
            if (onEventListener != null) onEventListener.onEvent(type, value);
        });
    }

    public void attachImeProxy(EditText editText) {
        this.imeProxy = editText;
        if (editText == null) return;
        editText.setImeOptions(EditorInfo.IME_ACTION_DONE | EditorInfo.IME_FLAG_NO_EXTRACT_UI);
        editText.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {}

            @Override
            public void afterTextChanged(Editable s) {
                if (syncingIme || nativeHandle == 0L) return;
                String text = s != null ? s.toString() : "";
                int selStart = Math.max(0, editText.getSelectionStart());
                int selEnd = Math.max(selStart, editText.getSelectionEnd());
                int compStart = s != null ? BaseInputConnection.getComposingSpanStart(s) : -1;
                int compEnd = s != null ? BaseInputConnection.getComposingSpanEnd(s) : -1;
                if (compStart < 0 || compEnd < compStart) {
                    compStart = 0;
                    compEnd = 0;
                }
                nativeTextInputUpdate(nativeHandle, text, selStart, selEnd, compStart, compEnd);
            }
        });
        // The return key of a field of several lines arrives as a newline that is typed. The engine
        // hears of it first and says whether it is: it may stand for something else, as sending.
        InputFilter[] filters = Arrays.copyOf(editText.getFilters(), editText.getFilters().length + 1);
        filters[filters.length - 1] = (source, start, end, dest, dstart, dend) -> {
            boolean returnKey = !syncingIme && nativeHandle != 0L && imeKind == TEXT_INPUT_MULTILINE
                && end - start == 1 && source.charAt(start) == '\n';
            return returnKey && !nativeTextInputCommit(nativeHandle) ? "" : null;
        };
        editText.setFilters(filters);
        editText.setOnEditorActionListener(new TextView.OnEditorActionListener() {
            @Override
            public boolean onEditorAction(TextView v, int actionId, KeyEvent event) {
                if (imeKind == TEXT_INPUT_MULTILINE) return false; // Goes on to type the newline.
                if (nativeHandle != 0L &&
                    (actionId == EditorInfo.IME_ACTION_DONE ||
                     actionId == EditorInfo.IME_ACTION_GO ||
                     actionId == EditorInfo.IME_ACTION_SEND ||
                     actionId == EditorInfo.IME_ACTION_SEARCH ||
                     (event != null && event.getKeyCode() == KeyEvent.KEYCODE_ENTER && event.getAction() == KeyEvent.ACTION_DOWN))) {
                    nativeTextInputCommit(nativeHandle);
                    return true;
                }
                return false;
            }
        });
    }

    // Called from C++ AndroidHostPlatform::beginTextInput via JNI.
    public void hostBeginTextInput(final String text, final int selStart, final int selEnd, final int kind) {
        post(() -> {
            if (imeProxy == null) return;
            syncingIme = true;
            imeKind = kind;
            try {
                int variation = kind == TEXT_INPUT_PASSWORD ? InputType.TYPE_TEXT_VARIATION_PASSWORD
                    : kind == TEXT_INPUT_MULTILINE ? InputType.TYPE_TEXT_FLAG_MULTI_LINE : 0;
                imeProxy.setInputType(InputType.TYPE_CLASS_TEXT | variation);
                String safeText = text != null ? text : "";
                imeProxy.setText(safeText);
                int len = safeText.length();
                int s = Math.max(0, Math.min(selStart, len));
                int e = Math.max(s, Math.min(selEnd, len));
                imeProxy.setSelection(s, e);
            } finally {
                syncingIme = false;
            }
            imeProxy.requestFocus();
            InputMethodManager imm = (InputMethodManager) getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
            if (imm != null) {
                imm.showSoftInput(imeProxy, InputMethodManager.SHOW_IMPLICIT);
            }
        });
    }

    // Called from C++ AndroidHostPlatform::endTextInput via JNI.
    public void hostEndTextInput() {
        post(() -> {
            if (imeProxy == null) return;
            InputMethodManager imm = (InputMethodManager) getContext().getSystemService(Context.INPUT_METHOD_SERVICE);
            if (imm != null) {
                imm.hideSoftInputFromWindow(imeProxy.getWindowToken(), 0);
            }
            imeProxy.clearFocus();
            requestFocus();
        });
    }

    // Called from C++ AndroidHostPlatform::setTextInputSelection via JNI.
    public void hostSetTextInputSelection(final int selStart, final int selEnd) {
        post(() -> {
            if (imeProxy == null) return;
            syncingIme = true;
            try {
                int len = imeProxy.getText() != null ? imeProxy.getText().length() : 0;
                int s = Math.max(0, Math.min(selStart, len));
                int e = Math.max(s, Math.min(selEnd, len));
                imeProxy.setSelection(s, e);
            } finally {
                syncingIme = false;
            }
        });
    }

    // Called from C++ AndroidHostPlatform::setTextInputText via JNI.
    public void hostSetTextInputText(final String text, final int selStart, final int selEnd) {
        post(() -> {
            if (imeProxy == null) return;
            syncingIme = true;
            try {
                String safeText = text != null ? text : "";
                imeProxy.setText(safeText);
                int len = safeText.length();
                int s = Math.max(0, Math.min(selStart, len));
                int e = Math.max(s, Math.min(selEnd, len));
                imeProxy.setSelection(s, e);
            } finally {
                syncingIme = false;
            }
        });
    }

    // Exact Android Paint.measureText() for Roboto + Noto Sans CJK (called via JNI & cached in C++).
    public static float measureTextWidth(String text, float fontSizePts, int fontWeight) {
        if (text == null || text.isEmpty()) return 0.0f;
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG | Paint.LINEAR_TEXT_FLAG);
        paint.setTextSize(fontSizePts);
        paint.setTypeface(Typeface.create(Typeface.SANS_SERIF, fontWeight, false));
        return paint.measureText(text);
    }

    // Called from C++ text_atlas_android.cpp via JNI to rasterize crisp system CJK/Latin glyphs into R8 Atlas.
    public static byte[] rasterizeTextAlpha(
            String text, float fontSizePx, int fontWeight,
            int maxWidthPx, int align, int numLines, int scale100, int[] outDims) {
        if (text == null || text.isEmpty()) return null;
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.SUBPIXEL_TEXT_FLAG | Paint.LINEAR_TEXT_FLAG);
        paint.setHinting(Paint.HINTING_ON);
        paint.setColor(Color.WHITE);
        paint.setTextSize(fontSizePx);
        Typeface base = Typeface.SANS_SERIF;
        paint.setTypeface(Typeface.create(base, fontWeight, false));

        Paint.FontMetrics fm = paint.getFontMetrics();
        int w = Math.max(2, Math.min(maxWidthPx, (int) Math.ceil(paint.measureText(text)) + 4));
        int h = Math.max(2, (int) Math.ceil(fm.descent - fm.ascent) + 4);
        if (w > 1900) w = 1900;
        if (h > 400) h = 400;

        Bitmap bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ALPHA_8);
        Canvas canvas = new Canvas(bmp);
        canvas.drawText(text, 2.0f, -fm.ascent + 2.0f, paint);

        ByteBuffer buf = ByteBuffer.allocate(w * h);
        bmp.copyPixelsToBuffer(buf);
        bmp.recycle();

        outDims[0] = w;
        outDims[1] = h;
        return buf.array();
    }

    private String ensureSpvAssetsExtracted() throws Exception {
        File outDir = new File(getContext().getCacheDir(), "valdi_glass_spv");
        if (!outDir.exists()) outDir.mkdirs();
        String[] files = getContext().getAssets().list("spv");
        if (files != null) {
            byte[] buf = new byte[8192];
            for (String name : files) {
                File target = new File(outDir, name);
                try (InputStream in = getContext().getAssets().open("spv/" + name);
                     FileOutputStream out = new FileOutputStream(target)) {
                    int n;
                    while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                }
            }
        }
        return outDir.getAbsolutePath();
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {
        try {
            String spvDir = ensureSpvAssetsExtracted();
            float density = getResources().getDisplayMetrics().density;
            if (Build.VERSION.SDK_INT >= 30) {
                try {
                    holder.getSurface().setFrameRate(120.0f, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
                } catch (Throwable ignored) {}
            }
            nativeHandle = nativeCreate(
                holder.getSurface(), spvDir, rootComponentPath, propertiesJson,
                Math.max(1, getWidth()), Math.max(1, getHeight()), density
            );
            lastFrameNanos = 0L;
            reportInsets(getRootWindowInsets());
            reportReducedMotion();
            reportDarkMode(getResources().getConfiguration());
            if (nativeHandle != 0L) {
                Choreographer.getInstance().postFrameCallback(this);
                sensorManager = (SensorManager) getContext().getSystemService(Context.SENSOR_SERVICE);
                if (sensorManager != null) {
                    Sensor grav = sensorManager.getDefaultSensor(Sensor.TYPE_GRAVITY);
                    if (grav == null) grav = sensorManager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
                    if (grav != null) {
                        sensorManager.registerListener(this, grav, SensorManager.SENSOR_DELAY_UI);
                    }
                }
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    @Override
    public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
        if (Build.VERSION.SDK_INT >= 30 && holder != null && holder.getSurface() != null) {
            try {
                holder.getSurface().setFrameRate(120.0f, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
            } catch (Throwable ignored) {}
        }
        if (nativeHandle != 0L) {
            nativeResize(nativeHandle, Math.max(1, width), Math.max(1, height),
                         getResources().getDisplayMetrics().density);
            reportInsets(getRootWindowInsets());
        }
    }

    /** Reports whether animations are turned off in the system's settings, which is how Android says "less motion". */
    private void reportReducedMotion() {
        if (nativeHandle == 0L) return;
        float scale = Settings.Global.getFloat(
            getContext().getContentResolver(), Settings.Global.ANIMATOR_DURATION_SCALE, 1.0f);
        nativeSetReducedMotion(nativeHandle, scale == 0.0f);
    }

    /** The setting is changed in another app, so it can only be new when this window has focus again. */
    @Override
    public void onWindowFocusChanged(boolean hasWindowFocus) {
        super.onWindowFocusChanged(hasWindowFocus);
        if (hasWindowFocus) reportReducedMotion();
    }

    /** Reports whether the system is set to dark. */
    private void reportDarkMode(Configuration configuration) {
        if (nativeHandle == 0L) return;
        int night = configuration.uiMode & Configuration.UI_MODE_NIGHT_MASK;
        nativeSetDarkMode(nativeHandle, night == Configuration.UI_MODE_NIGHT_YES);
    }

    @Override
    protected void onConfigurationChanged(Configuration newConfig) {
        super.onConfigurationChanged(newConfig);
        reportDarkMode(newConfig);
    }

    /** Reports both system bar safe area and live software keyboard inset to EngineSession. */
    private void reportInsets(WindowInsets insets) {
        if (nativeHandle == 0L || insets == null) return;
        int[] origin = new int[2];
        getLocationInWindow(origin);
        android.view.View root = getRootView();
        int rightGap = root.getWidth() - (origin[0] + getWidth());
        int bottomGap = root.getHeight() - (origin[1] + getHeight());

        if (Build.VERSION.SDK_INT >= 30) {
            Insets sys = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            Insets ime = insets.getInsets(WindowInsets.Type.ime());
            nativeSetSafeArea(
                nativeHandle,
                Math.max(0, sys.top - origin[1]),
                Math.max(0, sys.right - rightGap),
                Math.max(0, sys.bottom - bottomGap),
                Math.max(0, sys.left - origin[0]));
            nativeSetKeyboardInset(nativeHandle, Math.max(0, ime.bottom - bottomGap));
        } else {
            nativeSetSafeArea(
                nativeHandle,
                Math.max(0, insets.getSystemWindowInsetTop() - origin[1]),
                Math.max(0, insets.getSystemWindowInsetRight() - rightGap),
                Math.max(0, insets.getSystemWindowInsetBottom() - bottomGap),
                Math.max(0, insets.getSystemWindowInsetLeft() - origin[0]));
        }
    }

    @Override
    public WindowInsets onApplyWindowInsets(WindowInsets insets) {
        WindowInsets applied = super.onApplyWindowInsets(insets);
        reportInsets(insets);
        return applied;
    }

    @Override
    public void surfaceDestroyed(SurfaceHolder holder) {
        if (sensorManager != null) {
            sensorManager.unregisterListener(this);
            sensorManager = null;
        }
        Choreographer.getInstance().removeFrameCallback(this);
        if (nativeHandle != 0L) {
            nativeDestroy(nativeHandle);
            nativeHandle = 0L;
        }
    }

    @Override
    public void doFrame(long frameTimeNanos) {
        if (nativeHandle == 0L) return;
        Trace.beginSection("VG.JavaDoFrame");
        float dt = (lastFrameNanos == 0L)
            ? (1.0f / 120.0f)
            : Math.max(0.001f, Math.min(0.05f, (frameTimeNanos - lastFrameNanos) * 1e-9f));
        lastFrameNanos = frameTimeNanos;
        nativeRenderFrame(nativeHandle, dt);
        Choreographer.getInstance().postFrameCallback(this);
        Trace.endSection();
    }

    @Override
    public void onSensorChanged(SensorEvent event) {
        if (nativeHandle == 0L || event.values == null || event.values.length < 2) return;
        reportGravity(event.values);
        if (activePointerId != MotionEvent.INVALID_POINTER_ID) return;
        if (android.os.SystemClock.uptimeMillis() - lastTouchReleaseMs < 550L) return;

        float nx = Math.max(0.05f, Math.min(0.95f, 0.5f - (event.values[0] / 9.81f) * 0.45f));
        float ny = Math.max(0.05f, Math.min(0.95f, 0.5f + ((event.values[1] - 4.5f) / 9.81f) * 0.45f));
        gyroLightX += (nx - gyroLightX) * 0.12f;
        gyroLightY += (ny - gyroLightY) * 0.12f;
        float qx = Math.round(gyroLightX * 96.0f) / 96.0f;
        float qy = Math.round(gyroLightY * 96.0f) / 96.0f;
        float dx = qx - sentGyroX;
        float dy = qy - sentGyroY;
        if (dx * dx + dy * dy < 0.0025f) return;
        sentGyroX = qx;
        sentGyroY = qy;
        nativeTouch(nativeHandle, 99, qx * Math.max(1, getWidth()), qy * Math.max(1, getHeight()), 0L);
    }

    /**
     * The sensor gives what holds the device up, in its own axes: x right, y up, z out of the screen. The
     * engine takes the pull of gravity, the opposite of that, in the axes of the screen as it is turned.
     */
    private void reportGravity(float[] up) {
        if (up.length < 3 || getDisplay() == null) return;
        float right, down;
        switch (getDisplay().getRotation()) {
            case Surface.ROTATION_90: right = up[1]; down = up[0]; break;
            case Surface.ROTATION_180: right = up[0]; down = -up[1]; break;
            case Surface.ROTATION_270: right = -up[1]; down = -up[0]; break;
            default: right = -up[0]; down = up[1]; break;
        }
        nativeGravity(nativeHandle, right, down, up[2]);
    }

    @Override
    public void onAccuracyChanged(Sensor sensor, int accuracy) {}

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        if (nativeHandle != 0L) {
            Trace.beginSection("VG.OnTouchEvent");
            try {
                int action = event.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    activePointerId = event.getPointerId(0);
                    nativeTouch(nativeHandle, MotionEvent.ACTION_DOWN, event.getX(0), event.getY(0), event.getEventTime());
                } else if (action == MotionEvent.ACTION_MOVE) {
                    int idx = event.findPointerIndex(activePointerId);
                    if (idx < 0) idx = 0;
                    nativeTouch(nativeHandle, MotionEvent.ACTION_MOVE,
                                event.getX(idx), event.getY(idx), event.getEventTime());
                } else if (action == MotionEvent.ACTION_POINTER_UP) {
                    int actionIdx = event.getActionIndex();
                    if (event.getPointerId(actionIdx) == activePointerId) {
                        nativeTouch(nativeHandle, MotionEvent.ACTION_UP,
                                    event.getX(actionIdx), event.getY(actionIdx), event.getEventTime());
                        activePointerId = MotionEvent.INVALID_POINTER_ID;
                        lastTouchReleaseMs = android.os.SystemClock.uptimeMillis();
                    }
                } else if (action == MotionEvent.ACTION_UP) {
                    int idx = event.findPointerIndex(activePointerId);
                    if (idx < 0) idx = 0;
                    nativeTouch(nativeHandle, MotionEvent.ACTION_UP,
                                event.getX(idx), event.getY(idx), event.getEventTime());
                    activePointerId = MotionEvent.INVALID_POINTER_ID;
                    lastTouchReleaseMs = android.os.SystemClock.uptimeMillis();
                } else if (action == MotionEvent.ACTION_CANCEL) {
                    nativeTouch(nativeHandle, MotionEvent.ACTION_CANCEL, event.getX(), event.getY(), event.getEventTime());
                    activePointerId = MotionEvent.INVALID_POINTER_ID;
                    lastTouchReleaseMs = android.os.SystemClock.uptimeMillis();
                }
                return true;
            } finally {
                Trace.endSection();
            }
        }
        return super.onTouchEvent(event);
    }

    private native long nativeCreate(Surface surface, String spvDir, String rootComponentPath, String propertiesJson, int pxW, int pxH, float density);
    private native boolean nativeSetPropertiesJson(long handle, String propertiesJson);
    private native void nativeResize(long handle, int pxW, int pxH, float density);
    private native void nativeSetSafeArea(long handle, int pxTop, int pxRight, int pxBottom, int pxLeft);
    private native void nativeSetKeyboardInset(long handle, int pxBottom);
    private native void nativeSetReducedMotion(long handle, boolean reduced);
    private native void nativeSetDarkMode(long handle, boolean dark);
    private native void nativeGravity(long handle, float x, float y, float z);
    private native void nativeTouch(long handle, int action, float pxX, float pxY, long eventTimeMs);
    private native void nativeTextInputUpdate(long handle, String text, int selStart, int selEnd, int compStart, int compEnd);
    private native boolean nativeTextInputCommit(long handle);
    private native void nativeTextInputCancel(long handle);
    private native void nativeRenderFrame(long handle, float dtSec);
    private native void nativeDestroy(long handle);
}
