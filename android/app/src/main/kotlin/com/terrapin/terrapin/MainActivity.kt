package com.terrapin.terrapin

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "terrapin/share"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "initialShare") {
                    result.success(sharePayload(intent))
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val engine = flutterEngine ?: return
        val payload = sharePayload(intent) ?: return
        MethodChannel(engine.dartExecutor.binaryMessenger, channelName)
            .invokeMethod("shared", payload)
    }

    private fun sharePayload(intent: Intent?): HashMap<String, String>? {
        if (intent?.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (!type.startsWith("text/")) return null
        val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: ""
        val title = intent.getStringExtra(Intent.EXTRA_SUBJECT)
            ?: intent.getStringExtra(Intent.EXTRA_TITLE)
            ?: ""
        if (text.isEmpty() && title.isEmpty()) return null
        return hashMapOf("title" to title, "text" to text, "url" to "")
    }
}
