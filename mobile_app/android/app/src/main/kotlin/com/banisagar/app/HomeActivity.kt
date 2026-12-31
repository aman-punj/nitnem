package com.banisagar.app

import android.content.Context
import android.media.AudioManager
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class HomeActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ICON_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "setIcon") {
                    val name = call.arguments as? String
                    if (name != null && AppIcon.request(applicationContext, name)) {
                        result.success(null)
                    } else {
                        result.error("INVALID_ICON", "Unknown icon name: $name", null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onStop() {
        super.onStop()
        // Switch only out of sight and with no audio playing, because some
        // phones restart the app when its icon changes.
        if (!isChangingConfigurations) {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            if (audioManager?.isMusicActive == false) {
                AppIcon.apply(applicationContext)
            }
        }
    }

    companion object {
        private const val ICON_CHANNEL = "com.banisagar.app/app_icon"
    }
}
