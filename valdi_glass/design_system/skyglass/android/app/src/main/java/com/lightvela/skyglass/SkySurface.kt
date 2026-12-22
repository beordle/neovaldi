package com.lightvela.skyglass

import android.content.Context
import android.opengl.GLES30.*
import android.opengl.GLSurfaceView
import android.os.SystemClock
import android.view.Choreographer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.exp
import org.json.JSONObject

private data class Scene(
    val width: Float = 0f,
    val height: Float = 0f,
    val phase: Float = 1f,
    val wind: Float = 12f,
    val playing: Boolean = false,
    val refraction: Boolean = true,
    val panes: FloatArray = FloatArray(12),
    val effect: FloatArray = FloatArray(4),
    val pulse: Int = 0,
    val immediatePhase: Boolean = false,
    val reduceMotion: Boolean = false,
    val pulseStarted: Long = 0L,
) {
    companion object {
        fun decode(json: String): Scene {
            val objectValue = JSONObject(json)
            val size = objectValue.getJSONArray("size")
            val panes = objectValue.getJSONArray("panes")
            return Scene(
                size.getDouble(0).toFloat().coerceAtLeast(1f), size.getDouble(1).toFloat().coerceAtLeast(1f),
                objectValue.getDouble("phase").toFloat().coerceIn(0f, 2f),
                objectValue.getDouble("wind").toFloat().coerceIn(0f, 36f),
                objectValue.getBoolean("playing"), objectValue.getBoolean("refraction"),
                FloatArray(12) { index -> panes.getJSONArray(index / 4).getDouble(index % 4).toFloat() },
                FloatArray(4) { index -> objectValue.optJSONArray("effect")?.optDouble(index, 0.0)?.toFloat() ?: 0f },
                objectValue.optInt("pulse"),
                objectValue.optBoolean("immediatePhase"),
                objectValue.optBoolean("reduceMotion"),
            )
        }
    }
}

internal class SkySurface(context: Context) : GLSurfaceView(context) {
    private val renderer = SkyRenderer(context)
    private var running = false
    private var queued = false
    private var settleUntil = 0L
    private var lastDraw = 0L
    private val choreographer = Choreographer.getInstance()
    private val ticker = object : Choreographer.FrameCallback {
        override fun doFrame(time: Long) {
            queued = false
            if (!running) return
            if (time - lastDraw >= 32_000_000L) {
                lastDraw = time
                requestRender()
            }
            if ((renderer.scene.playing && renderer.scene.wind > 0f) || SystemClock.uptimeMillis() < settleUntil) wake()
        }
    }

    init {
        setEGLContextClientVersion(3)
        preserveEGLContextOnPause = true
        setRenderer(renderer)
        renderMode = RENDERMODE_WHEN_DIRTY
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    fun update(json: String) {
        val scene = Scene.decode(json)
        val previous = renderer.scene
        val newPulse = scene.pulse != previous.pulse
        if ((!scene.immediatePhase && scene.phase != previous.phase) || (newPulse && !scene.reduceMotion)) {
            settleUntil = SystemClock.uptimeMillis() + if (newPulse) 1100 else 950
        }
        renderer.scene = scene.copy(pulseStarted = if (newPulse) System.nanoTime() else previous.pulseStarted)
        requestRender()
        wake()
    }

    override fun onResume() {
        super.onResume()
        running = true
        wake()
    }

    override fun onPause() {
        running = false
        choreographer.removeFrameCallback(ticker)
        queued = false
        super.onPause()
    }

    private fun wake() {
        if (running && !queued) {
            queued = true
            choreographer.postFrameCallback(ticker)
        }
    }
}

private class Program(vertex: String, fragment: String) {
    val id = glCreateProgram()
    private val uniforms = mutableMapOf<String, Int>()

    init {
        val vertexShader = compile(GL_VERTEX_SHADER, vertex)
        val fragmentShader = compile(GL_FRAGMENT_SHADER, fragment)
        glAttachShader(id, vertexShader)
        glAttachShader(id, fragmentShader)
        glLinkProgram(id)
        val valid = IntArray(1)
        glGetProgramiv(id, GL_LINK_STATUS, valid, 0)
        check(valid[0] != 0) { glGetProgramInfoLog(id) }
        glDeleteShader(vertexShader)
        glDeleteShader(fragmentShader)
    }

    fun uniform(name: String) = uniforms.getOrPut(name) { glGetUniformLocation(id, name) }

    private fun compile(kind: Int, code: String): Int {
        val shader = glCreateShader(kind)
        glShaderSource(shader, code)
        glCompileShader(shader)
        val valid = IntArray(1)
        glGetShaderiv(shader, GL_COMPILE_STATUS, valid, 0)
        check(valid[0] != 0) { glGetShaderInfoLog(shader) }
        return shader
    }
}

private class SkyRenderer(private val context: Context) : GLSurfaceView.Renderer {
    @Volatile var scene = Scene()
    private lateinit var sky: Program
    private lateinit var glass: Program
    private val framebuffer = IntArray(1)
    private val texture = IntArray(1)
    private var width = 0
    private var height = 0
    private var skyWidth = 0
    private var skyHeight = 0
    private var phase = 1f
    private var drift = 0f
    private var lastFrame = 0L
    private fun shader(name: String) = context.assets.open("skyglass/$name").bufferedReader().use { it.readText() }

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        val vertex = shader("fullscreen.vert")
        sky = Program(vertex, shader("sky.frag"))
        glass = Program(vertex, shader("glass.frag"))
        glGenTextures(1, texture, 0)
        glGenFramebuffers(1, framebuffer, 0)
        glBindTexture(GL_TEXTURE_2D, texture[0])
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        this.width = width
        this.height = height
        skyWidth = (width * 0.42f).toInt().coerceAtLeast(1)
        skyHeight = (height * 0.42f).toInt().coerceAtLeast(1)
        glBindTexture(GL_TEXTURE_2D, texture[0])
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, skyWidth, skyHeight, 0, GL_RGBA, GL_UNSIGNED_BYTE, null)
        glBindFramebuffer(GL_FRAMEBUFFER, framebuffer[0])
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, texture[0], 0)
        check(glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE)
        glBindFramebuffer(GL_FRAMEBUFFER, 0)
    }

    override fun onDrawFrame(gl: GL10?) {
        if (width <= 0 || height <= 0) return
        val state = scene
        val now = System.nanoTime()
        val seconds = if (lastFrame == 0L) 0f else ((now - lastFrame) / 1e9f).coerceIn(0f, 0.08f)
        lastFrame = now
        if (state.playing) drift += seconds * state.wind * 0.0018f
        phase = if (state.immediatePhase || state.reduceMotion) state.phase
            else phase + (state.phase - phase) * (1f - exp(-8f * seconds))

        val logicalWidth = if (state.width > 0) state.width else width.toFloat()
        val logicalHeight = if (state.height > 0) state.height else height.toFloat()
        glBindFramebuffer(GL_FRAMEBUFFER, framebuffer[0])
        glViewport(0, 0, skyWidth, skyHeight)
        glUseProgram(sky.id)
        glUniform4f(sky.uniform("scene"), logicalWidth, logicalHeight, phase, drift)
        glDrawArrays(GL_TRIANGLES, 0, 3)

        glBindFramebuffer(GL_FRAMEBUFFER, 0)
        glViewport(0, 0, width, height)
        glUseProgram(glass.id)
        glActiveTexture(GL_TEXTURE0)
        glBindTexture(GL_TEXTURE_2D, texture[0])
        glUniform1i(glass.uniform("skyTexture"), 0)
        glUniform2f(glass.uniform("size"), logicalWidth, logicalHeight)
        glUniform4fv(glass.uniform("panes[0]"), 3, state.panes, 0)
        glUniform1f(glass.uniform("refraction"), if (state.refraction) 1f else 0f)
        val kind = state.effect[0]
        val amount = if (kind == 2f) {
            if (state.reduceMotion) 0.35f else (now - state.pulseStarted) / 1e9f
        } else state.effect[3]
        glUniform4f(glass.uniform("effect"), kind, state.effect[1], state.effect[2], amount)
        glDrawArrays(GL_TRIANGLES, 0, 3)
    }
}
