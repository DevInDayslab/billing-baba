package com.billingbaba.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var screenOffReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Tells the app lock when the phone goes to sleep.
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "billing_baba/device_lock",
        )
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                channel.invokeMethod("deviceSlept", null)
            }
        }
        registerReceiver(receiver, IntentFilter(Intent.ACTION_SCREEN_OFF))
        screenOffReceiver = receiver
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        screenOffReceiver?.let { unregisterReceiver(it) }
        screenOffReceiver = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
