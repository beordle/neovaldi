package com.valdiglass

import android.content.Context
import android.util.AttributeSet
import android.view.Choreographer
import android.view.MotionEvent
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import java.io.File

/**
 * Drop-in Android 10+ (API 29+) Vulkan 1.1 + QuickJS Apple 26 Liquid Glass SurfaceView.
 * Runs the unmodified 21-Control Valdi TSX Style Lab (valdi_gallery_jscore.js)
 * at native 90/120Hz via Choreographer — Zero-Skia, Zero-WebView, Zero-JIT.
 */
class ValdiGlassSurfaceView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
) : SurfaceView(context, attrs), SurfaceHolder.Callback, Choreographer.FrameCallback {

    companion object {
        init {
            System.loadLibrary("valdi_glass_android")
        }
    }

    private var nativeHandle: Long = 0L
    private var lastFrameNanos: Long = 0L

    init {
        holder.addCallback(this)
        isFocusable = true
        isFocusableInTouchMode = true
    }

    private fun ensureSpvAssetsExtracted(): String {
        val outDir = File(context.cacheDir, "valdi_glass_spv")
        if (!outDir.exists()) outDir.mkdirs()
        val files = context.assets.list("spv") ?: emptyArray()
        for (name in files) {
            val target = File(outDir, name)
            if (!target.exists()) {
                context.assets.open("spv/$name").use { input ->
                    target.outputStream().use { output -> input.copyTo(output) }
                }
            }
        }
        return outDir.absolutePath
    }

    private fun loadJsBundleAsset(): String {
        return context.assets.open("valdi_gallery_jscore.js").bufferedReader().use { it.readText() }
    }

    override fun surfaceCreated(holder: SurfaceHolder) {
        val spvDir = ensureSpvAssetsExtracted()
        val jsBundle = loadJsBundleAsset()
        val density = resources.displayMetrics.density
        nativeHandle = nativeCreate(
            holder.surface, spvDir, jsBundle,
            width.coerceAtLeast(1), height.coerceAtLeast(1), density
        )
        lastFrameNanos = 0L
        Choreographer.getInstance().postFrameCallback(this)
    }

    override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
        if (nativeHandle != 0L) {
            nativeResize(nativeHandle, width, height, resources.displayMetrics.density)
        }
    }

    override fun surfaceDestroyed(holder: SurfaceHolder) {
        Choreographer.getInstance().removeFrameCallback(this)
        if (nativeHandle != 0L) {
            nativeDestroy(nativeHandle)
            nativeHandle = 0L
        }
    }

    override fun doFrame(frameTimeNanos: Long) {
        if (nativeHandle == 0L) return
        val dt = if (lastFrameNanos == 0L) (1.0f / 120.0f)
        else ((frameTimeNanos - lastFrameNanos) * 1e-9f).coerceIn(0.001f, 0.05f)
        lastFrameNanos = frameTimeNanos
        nativeRenderFrame(nativeHandle, dt)
        Choreographer.getInstance().postFrameCallback(this)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (nativeHandle != 0L) {
            nativeTouch(nativeHandle, event.actionMasked, event.x, event.y)
            return true
        }
        return super.onTouchEvent(event)
    }

    fun commitImeText(text: String) {
        if (nativeHandle != 0L) nativeImeCommit(nativeHandle, text)
    }

    fun setMarkedImeText(text: String) {
        if (nativeHandle != 0L) nativeImeMarked(nativeHandle, text)
    }

    fun sendEditCommand(cmd: String, payload: String = "") {
        if (nativeHandle != 0L) nativeEditCommand(nativeHandle, cmd, payload)
    }

    private external fun nativeCreate(
        surface: Surface, spvDir: String, jsBundle: String,
        pxW: Int, pxH: Int, density: Float
    ): Long
    private external fun nativeResize(handle: Long, pxW: Int, pxH: Int, density: Float)
    private external fun nativeTouch(handle: Long, action: Int, pxX: Float, pxY: Float)
    private external fun nativeImeCommit(handle: Long, text: String)
    private external fun nativeImeMarked(handle: Long, text: String)
    private external fun nativeEditCommand(handle: Long, cmd: String, payload: String)
    private external fun nativeRenderFrame(handle: Long, dtSec: Float)
    private external fun nativeDestroy(handle: Long)
}
