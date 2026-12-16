package com.atlantiko.atlantiko

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var flutterVisible = false
    private var windowFocused = false
    private var splashRemoved = Build.VERSION.SDK_INT < Build.VERSION_CODES.S
    private var visibilityResult: MethodChannel.Result? = null
    private var startupChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splash ->
                // Do not run the Dart reveal beneath Android's native overlay.
                splash.remove()
                splashRemoved = true
                notifyWhenVisible()
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        startupChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.atlantiko/startup"
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "waitUntilVisible") {
                    visibilityResult?.error("superseded", "Another visibility request replaced this one", null)
                    visibilityResult = result
                    notifyWhenVisible()
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        flutterVisible = true
        notifyWhenVisible()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        windowFocused = hasFocus
        notifyWhenVisible()
    }

    private fun notifyWhenVisible() {
        if (flutterVisible && windowFocused && splashRemoved) {
            visibilityResult?.success(null)
            visibilityResult = null
        }
    }

    override fun onDestroy() {
        visibilityResult?.error("activity_destroyed", "Startup activity was destroyed", null)
        visibilityResult = null
        startupChannel?.setMethodCallHandler(null)
        startupChannel = null
        super.onDestroy()
    }
}
