package com.valdiglass;

import android.app.Activity;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.view.Display;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;

public class MainActivity extends Activity {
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
        requestHighRefreshDisplayMode(w);
        glassView = new ValdiGlassSurfaceView(this);
        setContentView(glassView);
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
