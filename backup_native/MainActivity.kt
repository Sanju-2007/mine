package com.aura.app

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val LOCATION_CHANNEL = "com.aura.app/location"
    private var methodChannel: MethodChannel? = null
    
    private val locationReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent == null) return
            
            when (intent.action) {
                "com.aura.app.LOCATION_UPDATE" -> {
                    val payload = mapOf(
                        "latitude" to intent.getDoubleExtra("latitude", 0.0),
                        "longitude" to intent.getDoubleExtra("longitude", 0.0),
                        "accuracy" to intent.getFloatExtra("accuracy", 0.0f).toDouble(),
                        "speed" to intent.getFloatExtra("speed", 0.0f).toDouble(),
                        "heading" to intent.getFloatExtra("bearing", 0.0f).toDouble(),
                        "altitude" to intent.getDoubleExtra("altitude", 0.0),
                        "timestamp" to intent.getLongExtra("timestamp", 0L),
                        "batteryPercentage" to intent.getIntExtra("batteryPercentage", 100),
                        "isCharging" to intent.getBooleanExtra("isCharging", false)
                    )
                    methodChannel?.invokeMethod("onLocationUpdate", payload)
                }
                "com.aura.app.SERVICE_STOPPED" -> {
                    methodChannel?.invokeMethod("onServiceStopped", null)
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOCATION_CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "startTracking" -> {
                    val background = call.argument<Boolean>("background") ?: false
                    startLocationService(background)
                    result.success(true)
                }
                "stopTracking" -> {
                    stopLocationService()
                    result.success(true)
                }
                "checkDndAccess" -> {
                    result.success(hasDndAccess())
                }
                "requestDndAccess" -> {
                    requestDndAccess()
                    result.success(true)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun startLocationService(background: Boolean) {
        val intent = Intent(this, LocationForegroundService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    private fun stopLocationService() {
        val intent = Intent(this, LocationForegroundService::class.java)
        stopService(intent)
    }

    private fun hasDndAccess(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            return notificationManager.isNotificationPolicyAccessGranted
        }
        return true
    }

    private fun requestDndAccess() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            if (!hasDndAccess()) {
                val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                startActivity(intent)
            }
        }
    }

    override fun onStart() {
        super.onStart()
        val filter = IntentFilter().apply {
            addAction("com.aura.app.LOCATION_UPDATE")
            addAction("com.aura.app.SERVICE_STOPPED")
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(locationReceiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(locationReceiver, filter)
        }
    }

    override fun onStop() {
        super.onStop()
        unregisterReceiver(locationReceiver)
    }
}
