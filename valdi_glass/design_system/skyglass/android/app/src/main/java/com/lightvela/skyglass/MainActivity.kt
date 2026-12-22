package com.lightvela.skyglass

import android.app.Activity
import android.content.ComponentCallbacks
import android.content.Context
import android.content.ContextWrapper
import android.graphics.Color
import android.os.Bundle
import android.provider.Settings
import android.widget.FrameLayout
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.snap.valdi.RenderBackend
import com.snap.valdi.ValdiRuntimeManager
import com.snap.valdi.ValdiTweaks
import com.snap.valdi.utils.ValdiMarshaller
import com.snap.valdi.callable.ValdiFunction
import com.snap.valdi.support.SupportValdiRuntimeManager
import com.snap.valdi.views.ValdiRootView

private class PreviewRuntimeContext(base: Context) : ContextWrapper(base) {
    override fun getApplicationContext(): Context = this

    @Suppress("DEPRECATION")
    override fun registerComponentCallbacks(callback: ComponentCallbacks?) {
        // The vendored Valdi runtime registers its memory observer before its field is initialized.
        if (callback != null) baseContext.registerComponentCallbacks(callback)
    }

    @Suppress("DEPRECATION")
    override fun unregisterComponentCallbacks(callback: ComponentCallbacks?) {
        if (callback != null) baseContext.unregisterComponentCallbacks(callback)
    }
}

class MainActivity : Activity() {
    private lateinit var sky: SkySurface
    private lateinit var controls: ValdiRootView
    private lateinit var runtimeManager: ValdiRuntimeManager
    private var safeTop = 0f
    private var safeBottom = 0f
    private val sceneChanged = object : ValdiFunction {
        override fun perform(marshaller: ValdiMarshaller): Boolean {
            val json = marshaller.getString(0)
            runOnUiThread { if (!isDestroyed) sky.update(json) }
            return false
        }
    }

    private fun viewModel() = mapOf(
        "safeAreaTop" to safeTop,
        "safeAreaBottom" to safeBottom,
        "reduceMotion" to (Settings.Global.getFloat(contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f),
        "onSceneChange" to sceneChanged,
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = Color.TRANSPARENT
        WindowCompat.getInsetsController(window, window.decorView).isAppearanceLightNavigationBars = false

        System.loadLibrary("vela_valdi")
        runtimeManager = SupportValdiRuntimeManager.createWithSupportLibs(
            PreviewRuntimeContext(applicationContext), ValdiTweaks(renderBackend = RenderBackend.ANDROID),
        )
        val runtime = runtimeManager.mainRuntime
        sky = SkySurface(this)
        controls = ValdiRootView(this)
        controls.setBackgroundColor(Color.TRANSPARENT)

        val root = FrameLayout(this)
        root.addView(sky, FrameLayout.LayoutParams(-1, -1))
        root.addView(controls, FrameLayout.LayoutParams(-1, -1))
        runtime.inflateViewAsync(
            controls, "Skyglass@skyglass_preview/src/Skyglass", viewModel(), null, null, null,
        )
        ViewCompat.setOnApplyWindowInsetsListener(root) { _, insets ->
            val safe = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            val density = resources.displayMetrics.density
            if (safeTop != safe.top / density || safeBottom != safe.bottom / density) {
                safeTop = safe.top / density
                safeBottom = safe.bottom / density
                controls.setViewModelUntyped(viewModel())
            }
            insets
        }
        setContentView(root)
    }

    override fun onResume() {
        super.onResume()
        sky.onResume()
    }

    override fun onPause() {
        sky.onPause()
        super.onPause()
    }

    override fun onDestroy() {
        controls.destroy()
        super.onDestroy()
    }
}
