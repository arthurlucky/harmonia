package com.arthurlucky.harmonia

import android.content.Context
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import org.schabi.newpipe.extractor.NewPipe
import org.schabi.newpipe.extractor.ServiceList
import org.schabi.newpipe.extractor.downloader.Downloader
import org.schabi.newpipe.extractor.downloader.Request
import org.schabi.newpipe.extractor.downloader.Response
import org.schabi.newpipe.extractor.exceptions.ReCaptchaException
import org.schabi.newpipe.extractor.services.youtube.YoutubeParsingHelper
import org.schabi.newpipe.extractor.stream.AudioStream
import org.schabi.newpipe.extractor.stream.AudioTrackType
import org.schabi.newpipe.extractor.stream.DeliveryMethod

/**
 * Resolves YouTube audio streams through NewPipe Extractor.
 *
 * This is the same extraction stack used by mature Android music clients: NewPipe
 * performs the signature and `n`-parameter deciphering that raw InnerTube clients
 * cannot do without a JavaScript runtime, then hands us a progressive URL plus the
 * `User-Agent` that URL was minted for. Sending that exact header is what stops
 * YouTube from answering 403 or throttling playback after the first megabyte.
 */
class StreamBridge(
    messenger: BinaryMessenger,
    private val context: Context,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL)
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newFixedThreadPool(3)
    private val cache = ConcurrentHashMap<String, Cached>()

    @Volatile
    private var initialized = false

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "resolveAudio" -> {
                val videoId = call.argument<String>("videoId")?.trim()
                if (videoId.isNullOrEmpty()) {
                    result.error("bad_args", "videoId is required", null)
                    return
                }
                // Dart resolves "auto" against the network and sends a concrete tier:
                // "low", "mid" or "high".
                val quality = call.argument<String>("quality") ?: QUALITY_HIGH
                val cacheKey = "$videoId|$quality"
                val cached = cache[cacheKey]
                if (cached != null && cached.expiresAt > System.currentTimeMillis()) {
                    result.success(cached.payload)
                    return
                }
                io.execute {
                    try {
                        val payload = resolveAudio(videoId, quality)
                        val expiresAt = payload["expiresAt"] as Long
                        cache[cacheKey] = Cached(expiresAt, payload)
                        main.post { runCatching { result.success(payload) } }
                    } catch (error: Throwable) {
                        Log.e(TAG, "resolveAudio($videoId) failed", error)
                        main.post {
                            runCatching {
                                result.error(
                                    "resolve_failed",
                                    error.message ?: error.javaClass.simpleName,
                                    error.javaClass.name,
                                )
                            }
                        }
                    }
                }
            }
            "invalidate" -> {
                call.argument<String>("videoId")?.let { id ->
                    cache.keys.removeAll { it.startsWith("$id|") }
                }
                result.success(null)
            }
            "isMetered" -> result.success(isMetered())
            "clearCache" -> {
                cache.clear()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun resolveAudio(videoId: String, quality: String): Map<String, Any> {
        ensureInitialized()
        val extractor = ServiceList.YouTube.getStreamExtractor(watchUrl(videoId))
        // fetchPage() + audioStreams is enough for playback; it skips the
        // related-video and comment requests that StreamInfo.getInfo performs.
        extractor.fetchPage()
        val audio = extractor.audioStreams
        if (audio.isEmpty()) {
            throw IOException("YouTube returned no audio streams for $videoId")
        }
        val chosen = pickAudio(audio, quality)
        val url = chosen.content
        if (url.isBlank()) {
            throw IOException("The selected audio stream has no URL")
        }
        Log.d(
            TAG,
            "$videoId: itag=${chosen.itag} mime=${chosen.format?.mimeType} " +
                "bitrate=${chosen.averageBitrate}",
        )
        return mapOf(
            "url" to url,
            "itag" to chosen.itag,
            "mimeType" to (chosen.format?.mimeType ?: "audio/mp4"),
            "bitrate" to chosen.averageBitrate,
            "headers" to headersFor(url),
            "expiresAt" to expiresAt(url),
            "source" to "newpipe:${chosen.itag}",
            "quality" to quality,
        )
    }

    /** True on mobile data or any network the user has marked as metered. */
    private fun isMetered(): Boolean = runCatching {
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        manager?.isActiveNetworkMetered ?: false
    }.getOrDefault(false)

    private fun pickAudio(all: List<AudioStream>, quality: String): AudioStream {
        val playable = all.filter {
            it.content.isNotBlank() && !it.content.contains("manifest.googlevideo.com")
        }
        if (playable.isEmpty()) {
            throw IOException("No playable audio stream")
        }
        // Progressive HTTP URLs can be handed to any player without a DASH/HLS manifest.
        val progressive = playable
            .filter { it.deliveryMethod == DeliveryMethod.PROGRESSIVE_HTTP }
            .ifEmpty { playable }
        // Dynamic range compression makes music quieter; prefer the untouched mix.
        val clean = progressive
            .filterNot { isDrcUrl(it.content) }
            .ifEmpty { progressive }
        val original = clean
            .filter { it.audioTrackType == AudioTrackType.ORIGINAL }
            .ifEmpty { clean }
        // Rank what is left by bitrate (kbps) and pick the rung for the requested
        // quality: lowest for "low", the best one at or under ~128 kbps for "mid",
        // the highest for "high".
        val ranked = original
            .filter { it.averageBitrate > 0 }
            .sortedBy { it.averageBitrate }
        if (ranked.isEmpty()) {
            return original.firstOrNull { isMp4(it) } ?: original.first()
        }
        val target = when (quality) {
            QUALITY_LOW -> ranked.first()
            QUALITY_MID -> ranked.lastOrNull { it.averageBitrate <= MID_TIER_MAX_KBPS } ?: ranked.first()
            else -> ranked.last()
        }
        // AAC in an MP4 container is the most portable choice on Android and lets
        // us cache it with an honest `.m4a` extension, so among renditions within
        // a few percent of the target bitrate, prefer it.
        val tolerance = maxOf(4, (target.averageBitrate * 0.08).toInt())
        return ranked
            .filter { abs(it.averageBitrate - target.averageBitrate) <= tolerance }
            .firstOrNull { isMp4(it) }
            ?: target
    }

    private fun isMp4(stream: AudioStream): Boolean =
        stream.format?.mimeType?.contains("mp4", ignoreCase = true) == true

    private fun isDrcUrl(url: String): Boolean =
        Uri.parse(url).getQueryParameter("xtags")?.contains("drc=1") == true

    private fun headersFor(url: String): Map<String, String> {
        val agent = runCatching {
            val localization = NewPipe.getPreferredLocalization()
            when {
                YoutubeParsingHelper.isAndroidStreamingUrl(url) ->
                    YoutubeParsingHelper.getAndroidUserAgent(localization)
                YoutubeParsingHelper.isIosStreamingUrl(url) ->
                    YoutubeParsingHelper.getIosUserAgent(localization)
                YoutubeParsingHelper.isVisionOsStreamingUrl(url) ->
                    YoutubeParsingHelper.getVisionOsUserAgent(localization)
                else -> null
            }
        }.getOrNull()
        return if (!agent.isNullOrBlank()) {
            mapOf(HEADER_USER_AGENT to agent)
        } else {
            mapOf(
                HEADER_USER_AGENT to BROWSER_USER_AGENT,
                HEADER_ORIGIN to WEB_ORIGIN,
                HEADER_REFERER to "$WEB_ORIGIN/",
            )
        }
    }

    private fun expiresAt(url: String): Long {
        val seconds = runCatching {
            Uri.parse(url).getQueryParameter("expire")?.toLongOrNull()
        }.getOrNull()
        val now = System.currentTimeMillis()
        val absolute = if (seconds != null && seconds > 0) {
            seconds * 1000
        } else {
            now + DEFAULT_TTL_MS
        }
        return (absolute - EXPIRY_MARGIN_MS).coerceAtLeast(now + EXPIRY_MARGIN_MS)
    }

    @Synchronized
    private fun ensureInitialized() {
        if (initialized) return
        NewPipe.init(OkHttpDownloader())
        initialized = true
    }

    private fun watchUrl(videoId: String) = "https://www.youtube.com/watch?v=$videoId"

    private data class Cached(val expiresAt: Long, val payload: Map<String, Any>)

    private class OkHttpDownloader : Downloader() {
        private val client = OkHttpClient.Builder()
            .connectTimeout(20L, TimeUnit.SECONDS)
            .readTimeout(30L, TimeUnit.SECONDS)
            .followRedirects(true)
            .build()

        override fun execute(request: Request): Response {
            val builder = okhttp3.Request.Builder()
                .method(request.httpMethod(), request.dataToSend()?.toRequestBody())
                .url(request.url())
            request.headers().forEach { (name, values) ->
                values.forEach { builder.addHeader(name, it) }
            }
            if (request.headers().keys.none { it.equals(StreamBridge.HEADER_USER_AGENT, ignoreCase = true) }) {
                builder.header(StreamBridge.HEADER_USER_AGENT, StreamBridge.BROWSER_USER_AGENT)
            }
            client.newCall(builder.build()).execute().use { response ->
                if (response.code == StreamBridge.HTTP_TOO_MANY_REQUESTS) {
                    throw ReCaptchaException("reCaptcha challenge requested", request.url())
                }
                return Response(
                    response.code,
                    response.message,
                    response.headers.toMultimap(),
                    response.body?.string().orEmpty(),
                    response.request.url.toString(),
                )
            }
        }
    }

    companion object {
        const val CHANNEL = "com.arthurlucky.harmonia/streams"

        private const val QUALITY_LOW = "low"
        private const val QUALITY_MID = "mid"
        private const val QUALITY_HIGH = "high"

        /** Bitrate (kbps) up to which a stream counts as the "mid" quality rung. */
        private const val MID_TIER_MAX_KBPS = 132

        private const val TAG = "HarmoniaStreams"

        private const val DEFAULT_TTL_MS = 4L * 60 * 60 * 1000
        private const val EXPIRY_MARGIN_MS = 20L * 60 * 1000
        const val HTTP_TOO_MANY_REQUESTS = 429
        const val HEADER_USER_AGENT = "User-Agent"
        private const val HEADER_ORIGIN = "Origin"
        private const val HEADER_REFERER = "Referer"
        private const val WEB_ORIGIN = "https://www.youtube.com"
        const val BROWSER_USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
                "(KHTML, like Gecko) Chrome/138.0.0.0 Safari/537.36"
    }
}
