package com.dhun.app

import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val widgetChannel = "com.dhun.app/widget"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "updateWidget") {
                    val title = call.argument<String>("title") ?: "Tap to play music"
                    val artist = call.argument<String>("artist") ?: "VYBEON Music"
                    val isPlaying = call.argument<Boolean>("isPlaying") ?: false
                    DhunWidgetProvider.saveAndRefresh(this, title, artist, isPlaying)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
