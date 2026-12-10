package com.libraryfocus.library_focus

import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * يفرّق بين قفل الشاشة (ما يحرق الجلسة) والخروج لتطبيق ثاني (يحرق الجلسة).
 */
class MainActivity : FlutterActivity() {
    @Volatile
    private var lockedSinceReset = false

    private val screenOffReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == Intent.ACTION_SCREEN_OFF) lockedSinceReset = true
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerReceiver(screenOffReceiver, IntentFilter(Intent.ACTION_SCREEN_OFF))

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "library_focus/screen_state")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isLockedNow" -> result.success(isLockedNow())
                    "wasLockedSinceReset" -> result.success(lockedSinceReset)
                    "resetLockFlag" -> {
                        lockedSinceReset = isLockedNow()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isLockedNow(): Boolean {
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        return !power.isInteractive || keyguard.isKeyguardLocked
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(screenOffReceiver)
        } catch (_: IllegalArgumentException) {
        }
        super.onDestroy()
    }
}
