package com.arthurlucky.harmonia

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.os.SystemClock
import android.text.TextPaint
import android.text.TextUtils
import android.view.MotionEvent
import android.view.View
import android.view.animation.PathInterpolator
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.sin

/** Visual settings pushed from Dart (`AppSettings.island*`). */
data class IslandConfig(
    val enabled: Boolean = false,
    val preset: String = "iphone",
    val style: String = "classic",
    val onlyBackground: Boolean = true,
    val showLyrics: Boolean = true,
    val offsetDp: Int = 6,
    val scale: Float = 1f,
)

/** What is playing, pushed from Dart. [receivedAt] anchors position extrapolation. */
data class IslandState(
    val title: String = "",
    val artist: String = "",
    val artworkUrl: String? = null,
    val playing: Boolean = false,
    val positionMs: Long = 0,
    val durationMs: Long = 0,
    val speed: Float = 1f,
    val lyric: String = "",
    val accent: Int = 0,
    val receivedAt: Long = SystemClock.elapsedRealtime(),
)

/**
 * The Dynamic Island overlay, drawn directly on a [Canvas].
 *
 * One view morphs between a small pill (cover + sound wave) and an expanded
 * card (title, artist, current lyric line, progress, transport controls).
 * [progress] runs 0 → 1 between the two and drives both the measured size and
 * what is drawn, so the transition is a single animation.
 *
 * Drawing by hand keeps the overlay self-contained: no layout files, no
 * resources, and it works from a service context without a theme.
 */
class IslandView(
    context: Context,
    private val callbacks: Callbacks,
) : View(context) {

    interface Callbacks {
        fun onPrevious()
        fun onPlayPause()
        fun onNext()
        fun onOpenLyrics()
    }

    private val density = resources.displayMetrics.density
    private fun dp(value: Float) = value * density

    private var config = IslandConfig()
    private var state = IslandState()
    private var artwork: Bitmap? = null

    private var expanded = false
    private var progress = 0f
    private var animator: ValueAnimator? = null

    private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = dp(1f)
        color = 0x33FFFFFF
    }
    private val imagePaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val coverPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val iconPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
    private val iconStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        color = Color.WHITE
        strokeCap = Paint.Cap.ROUND
    }
    private val wavePaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val titlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        typeface = Typeface.DEFAULT_BOLD
    }
    private val artistPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        color = MUTED
        typeface = Typeface.DEFAULT_BOLD
    }
    private val lyricPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        typeface = Typeface.DEFAULT_BOLD
    }
    private val timePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFB0B0BA.toInt() }

    private val shape = Path()
    private val scratch = Path()
    private val artRect = RectF()
    private val srcRect = Rect()
    private val barRect = RectF()

    private val prevHit = RectF()
    private val playHit = RectF()
    private val nextHit = RectF()
    private val lyricsHit = RectF()

    private val autoCollapse = Runnable { setExpanded(false) }

    private val ticker = object : Runnable {
        override fun run() {
            if (!isAttachedToWindow) return
            invalidate()
            if (state.playing) postDelayed(this, if (progress > 0.5f) 250L else 80L)
        }
    }

    // ------------------------------------------------------------------ api

    fun apply(newConfig: IslandConfig, newState: IslandState) {
        config = newConfig
        state = newState
        restartTicker()
        requestLayout()
        invalidate()
    }

    fun setArtwork(bitmap: Bitmap?) {
        if (artwork === bitmap) return
        artwork = bitmap
        invalidate()
    }

    fun collapse() {
        if (expanded) setExpanded(false)
    }

    // ------------------------------------------------------------ lifecycle

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        restartTicker()
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(ticker)
        removeCallbacks(autoCollapse)
        animator?.cancel()
        super.onDetachedFromWindow()
    }

    private fun restartTicker() {
        removeCallbacks(ticker)
        if (isAttachedToWindow && state.playing) post(ticker)
    }

    // --------------------------------------------------------------- sizing

    /** A dimension in dp, multiplied by the user's size setting. */
    private fun u(value: Float) = dp(value) * config.scale

    private fun showLyricLine() = config.showLyrics && config.preset != "minimal"

    private fun collapsedWidth() = u(128f)
    private fun collapsedHeight() = u(36f)
    private fun expandedWidth() =
        min(u(330f), resources.displayMetrics.widthPixels - dp(24f))

    private fun expandedHeight() = u(
        when {
            config.preset == "minimal" -> 116f
            showLyricLine() -> 152f
            else -> 136f
        },
    )

    private fun lerp(a: Float, b: Float, t: Float) = a + (b - a) * t

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(
            lerp(collapsedWidth(), expandedWidth(), progress).toInt(),
            lerp(collapsedHeight(), expandedHeight(), progress).toInt(),
        )
    }

    private fun setExpanded(value: Boolean) {
        expanded = value
        removeCallbacks(autoCollapse)
        if (value) postDelayed(autoCollapse, AUTO_COLLAPSE_MS)
        animator?.cancel()
        animator = ValueAnimator.ofFloat(progress, if (value) 1f else 0f).apply {
            duration = 380
            interpolator = PathInterpolator(0.32f, 0.72f, 0f, 1f)
            addUpdateListener {
                progress = it.animatedValue as Float
                requestLayout()
                invalidate()
            }
            start()
        }
        restartTicker()
    }

    // -------------------------------------------------------------- drawing

    override fun onDraw(canvas: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        buildShape(w, h)
        drawBackground(canvas, w, h)

        canvas.save()
        canvas.clipPath(shape)
        if (progress < 0.55f) drawCollapsed(canvas, w, h, 1f - progress / 0.55f)
        if (progress > 0.4f) drawExpanded(canvas, w, h, ((progress - 0.4f) / 0.6f).coerceIn(0f, 1f))
        canvas.restore()

        if (config.preset == "glass") canvas.drawPath(shape, strokePaint)
    }

    private fun buildShape(w: Float, h: Float) {
        val classic = config.style == "classic"
        val top = lerp(if (classic) 0f else u(18f), u(32f), progress)
        val bottom = lerp(if (classic) u(20f) else u(18f), u(32f), progress)
        shape.reset()
        artRect.set(0f, 0f, w, h)
        shape.addRoundRect(
            artRect,
            floatArrayOf(top, top, top, top, bottom, bottom, bottom, bottom),
            Path.Direction.CW,
        )
    }

    private fun drawBackground(canvas: Canvas, w: Float, h: Float) {
        when (config.preset) {
            "glass" -> {
                bgPaint.shader = null
                bgPaint.color = 0xCC1E1E26.toInt()
            }
            "colorful" -> {
                val base = if (state.accent != 0) state.accent else 0xFF8C6BFF.toInt()
                val hsv = FloatArray(3)
                Color.colorToHSV(base, hsv)
                hsv[1] = hsv[1].coerceIn(0.35f, 0.85f)
                hsv[2] = 0.38f
                val light = Color.HSVToColor(hsv)
                hsv[2] = 0.10f
                val dark = Color.HSVToColor(hsv)
                bgPaint.shader = LinearGradient(0f, 0f, w, h, light, dark, Shader.TileMode.CLAMP)
            }
            else -> {
                bgPaint.shader = null
                bgPaint.color = Color.BLACK
            }
        }
        canvas.drawPath(shape, bgPaint)
    }

    private fun accentColor(): Int =
        if (state.accent != 0) state.accent else DEFAULT_ACCENT

    private fun drawCollapsed(canvas: Canvas, w: Float, h: Float, alpha: Float) {
        val a = (alpha * 255).toInt().coerceIn(0, 255)
        val pad = u(12f)
        val art = u(24f)
        artRect.set(pad, (h - art) / 2, pad + art, (h + art) / 2)
        drawArtwork(canvas, artRect, u(7f), a)
        drawWave(canvas, w - pad - u(10f), h / 2, a, 1f)
    }

    private fun drawExpanded(canvas: Canvas, w: Float, h: Float, alpha: Float) {
        val a = (alpha * 255).toInt().coerceIn(0, 255)
        val pad = u(18f)
        val art = u(52f)

        artRect.set(pad, pad - u(2f), pad + art, pad - u(2f) + art)
        drawArtwork(canvas, artRect, u(14f), a)

        val textX = pad + art + u(12f)
        val avail = w - pad - u(30f) - textX
        titlePaint.textSize = u(15.5f)
        titlePaint.alpha = a
        artistPaint.textSize = u(13f)
        artistPaint.alpha = a
        lyricPaint.textSize = u(12.5f)
        lyricPaint.alpha = a

        var y = pad + u(13f)
        canvas.drawText(fit(state.title, titlePaint, avail), textX, y, titlePaint)
        y += u(18f)
        canvas.drawText(fit(state.artist, artistPaint, avail), textX, y, artistPaint)
        if (showLyricLine() && state.lyric.isNotEmpty()) {
            y += u(18f)
            canvas.drawText(fit(state.lyric, lyricPaint, avail), textX, y, lyricPaint)
        }
        drawWave(canvas, w - pad - u(8f), pad + u(10f), a, 1f)

        if (config.preset != "minimal") drawProgress(canvas, w, pad, a)
        drawControls(canvas, w, h, pad, a)
    }

    private fun drawProgress(canvas: Canvas, w: Float, pad: Float, a: Int) {
        val position = currentPositionMs()
        val duration = state.durationMs
        val fraction = if (duration > 0) (position.toFloat() / duration).coerceIn(0f, 1f) else 0f
        val centerY = u(86f)

        timePaint.textSize = u(11f)
        timePaint.alpha = a
        canvas.drawText(format(position), pad, centerY + u(4f), timePaint)
        val remaining = if (duration > 0) "-" + format(duration - position) else "--:--"
        val remainingWidth = timePaint.measureText(remaining)
        canvas.drawText(remaining, w - pad - remainingWidth, centerY + u(4f), timePaint)

        val x0 = pad + u(36f)
        val x1 = w - pad - u(40f)
        val half = u(2f)
        trackPaint.color = Color.WHITE
        trackPaint.alpha = (a * 0.22f).toInt()
        barRect.set(x0, centerY - half, x1, centerY + half)
        canvas.drawRoundRect(barRect, half, half, trackPaint)
        trackPaint.alpha = a
        barRect.set(x0, centerY - half, x0 + (x1 - x0) * fraction, centerY + half)
        canvas.drawRoundRect(barRect, half, half, trackPaint)
    }

    private fun drawControls(canvas: Canvas, w: Float, h: Float, pad: Float, a: Int) {
        val cy = h - u(30f)
        val prevX = w * 0.30f
        val playX = w * 0.50f
        val nextX = w * 0.70f
        val lyricsX = w - pad - u(10f)
        val reach = u(26f)

        prevHit.set(prevX - reach, cy - reach, prevX + reach, cy + reach)
        playHit.set(playX - reach, cy - reach, playX + reach, cy + reach)
        nextHit.set(nextX - reach, cy - reach, nextX + reach, cy + reach)
        lyricsHit.set(lyricsX - reach, cy - reach, lyricsX + reach, cy + reach)

        iconPaint.alpha = a
        iconStroke.alpha = a
        val s = u(11f)

        // previous: bar on the left, triangle pointing left
        canvas.drawRect(prevX - s, cy - s, prevX - s + s * 0.28f, cy + s, iconPaint)
        scratch.reset()
        scratch.moveTo(prevX + s, cy - s)
        scratch.lineTo(prevX - s * 0.55f, cy)
        scratch.lineTo(prevX + s, cy + s)
        scratch.close()
        canvas.drawPath(scratch, iconPaint)

        // play / pause
        val big = u(14f)
        if (state.playing) {
            val barW = big * 0.5f
            canvas.drawRoundRect(
                playX - big * 0.85f, cy - big, playX - big * 0.85f + barW, cy + big,
                barW * 0.25f, barW * 0.25f, iconPaint,
            )
            canvas.drawRoundRect(
                playX + big * 0.85f - barW, cy - big, playX + big * 0.85f, cy + big,
                barW * 0.25f, barW * 0.25f, iconPaint,
            )
        } else {
            scratch.reset()
            scratch.moveTo(playX - big * 0.7f, cy - big)
            scratch.lineTo(playX + big, cy)
            scratch.lineTo(playX - big * 0.7f, cy + big)
            scratch.close()
            canvas.drawPath(scratch, iconPaint)
        }

        // next: triangle pointing right, bar on the right
        scratch.reset()
        scratch.moveTo(nextX - s, cy - s)
        scratch.lineTo(nextX + s * 0.55f, cy)
        scratch.lineTo(nextX - s, cy + s)
        scratch.close()
        canvas.drawPath(scratch, iconPaint)
        canvas.drawRect(nextX + s - s * 0.28f, cy - s, nextX + s, cy + s, iconPaint)

        // lyrics: speech bubble with two lines
        iconStroke.strokeWidth = u(1.6f)
        iconStroke.alpha = (a * 0.75f).toInt()
        val bw = u(11f)
        val bh = u(9f)
        barRect.set(lyricsX - bw, cy - bh, lyricsX + bw, cy + bh)
        canvas.drawRoundRect(barRect, u(4f), u(4f), iconStroke)
        canvas.drawLine(lyricsX - bw * 0.5f, cy - u(2.5f), lyricsX + bw * 0.5f, cy - u(2.5f), iconStroke)
        canvas.drawLine(lyricsX - bw * 0.5f, cy + u(2.5f), lyricsX + bw * 0.15f, cy + u(2.5f), iconStroke)
    }

    private fun drawArtwork(canvas: Canvas, rect: RectF, radius: Float, alpha: Int) {
        val bitmap = artwork
        if (bitmap != null && !bitmap.isRecycled) {
            scratch.reset()
            scratch.addRoundRect(rect, radius, radius, Path.Direction.CW)
            canvas.save()
            canvas.clipPath(scratch)
            imagePaint.alpha = alpha
            srcRect.set(0, 0, bitmap.width, bitmap.height)
            canvas.drawBitmap(bitmap, srcRect, rect, imagePaint)
            canvas.restore()
        } else {
            coverPaint.shader = LinearGradient(
                rect.left, rect.top, rect.right, rect.bottom,
                0xFFD25CF0.toInt(), 0xFF3B82F6.toInt(), Shader.TileMode.CLAMP,
            )
            coverPaint.alpha = alpha
            canvas.drawRoundRect(rect, radius, radius, coverPaint)
        }
    }

    /** Four bars that bounce while music plays and rest low when it is paused. */
    private fun drawWave(canvas: Canvas, rightX: Float, centerY: Float, alpha: Int, size: Float) {
        wavePaint.color = accentColor()
        wavePaint.alpha = alpha
        val barW = u(2.6f) * size
        val gap = u(2.8f) * size
        val maxH = u(15f) * size
        val t = SystemClock.uptimeMillis() / 1000f
        var x = rightX - (barW * 4 + gap * 3)
        for (i in 0 until 4) {
            val level = if (state.playing) 0.3f + 0.7f * abs(sin(t * 3.2f + i * 1.25f)) else 0.28f
            val bh = maxH * level
            barRect.set(x, centerY - bh / 2, x + barW, centerY + bh / 2)
            canvas.drawRoundRect(barRect, barW / 2, barW / 2, wavePaint)
            x += barW + gap
        }
    }

    private fun fit(text: String, paint: TextPaint, width: Float): String =
        TextUtils.ellipsize(text, paint, width.coerceAtLeast(0f), TextUtils.TruncateAt.END).toString()

    private fun currentPositionMs(): Long {
        val s = state
        var position = s.positionMs
        if (s.playing) {
            position += ((SystemClock.elapsedRealtime() - s.receivedAt) * s.speed).toLong()
        }
        if (s.durationMs > 0) position = position.coerceAtMost(s.durationMs)
        return position.coerceAtLeast(0L)
    }

    private fun format(ms: Long): String {
        val total = (ms / 1000).coerceAtLeast(0L)
        return "${total / 60}:${(total % 60).toString().padStart(2, '0')}"
    }

    // ---------------------------------------------------------------- touch

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> return true
            MotionEvent.ACTION_UP -> {
                handleTap(event.x, event.y)
                performClick()
                return true
            }
        }
        return super.onTouchEvent(event)
    }

    override fun performClick(): Boolean {
        super.performClick()
        return true
    }

    private fun handleTap(x: Float, y: Float) {
        if (!expanded) {
            setExpanded(true)
            return
        }
        when {
            prevHit.contains(x, y) -> callbacks.onPrevious()
            playHit.contains(x, y) -> callbacks.onPlayPause()
            nextHit.contains(x, y) -> callbacks.onNext()
            lyricsHit.contains(x, y) -> {
                callbacks.onOpenLyrics()
                setExpanded(false)
            }
            else -> setExpanded(false)
        }
        // Keep the card open a little longer after an interaction.
        if (expanded) {
            removeCallbacks(autoCollapse)
            postDelayed(autoCollapse, AUTO_COLLAPSE_MS)
        }
    }

    companion object {
        private const val AUTO_COLLAPSE_MS = 6000L
        private const val MUTED = 0xFF9C9CA6.toInt()
        private const val DEFAULT_ACCENT = 0xFFC084FC.toInt()
    }
}
