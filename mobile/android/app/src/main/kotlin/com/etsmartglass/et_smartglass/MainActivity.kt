package com.etsmartglass.et_smartglass

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var device: MethodChannel? = null
    private var camera: AndroidCamera? = null
    private var speech: AndroidSpeech? = null
    private var offlineScene: AndroidOfflineScene? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        speech = AndroidSpeech(this, messenger)
        camera = AndroidCamera(this, messenger)
        offlineScene = AndroidOfflineScene(messenger)
        device = MethodChannel(messenger, "et_smartglass/android_device").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "sdkInt") result.success(Build.VERSION.SDK_INT)
                else result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        device?.setMethodCallHandler(null)
        device = null
        camera?.close()
        camera = null
        speech?.close()
        speech = null
        offlineScene?.close()
        offlineScene = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
