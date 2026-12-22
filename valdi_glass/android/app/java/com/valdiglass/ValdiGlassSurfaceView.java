package com.valdiglass;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Trace;
import android.view.Choreographer;
import android.view.MotionEvent;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;

public class ValdiGlassSurfaceView extends SurfaceView
        implements SurfaceHolder.Callback, Choreographer.FrameCallback, SensorEventListener {

    static {
        System.loadLibrary("valdi_glass_android");
    }

    private long nativeHandle = 0L;
    private long lastFrameNanos = 0L;
    private SensorManager sensorManager = null;
    private float gyroLightX = 0.5f;
    private float gyroLightY = 0.45f;
    private float sentGyroX = 0.5f;
    private float sentGyroY = 0.45f;
    private int activePointerId = MotionEvent.INVALID_POINTER_ID;
    private long lastTouchReleaseMs = 0L;

    public ValdiGlassSurfaceView(Context context) {
        super(context);
        getHolder().addCallback(this);
        setFocusable(true);
        setFocusableInTouchMode(true);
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

    private String loadJsBundleAsset() throws Exception {
        StringBuilder sb = new StringBuilder(300_000);
        try (InputStream in = getContext().getAssets().open("valdi_gallery_jscore.js");
             BufferedReader br = new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8))) {
            char[] cbuf = new char[8192];
            int n;
            while ((n = br.read(cbuf)) > 0) sb.append(cbuf, 0, n);
        }
        return sb.toString();
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {
        try {
            String spvDir = ensureSpvAssetsExtracted();
            String jsBundle = loadJsBundleAsset();
            float density = getResources().getDisplayMetrics().density;
            if (android.os.Build.VERSION.SDK_INT >= 30) {
                try {
                    holder.getSurface().setFrameRate(120.0f, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
                } catch (Throwable ignored) {}
            }
            nativeHandle = nativeCreate(
                holder.getSurface(), spvDir, jsBundle,
                Math.max(1, getWidth()), Math.max(1, getHeight()), density
            );
            lastFrameNanos = 0L;
            reportSafeArea();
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
        if (android.os.Build.VERSION.SDK_INT >= 30 && holder != null && holder.getSurface() != null) {
            try {
                holder.getSurface().setFrameRate(120.0f, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
            } catch (Throwable ignored) {}
        }
        if (nativeHandle != 0L) {
            nativeResize(nativeHandle, Math.max(1, width), Math.max(1, height),
                         getResources().getDisplayMetrics().density);
            reportSafeArea();
        }
    }

    /** Tells the engine which edges of this view the system bars and cutouts cover. */
    private void reportSafeArea() {
        android.view.WindowInsets insets = getRootWindowInsets();
        if (nativeHandle == 0L || insets == null) return;
        int[] origin = new int[2];
        getLocationInWindow(origin);
        android.view.View root = getRootView();
        int rightGap = root.getWidth() - (origin[0] + getWidth());
        int bottomGap = root.getHeight() - (origin[1] + getHeight());
        nativeSetSafeArea(
            nativeHandle,
            Math.max(0, insets.getSystemWindowInsetTop() - origin[1]),
            Math.max(0, insets.getSystemWindowInsetRight() - rightGap),
            Math.max(0, insets.getSystemWindowInsetBottom() - bottomGap),
            Math.max(0, insets.getSystemWindowInsetLeft() - origin[0]));
    }

    @Override
    public android.view.WindowInsets onApplyWindowInsets(android.view.WindowInsets insets) {
        android.view.WindowInsets applied = super.onApplyWindowInsets(insets);
        reportSafeArea();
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
        // Pause gyro injection during active touch drag & inertial scroll cooldown so hand tremor never breaks Compositor3L!
        if (activePointerId != MotionEvent.INVALID_POINTER_ID) return;
        if (android.os.SystemClock.uptimeMillis() - lastTouchReleaseMs < 550L) return;

        // Normalized Gyroscope / Gravity -> Global Specular Light Source (pointer_uv) with deadzone & 1/256 quantization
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
                // Coalesce high-rate (240Hz~360Hz) touch move bursts to latest hardware-timestamped sample:
                // prevents 6-10x per-frame Yoga/JS queue flooding while preserving exact kernel getEventTime()!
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

    private native long nativeCreate(Surface surface, String spvDir, String jsBundle, int pxW, int pxH, float density);
    private native void nativeResize(long handle, int pxW, int pxH, float density);
    private native void nativeSetSafeArea(long handle, int pxTop, int pxRight, int pxBottom, int pxLeft);
    private native void nativeTouch(long handle, int action, float pxX, float pxY, long eventTimeMs);
    private native void nativeImeCommit(long handle, String text);
    private native void nativeImeMarked(long handle, String text);
    private native void nativeEditCommand(long handle, String cmd, String payload);
    private native void nativeRenderFrame(long handle, float dtSec);
    private native void nativeDestroy(long handle);
}
