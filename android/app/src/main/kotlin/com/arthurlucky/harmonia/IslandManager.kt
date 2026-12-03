package com.arthurlucky.harmonia

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.PixelFormat
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.util.LruCache
import android.view.Gravity
import android.view.KeyEvent
import android.view.WindowManager
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Owns the Dynamic Island overlay window.
 *
 * The overlay is a `TYPE_APPLICATION_OVERLAY` window ("display over other
 * apps"), so it needs the user's permission and lives for as long as the
 * process does, which the audio service keeps alive during playback. All state
 * is pushed from Dart ([configure], [update], [hide]); the manager decides
 * whether the window should be on screen at all.
 *
 * Transport buttons go out as media key events, which Android routes to the
 * `audio_service` media session. That works even when no Dart code is
 * reachable from the overlay.
 */
class IslandManager private constructor(private val app: Context) : IslandView.Callbacks {

    private val main = Handler(Looper.getMainLooper())
    private val windowManager = app.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val audioManager = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val io = Executors.newSingleThreadExecutor()
    private val artworkCache = object : LruCache<String, Bitmap>(8) {}

    private var view: IslandView? = null
    private var params: WindowManager.LayoutParams? = null
    private var config = IslandConfig()
    private var state: IslandState? = null
    private var foreground = false
    private var idleHidden = false

    /** Hides the island a while after playback is paused. */
    private val idleHide = Runnable {
        idleHidden = true
        reconcile()
    }

    // ---------------------------------------------------------------- public

    fun canDraw(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(app)

    fun configure(map: Map<*, *>) {
        main.post {
            config = IslandConfig(
                enabled = map["enabled"] as? Boolean ?: false,
                preset = map["preset"] as? String ?: "iphone",
                style = map["style"] as? String ?: "classic",
                onlyBackground = map["onlyBackground"] as? Boolean ?: true,
                showLyrics = map["showLyrics"] as? Boolean ?: true,
                offsetDp = (map["offsetDp"] as? Number)?.toInt() ?: 6,
                scale = (map["scale"] as? Number)?.toFloat() ?: 1f,
            )
            reconcile()
        }
    }

    fun update(map: Map<*, *>) {
        main.post {
            val next = IslandState(
                title = map["title"] as? String ?: "",
                artist = map["artist"] as? String ?: "",
                artworkUrl = map["artworkUrl"] as? String,
                playing = map["playing"] as? Boolean ?: false,
                positionMs = (map["positionMs"] as? Number)?.toLong() ?: 0L,
                durationMs = (map["durationMs"] as? Number)?.toLong() ?: 0L,
                speed = (map["speed"] as? Number)?.toFloat() ?: 1f,
                lyric = map["lyric"] as? String ?: "",
                accent = (map["accent"] as? Number)?.toInt() ?: 0,
            )
            val previousUrl = state?.artworkUrl
            state = next

            main.removeCallbacks(idleHide)
            if (next.playing) {
                idleHidden = false
            } else {
                main.postDelayed(idleHide, IDLE_HIDE_MS)
            }
            if (next.artworkUrl != previousUrl) loadArtwork(next.artworkUrl)
            reconcile()
        }
    }

    fun hide() {
        main.post {
            state = null
            main.removeCallbacks(idleHide)
            reconcile()
        }
    }

    /** Called by the activity so the island can step aside while the app is open. */
    fun setForeground(value: Boolean) {
        main.post {
            foreground = value
            reconcile()
        }
    }

    // ------------------------------------------------------------- windowing

    private fun reconcile() {
        val current = state
        val show = config.enabled &&
            current != null &&
            canDraw() &&
            !(config.onlyBackground && foreground) &&
            !idleHidden
        if (!show || current == null) {
            removeView()
            return
        }

        val island = view ?: createView() ?: return
        island.setArtwork(current.artworkUrl?.let { artworkCache.get(it) })
        island.apply(config, current)

        val layout = params
        if (layout != null) {
            val y = yOffset()
            if (layout.y != y) {
                layout.y = y
                runCatching { windowManager.updateViewLayout(island, layout) }
            }
        }
    }

    private fun yOffset(): Int {
        val density = app.resources.displayMetrics.density
        val extra = if (config.style == "floating") 4 else 0
        return ((config.offsetDp + extra) * density).toInt()
    }

    private fun createView(): IslandView? {
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
        val layout = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            y = yOffset()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
        val island = IslandView(app, this)
        return try {
            windowManager.addView(island, layout)
            view = island
            params = layout
            island
        } catch (error: Throwable) {
            Log.e(TAG, "Could not add the island overlay", error)
            null
        }
    }

    private fun removeView() {
        val island = view ?: return
        runCatching { windowManager.removeView(island) }
        view = null
        params = null
    }

    // --------------------------------------------------------------- artwork

    private fun loadArtwork(url: String?) {
        if (url.isNullOrBlank()) {
            view?.setArtwork(null)
            return
        }
        artworkCache.get(url)?.let {
            view?.setArtwork(it)
            return
        }
        io.execute {
            val bitmap = runCatching { download(url) }.getOrNull() ?: return@execute
            artworkCache.put(url, bitmap)
            main.post {
                if (state?.artworkUrl == url) {
                    view?.setArtwork(bitmap)
                }
            }
        }
    }

    private fun download(url: String): Bitmap? {
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = 8000
        connection.readTimeout = 8000
        return try {
            connection.inputStream.use { stream ->
                val source = BitmapFactory.decodeStream(stream) ?: return null
                val side = minOf(source.width, source.height)
                val square = Bitmap.createBitmap(
                    source,
                    (source.width - side) / 2,
                    (source.height - side) / 2,
                    side,
                    side,
                )
                if (side > ARTWORK_PX) {
                    Bitmap.createScaledBitmap(square, ARTWORK_PX, ARTWORK_PX, true)
                } else {
                    square
                }
            }
        } finally {
            connection.disconnect()
        }
    }

    // ------------------------------------------------------ view callbacks

    override fun onPrevious() = sendKey(KeyEvent.KEYCODE_MEDIA_PREVIOUS)

    override fun onPlayPause() = sendKey(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)

    override fun onNext() = sendKey(KeyEvent.KEYCODE_MEDIA_NEXT)

    override fun onOpenLyrics() {
        PlatformBridge.pendingLaunchAction = ACTION_LYRICS
        val intent = Intent(app, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra(PlatformBridge.EXTRA_ACTION, ACTION_LYRICS)
        }
        runCatching { app.startActivity(intent) }
            .onFailure { Log.w(TAG, "Could not open the app from the island", it) }
    }

    private fun sendKey(code: Int) {
        audioManager.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        audioManager.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
    }

    companion object {
        private const val TAG = "HarmoniaIsland"
        private const val IDLE_HIDE_MS = 20_000L
        private const val ARTWORK_PX = 160
        const val ACTION_LYRICS = "lyrics"

        @Volatile
        private var instance: IslandManager? = null

        fun get(context: Context): IslandManager =
            instance ?: synchronized(this) {
                instance ?: IslandManager(context.applicationContext).also { instance = it }
            }
    }
}
