package com.arthurlucky.harmonia

import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // NewPipe-backed stream extraction, shared with the Dart resolver.
        StreamBridge(flutterEngine.dartExecutor.binaryMessenger)
    }
}
