package com.visokolov.bikespotnyc

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val destinationChannelName = "com.visokolov.bikespotnyc/incoming_destination"
    private var destinationChannel: MethodChannel? = null
    private var pendingDestination: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingDestination = extractDestination(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, destinationChannelName)
        channel.setMethodCallHandler { call, result ->
            if (call.method == "consumeInitialDestination") {
                val value = pendingDestination
                pendingDestination = null
                result.success(value)
            } else {
                result.notImplemented()
            }
        }
        destinationChannel = channel
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractDestination(intent) ?: return
        val channel = destinationChannel
        if (channel != null) {
            channel.invokeMethod("onDestinationShared", payload)
        } else {
            pendingDestination = payload
        }
    }

    private fun extractDestination(intent: Intent?): String? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_SEND -> {
                val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
                val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim()
                when {
                    !subject.isNullOrEmpty() && !text.isNullOrEmpty() && !text.contains(subject) ->
                        "$subject\n$text"
                    !text.isNullOrEmpty() -> text
                    !subject.isNullOrEmpty() -> subject
                    else -> null
                }
            }
            Intent.ACTION_VIEW -> intent.dataString?.trim()?.takeIf { it.isNotEmpty() }
            else -> null
        }
    }
}
