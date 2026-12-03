package com.arthurlucky.harmonia

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.database.ContentObserver
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import kotlin.math.roundToInt

/**
 * Android features that the Dart side reaches through
 * `com.arthurlucky.harmonia/system`: system media volume, the share sheet, the
 * output switcher, CSV file picking and saving (Storage Access Framework),
 * and the Dynamic Island overlay.
 *
 * Instances are tied to an activity so results of the file dialogs can be
 * delivered. [detach] must be called when that activity goes away; the engine
 * can outlive it, and the bridge then falls back to the application context
 * for fire-and-forget intents.
 */
class PlatformBridge(
    private var activity: Activity?,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val app: Context = activity!!.applicationContext
    private val channel = MethodChannel(messenger, CHANNEL)
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private val audio = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val island = IslandManager.get(app)

    private var volumeObserver: ContentObserver? = null
    private var pendingResult: MethodChannel.Result? = null
    private var pendingSaveContent: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun detach() {
        activity = null
        pendingResult = null
        pendingSaveContent = null
        stopVolumeUpdates()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getVolume" -> result.success(volumeFraction())
                "setVolume" -> {
                    setVolume((call.arguments as? Number)?.toDouble() ?: 0.0)
                    result.success(null)
                }
                "startVolumeUpdates" -> {
                    startVolumeUpdates()
                    result.success(null)
                }
                "stopVolumeUpdates" -> {
                    stopVolumeUpdates()
                    result.success(null)
                }
                "openOutputSwitcher" -> {
                    openOutputSwitcher()
                    result.success(null)
                }
                "shareText" -> {
                    shareText(call.argument<String>("text").orEmpty(), call.argument<String>("subject"))
                    result.success(null)
                }
                "pickTextFile" -> pickTextFile(result)
                "saveTextFile" -> saveTextFile(
                    call.argument<String>("name") ?: "harmonia.csv",
                    call.argument<String>("content").orEmpty(),
                    result,
                )
                "consumeLaunchAction" -> {
                    val action = pendingLaunchAction
                    pendingLaunchAction = null
                    result.success(action)
                }
                "islandCanDraw" -> result.success(island.canDraw())
                "islandRequestPermission" -> {
                    requestOverlayPermission()
                    result.success(null)
                }
                "islandConfigure" -> {
                    island.configure(call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
                    result.success(null)
                }
                "islandUpdate" -> {
                    island.update(call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
                    result.success(null)
                }
                "islandHide" -> {
                    island.hide()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Throwable) {
            Log.e(TAG, "${call.method} failed", error)
            result.error("platform_error", error.message ?: error.javaClass.simpleName, null)
        }
    }

    // ---------------------------------------------------------------- volume

    private fun volumeFraction(): Double {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) return 0.0
        return audio.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max
    }

    private fun setVolume(fraction: Double) {
        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        val target = (fraction.coerceIn(0.0, 1.0) * max).roundToInt().coerceIn(0, max)
        audio.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
    }

    /**
     * Mirrors hardware-button and notification-shade volume changes into the
     * Flutter slider. A content observer on system settings fires for every
     * volume change and needs no broadcast-receiver export flag.
     */
    private fun startVolumeUpdates() {
        if (volumeObserver != null) return
        val observer = object : ContentObserver(main) {
            override fun onChange(selfChange: Boolean) {
                channel.invokeMethod("volumeChanged", volumeFraction())
            }
        }
        app.contentResolver.registerContentObserver(Settings.System.CONTENT_URI, true, observer)
        volumeObserver = observer
    }

    private fun stopVolumeUpdates() {
        val observer = volumeObserver ?: return
        runCatching { app.contentResolver.unregisterContentObserver(observer) }
        volumeObserver = null
    }

    private fun openOutputSwitcher() {
        val primary = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            Intent(Settings.Panel.ACTION_VOLUME)
        } else {
            Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
        }
        if (!launch(primary)) launch(Intent(Settings.ACTION_SOUND_SETTINGS))
    }

    // ----------------------------------------------------------------- share

    private fun shareText(text: String, subject: String?) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            if (!subject.isNullOrBlank()) putExtra(Intent.EXTRA_SUBJECT, subject)
        }
        launch(Intent.createChooser(send, null))
    }

    // ----------------------------------------------------------------- files

    private fun pickTextFile(result: MethodChannel.Result) {
        val host = activity
        if (host == null || pendingResult != null) {
            result.error("busy", "No activity available or a dialog is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf(
                    "text/csv",
                    "text/comma-separated-values",
                    "application/csv",
                    "application/vnd.ms-excel",
                    "text/plain",
                    "application/octet-stream",
                ),
            )
        }
        pendingResult = result
        @Suppress("DEPRECATION")
        host.startActivityForResult(intent, REQUEST_PICK)
    }

    private fun saveTextFile(name: String, content: String, result: MethodChannel.Result) {
        val host = activity
        if (host == null || pendingResult != null) {
            result.error("busy", "No activity available or a dialog is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "text/csv"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        pendingResult = result
        pendingSaveContent = content
        @Suppress("DEPRECATION")
        host.startActivityForResult(intent, REQUEST_SAVE)
    }

    /** Called from `MainActivity.onActivityResult`. Returns true when handled. */
    fun handleActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK && requestCode != REQUEST_SAVE) return false
        val result = pendingResult ?: return true
        val content = pendingSaveContent
        pendingResult = null
        pendingSaveContent = null

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            // Cancelled: report "nothing" rather than an error.
            result.success(if (requestCode == REQUEST_SAVE) false else null)
            return true
        }

        io.execute {
            try {
                if (requestCode == REQUEST_PICK) {
                    val text = readText(uri)
                    main.post { result.success(text) }
                } else {
                    writeText(uri, content.orEmpty())
                    main.post { result.success(true) }
                }
            } catch (error: Throwable) {
                Log.e(TAG, "File dialog result failed", error)
                main.post {
                    result.error("file_error", error.message ?: error.javaClass.simpleName, null)
                }
            }
        }
        return true
    }

    private fun readText(uri: Uri): String {
        val bytes = app.contentResolver.openInputStream(uri)?.use { it.readBytes() }
            ?: throw IllegalStateException("Could not open the selected file")
        if (bytes.size > MAX_IMPORT_BYTES) {
            throw IllegalStateException("File is larger than 8 MB")
        }
        return String(bytes, Charsets.UTF_8)
    }

    private fun writeText(uri: Uri, content: String) {
        val stream = app.contentResolver.openOutputStream(uri, "wt")
            ?: throw IllegalStateException("Could not write to the selected location")
        stream.use { it.write(content.toByteArray(Charsets.UTF_8)) }
    }

    // ---------------------------------------------------------------- island

    private fun requestOverlayPermission() {
        val intent = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:${app.packageName}"),
        )
        launch(intent)
    }

    // --------------------------------------------------------------- helpers

    /** Starts [intent] from the activity when there is one, else from the app context. */
    private fun launch(intent: Intent): Boolean {
        return try {
            val host = activity
            if (host != null) {
                host.startActivity(intent)
            } else {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                app.startActivity(intent)
            }
            true
        } catch (error: Throwable) {
            Log.w(TAG, "Could not start $intent", error)
            false
        }
    }

    companion object {
        const val CHANNEL = "com.arthurlucky.harmonia/system"
        const val EXTRA_ACTION = "harmonia_action"

        private const val TAG = "HarmoniaSystem"
        private const val REQUEST_PICK = 4101
        private const val REQUEST_SAVE = 4102
        private const val MAX_IMPORT_BYTES = 8 * 1024 * 1024

        /** An action queued for Dart, such as "lyrics" from the Dynamic Island. */
        @Volatile
        var pendingLaunchAction: String? = null
    }
}
