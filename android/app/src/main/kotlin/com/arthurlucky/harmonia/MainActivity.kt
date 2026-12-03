package com.arthurlucky.harmonia

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceActivity() {
    private var platform: PlatformBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        // NewPipe-backed stream extraction, shared with the Dart resolver.
        StreamBridge(messenger, applicationContext)
        // Volume, share, CSV files and the Dynamic Island overlay.
        platform = PlatformBridge(this, messenger)
        captureLaunchAction(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        captureLaunchAction(intent)
    }

    @Deprecated("Needed to receive the file picker and file save results.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (platform?.handleActivityResult(requestCode, resultCode, data) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onResume() {
        super.onResume()
        // The island steps aside while the app itself is on screen.
        IslandManager.get(this).setForeground(true)
    }

    override fun onPause() {
        IslandManager.get(this).setForeground(false)
        super.onPause()
    }

    override fun onDestroy() {
        platform?.detach()
        platform = null
        super.onDestroy()
    }

    /** Remembers an action (e.g. open lyrics) that Dart picks up on its next frame. */
    private fun captureLaunchAction(intent: Intent?) {
        val action = intent?.getStringExtra(PlatformBridge.EXTRA_ACTION) ?: return
        PlatformBridge.pendingLaunchAction = action
        intent.removeExtra(PlatformBridge.EXTRA_ACTION)
    }
}
