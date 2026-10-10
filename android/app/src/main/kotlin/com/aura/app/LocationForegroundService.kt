package com.aura.app

import android.app.*
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import com.google.android.gms.location.*

class LocationForegroundService : Service() {
    private lateinit var fusedLocationClient: FusedLocationProviderClient
    private lateinit var locationCallback: LocationCallback
    
    private var authToken: String? = null
    private var uploadUrl: String? = null
    
    companion object {
        const val CHANNEL_ID = "aura_location_service"
        const val SOS_CHANNEL_ID = "aura_sos_alerts"
        const val NOTIFICATION_ID = 101
        const val ACTION_STOP = "com.aura.app.ACTION_STOP"
        const val ACTION_UPDATE_TOKEN = "com.aura.app.ACTION_UPDATE_TOKEN"
    }

    override fun onCreate() {
        super.onCreate()
        fusedLocationClient = LocationServices.getFusedLocationProviderClient(this)
        
        locationCallback = object : LocationCallback() {
            override fun onLocationResult(locationResult: LocationResult) {
                val lastLocation = locationResult.lastLocation ?: return
                
                // Get battery info
                val batteryStatus: Intent? = IntentFilter(Intent.ACTION_BATTERY_CHANGED).let { ifr ->
                    registerReceiver(null, ifr)
                }
                val level: Int = batteryStatus?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                val scale: Int = batteryStatus?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
                val batteryPct = if (level >= 0 && scale > 0) (level * 100 / scale.toFloat()).toInt() else 100
                val status: Int = batteryStatus?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
                val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL

                val intent = Intent("com.aura.app.LOCATION_UPDATE")
                intent.putExtra("latitude", lastLocation.latitude)
                intent.putExtra("longitude", lastLocation.longitude)
                intent.putExtra("accuracy", lastLocation.accuracy)
                intent.putExtra("speed", lastLocation.speed)
                intent.putExtra("bearing", lastLocation.bearing)
                intent.putExtra("altitude", lastLocation.altitude)
                intent.putExtra("timestamp", lastLocation.time)
                intent.putExtra("batteryPercentage", batteryPct)
                intent.putExtra("isCharging", isCharging)
                
                sendBroadcast(intent)
                uploadLocationDirectly(lastLocation, batteryPct, isCharging)
            }
        }
    }

    private fun uploadLocationDirectly(lastLocation: android.location.Location, batteryPct: Int, isCharging: Boolean) {
        val token = authToken
        val urlStr = uploadUrl
        if (token.isNullOrEmpty() || urlStr.isNullOrEmpty()) return

        kotlin.concurrent.thread {
            var conn: java.net.HttpURLConnection? = null
            try {
                val url = java.net.URL(urlStr)
                conn = url.openConnection() as java.net.HttpURLConnection
                conn.requestMethod = "POST"
                conn.setRequestProperty("Content-Type", "application/json")
                conn.setRequestProperty("Authorization", "Bearer $token")
                conn.doOutput = true

                val json = org.json.JSONObject().apply {
                    put("latitude", lastLocation.latitude)
                    put("longitude", lastLocation.longitude)
                    put("accuracy", lastLocation.accuracy.toDouble())
                    put("speed", lastLocation.speed.toDouble())
                    put("heading", lastLocation.bearing.toDouble())
                    put("altitude", lastLocation.altitude)
                    put("timestamp", lastLocation.time)
                    put("batteryPercentage", batteryPct)
                    put("isCharging", isCharging)
                }

                val writer = java.io.OutputStreamWriter(conn.outputStream)
                writer.write(json.toString())
                writer.flush()
                writer.close()

                val responseCode = conn.responseCode
                android.util.Log.d("AuraLocationService", "Direct upload response code: $responseCode")
            } catch (e: Exception) {
                android.util.Log.e("AuraLocationService", "Direct upload failed: ${e.message}")
            } finally {
                conn?.disconnect()
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            // Send broadcast to update Dart state
            val stopBroadcast = Intent("com.aura.app.SERVICE_STOPPED")
            sendBroadcast(stopBroadcast)
            return START_NOT_STICKY
        }
        
        if (intent?.action == ACTION_UPDATE_TOKEN) {
            authToken = intent.getStringExtra("token")
            uploadUrl = intent.getStringExtra("uploadUrl")
            return START_STICKY
        }
        
        authToken = intent?.getStringExtra("token") ?: authToken
        uploadUrl = intent?.getStringExtra("uploadUrl") ?: uploadUrl
        
        createNotificationChannels()
        
        // Setup "Pause" action button in notification
        val pauseIntent = Intent(this, LocationForegroundService::class.java).apply {
            action = ACTION_STOP
        }
        val pendingPauseIntent = PendingIntent.getService(
            this, 0, pauseIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        
        // Action to open Main App
        val appIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pendingAppIntent = PendingIntent.getActivity(
            this, 0, appIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Aura Live Location")
            .setContentText("Sharing location with your active rooms")
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentIntent(pendingAppIntent)
            .setOngoing(true)
            .addAction(android.R.drawable.ic_media_pause, "Pause Sharing", pendingPauseIntent)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()

        startForeground(NOTIFICATION_ID, notification)
        requestLocationUpdates()
        
        return START_STICKY
    }

    private fun requestLocationUpdates() {
        val locationRequest = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 10000)
            .setMinUpdateIntervalMillis(5000)
            .setWaitForAccurateLocation(false)
            .build()
            
        try {
            fusedLocationClient.requestLocationUpdates(
                locationRequest, locationCallback, Looper.getMainLooper()
            )
        } catch (unlikely: SecurityException) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        fusedLocationClient.removeLocationUpdates(locationCallback)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java) ?: return
            
            // Standard tracking channel (low importance)
            val serviceChannel = NotificationChannel(
                CHANNEL_ID,
                "Location Tracking Service",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Shows active location sharing status"
            }
            manager.createNotificationChannel(serviceChannel)
            
            // Dedicated SOS Channel (critical alerts channel)
            // Bypasses DND if user enables Notification Policy Access in settings
            val sosChannel = NotificationChannel(
                SOS_CHANNEL_ID,
                "Aura SOS Safety Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Emergency notifications from trusted family & friends"
                enableLights(true)
                enableVibration(true)
                // Set default system alarm sound or custom sound
                val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                val audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                setSound(soundUri, audioAttributes)
                setBypassDnd(true) // Requests DND bypass
            }
            manager.createNotificationChannel(sosChannel)
        }
    }
}
