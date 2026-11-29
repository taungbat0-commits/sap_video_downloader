package com.ngashein.dl

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var ytDlpBridge: YtDlpBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val bridge = YtDlpBridge(applicationContext)
        ytDlpBridge = bridge

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            YtDlpBridge.CHANNEL
        ).setMethodCallHandler { call, result ->
            bridge.onMethodCall(call, result)
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            YtDlpBridge.PROGRESS_CHANNEL
        ).setStreamHandler(bridge)
    }

    override fun onDestroy() {
        ytDlpBridge?.dispose()
        ytDlpBridge = null
        super.onDestroy()
    }
}
