package com.arthurlucky.harmonia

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
class StreamBridge(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {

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
                val cached = cache[videoId]
                if (cached != null && cached.expiresAt > System.currentTimeMillis()) {
                    result.success(cached.payload)
                    return
                }
                io.execute {
                    try {
                        val payload = resolveAudio(videoId)
                        val expiresAt = payload["expiresAt"] as Long
                        cache[videoId] = Cached(expiresAt, payload)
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
                call.argument<String>("videoId")?.let(cache::remove)
                result.success(null)
            }
            "clearCache" -> {
                cache.clear()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun resolveAudio(videoId: String): Map<String, Any> {
        ensureInitialized()
        val extractor = ServiceList.YouTube.getStreamExtractor(watchUrl(videoId))
        // fetchPage() + audioStreams is enough for playback; it skips the
        // related-video and comment requests that StreamInfo.getInfo performs.
        extractor.fetchPage()
        val audio = extractor.audioStreams
        if (audio.isEmpty()) {
            throw IOException("YouTube returned no audio streams for $videoId")
        }
        val chosen = pickAudio(audio)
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
        )
    }

    private fun pickAudio(all: List<AudioStream>): AudioStream {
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
        // AAC in an MP4 container is the most portable choice on Android and lets us
        // cache it with an honest `.m4a` extension.
        val mp4 = original
            .filter { it.format?.mimeType?.contains("mp4", ignoreCase = true) == true }
            .ifEmpty { original }
        return mp4.maxByOrNull { it.averageBitrate }
            ?: original.maxByOrNull { it.averageBitrate }
            ?: playable.first()
    }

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
