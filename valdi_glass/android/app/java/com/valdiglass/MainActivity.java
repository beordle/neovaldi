package com.valdiglass;

import android.app.Activity;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.view.Display;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.widget.EditText;
import android.widget.FrameLayout;

public class MainActivity extends Activity {
    private static final String ROOT_COMPONENT = "Showroom@valdi_tsx_app/src/showroom/Showroom";
    private static final String PROPERTIES = "{\"title\":\"NeoValdi Android\"}";

    private ValdiGlassSurfaceView glassView;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Window w = getWindow();
        w.setStatusBarColor(Color.parseColor("#F2F2F7"));
        w.setNavigationBarColor(Color.parseColor("#F2F2F7"));
        w.getDecorView().setSystemUiVisibility(
            View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        );
        // EngineSession drives keyboard avoidance via WindowInsets.Type.ime() -> setKeyboardInset().
        w.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING |
                           WindowManager.LayoutParams.SOFT_INPUT_STATE_HIDDEN);
        requestHighRefreshDisplayMode(w);

        FrameLayout root = new FrameLayout(this);
        glassView = new ValdiGlassSurfaceView(this, ROOT_COMPONENT, PROPERTIES);
        root.addView(glassView, new FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        ));

        // Single hidden OS IME proxy owned by the unified host.
        EditText imeProxy = new EditText(this);
        imeProxy.setAlpha(0.0f);
        imeProxy.setBackground(null);
        imeProxy.setSingleLine(true);
        FrameLayout.LayoutParams imeLp = new FrameLayout.LayoutParams(1, 1, Gravity.TOP | Gravity.START);
        imeLp.leftMargin = -100;
        imeLp.topMargin = -100;
        root.addView(imeProxy, imeLp);

        glassView.attachImeProxy(imeProxy);
        setContentView(root);
    }

    @Override
    protected void onResume() {
        super.onResume();
        requestHighRefreshDisplayMode(getWindow());
    }

    private void requestHighRefreshDisplayMode(Window w) {
        if (w == null || Build.VERSION.SDK_INT < 23) return;
        try {
            Display display = (Build.VERSION.SDK_INT >= 30)
                ? getDisplay()
                : getWindowManager().getDefaultDisplay();
            if (display == null) return;
            Display.Mode current = display.getMode();
            Display.Mode[] modes = display.getSupportedModes();
            if (current == null || modes == null) return;

            int targetW = current.getPhysicalWidth();
            int targetH = current.getPhysicalHeight();
            Display.Mode best = current;
            for (Display.Mode m : modes) {
                if (m.getPhysicalWidth() == targetW && m.getPhysicalHeight() == targetH) {
                    if (m.getRefreshRate() > best.getRefreshRate()) {
                        best = m;
                    }
                }
            }
            if (best.getModeId() != current.getModeId()) {
                WindowManager.LayoutParams lp = w.getAttributes();
                lp.preferredDisplayModeId = best.getModeId();
                w.setAttributes(lp);
            }
        } catch (Throwable ignored) {}
    }
}
