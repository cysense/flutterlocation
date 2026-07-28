package com.lyokone.location

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Binder
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

const val kDefaultChannelName: String = "Location background service"
const val kDefaultNotificationTitle: String = "Location background service running"
const val kDefaultNotificationIconName: String = "navigation_empty_icon"

data class NotificationOptions(
    val channelName: String = kDefaultChannelName,
    val title: String = kDefaultNotificationTitle,
    val iconName: String = kDefaultNotificationIconName,
    val subtitle: String? = null,
    val description: String? = null,
    val color: Int? = null,
    val onTapBringToFront: Boolean = false
)

class BackgroundNotification(
    private val context: Context,
    private val channelId: String,
    private val notificationId: Int
) {
    private var options: NotificationOptions = NotificationOptions()
    private var builder: NotificationCompat.Builder = NotificationCompat.Builder(context, channelId)
        .setPriority(NotificationCompat.PRIORITY_HIGH)

    init {
        updateNotification(options, false)
    }

    private fun getDrawableId(iconName: String): Int {
        return context.resources.getIdentifier(iconName, "drawable", context.packageName)
    }

    private fun buildBringToFrontIntent(): PendingIntent? {
        val intent: Intent? = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.setPackage(null)
            ?.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)

        return if (intent != null) {
            PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        } else {
            null
        }
    }

    private fun updateChannel(channelName: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationManager = NotificationManagerCompat.from(context)
            val channel = NotificationChannel(
                channelId,
                channelName,
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }
            notificationManager.createNotificationChannel(channel)
        }
    }

    private fun updateNotification(
        options: NotificationOptions,
        notify: Boolean
    ) {
        val iconId = getDrawableId(options.iconName).let {
            if (it != 0) it else getDrawableId(kDefaultNotificationIconName)
        }
        builder = builder
            .setContentTitle(options.title)
            .setSmallIcon(iconId)
            .setContentText(options.subtitle)
            .setSubText(options.description)

        builder = if (options.color != null) {
            builder.setColor(options.color).setColorized(true)
        } else {
            builder.setColor(0).setColorized(false)
        }

        builder = if (options.onTapBringToFront) {
            builder.setContentIntent(buildBringToFrontIntent())
        } else {
            builder.setContentIntent(null)
        }

        if (notify) {
            val notificationManager = NotificationManagerCompat.from(context)
            notificationManager.notify(notificationId, builder.build())
        }
    }

    fun updateOptions(options: NotificationOptions, isVisible: Boolean) {
        if (options.channelName != this.options.channelName) {
            updateChannel(options.channelName)
        }

        updateNotification(options, isVisible)

        this.options = options
    }

    fun build(): Notification {
        updateChannel(options.channelName)
        return builder.build()
    }
}

class FlutterLocationService : Service() {
    companion object {
        private const val TAG = "FlutterLocationService"

        private const val REQUEST_PERMISSIONS_REQUEST_CODE: Int = 641

        private const val ONGOING_NOTIFICATION_ID = 75418
        private const val CHANNEL_ID = "flutter_location_channel_01"
        private const val ACTION_START_FOREGROUND =
            "com.lyokone.location.action.START_FOREGROUND"
        private const val EXTRA_GENERATION = "generation"
    }

    // Binder given to clients
    private val binder = LocalBinder()

    // Service is foreground
    private var isForeground = false

    private val foregroundSession = ForegroundServiceSessionState()
    private val transportHealthState = AndroidLocationTransportHealthState()
    private val pendingStarts = mutableMapOf<Long, MethodChannel.Result>()
    private val canceledStarts = mutableSetOf<Long>()

    private var activity: Activity? = null

    private var backgroundNotification: BackgroundNotification? = null

    var location: FlutterLocation? = null
        private set

    // Store result until a permission check is resolved
    val locationActivityResultListener: PluginRegistry.ActivityResultListener?
        get() = location

    val locationRequestPermissionsResultListener: PluginRegistry.RequestPermissionsResultListener?
        get() = location

    inner class LocalBinder : Binder() {
        fun getService(): FlutterLocationService = this@FlutterLocationService
    }

    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "Creating service.")

        transportHealthState.recordServiceCreated()
        location = FlutterLocation(applicationContext, null, transportHealthState)
        backgroundNotification = BackgroundNotification(
            applicationContext,
            CHANNEL_ID,
            ONGOING_NOTIFICATION_ID
        )
    }

    override fun onBind(intent: Intent?): IBinder {
        Log.d(TAG, "Binding to location service.")
        transportHealthState.recordClientBound()
        return binder
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != ACTION_START_FOREGROUND) {
            return START_NOT_STICKY
        }
        val generation = intent.getLongExtra(EXTRA_GENERATION, 0L)
        val pending = pendingStarts.remove(generation)
        if (generation <= 0L) {
            pending?.error("INVALID_GENERATION", "Foreground generation must be positive.", null)
            stopSelfResult(startId)
            return START_NOT_STICKY
        }
        if (canceledStarts.remove(generation)) {
            pending?.error(
                "FOREGROUND_START_CANCELED",
                "Foreground start was canceled before promotion.",
                null
            )
            stopSelfResult(startId)
            return START_NOT_STICKY
        }

        when (val decision = foregroundSession.acknowledgeStart(generation, startId)) {
            ForegroundServiceSessionState.StartDecision.Start -> {
                val notification = backgroundNotification?.build()
                if (notification == null) {
                    foregroundSession.stop(generation)
                    pending?.error(
                        "FOREGROUND_NOTIFICATION_UNAVAILABLE",
                        "Foreground notification could not be created.",
                        null
                    )
                    stopSelfResult(startId)
                    return START_NOT_STICKY
                }
                val foregroundServiceType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
                } else {
                    0
                }
                try {
                    ServiceCompat.startForeground(
                        this,
                        ONGOING_NOTIFICATION_ID,
                        notification,
                        foregroundServiceType
                    )
                    isForeground = true
                    transportHealthState.recordForegroundPromoted(generation, startId)
                    pending?.success(foregroundStartPayload(generation))
                } catch (error: RuntimeException) {
                    foregroundSession.stop(generation)
                    pending?.error("FOREGROUND_PROMOTION_FAILED", error.message, null)
                    stopSelfResult(startId)
                }
            }
            ForegroundServiceSessionState.StartDecision.AlreadyActive -> {
                pending?.success(foregroundStartPayload(generation))
            }
            is ForegroundServiceSessionState.StartDecision.Conflict -> {
                pending?.error(
                    "FOREGROUND_GENERATION_CONFLICT",
                    "A different foreground generation is active.",
                    mapOf("activeGeneration" to decision.activeGeneration)
                )
            }
        }
        return START_NOT_STICKY
    }

    override fun onUnbind(intent: Intent?): Boolean {
        Log.d(TAG, "Unbinding from location service.")
        transportHealthState.recordClientUnbound()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        Log.d(TAG, "Destroying service.")

        pendingStarts.values.forEach {
            it.error("FOREGROUND_SERVICE_DESTROYED", "Foreground service was destroyed.", null)
        }
        pendingStarts.clear()
        canceledStarts.clear()
        transportHealthState.recordServiceDestroyed()
        location?.dispose()
        location = null
        backgroundNotification = null

        super.onDestroy()
    }

    fun checkBackgroundPermissions(): Boolean {
        return location?.checkPermissions() ?: false
    }

    fun isInForegroundMode(): Boolean = isForeground

    fun startForegroundMode(generation: Long, result: MethodChannel.Result) {
        if (generation <= 0L) {
            result.error("INVALID_GENERATION", "Foreground generation must be positive.", null)
            return
        }
        when (val decision = foregroundSession.beginStart(generation)) {
            ForegroundServiceSessionState.StartDecision.AlreadyActive -> {
                result.success(foregroundStartPayload(generation))
                return
            }
            is ForegroundServiceSessionState.StartDecision.Conflict -> {
                result.error(
                    "FOREGROUND_GENERATION_CONFLICT",
                    "A different foreground generation is active.",
                    mapOf("activeGeneration" to decision.activeGeneration)
                )
                return
            }
            ForegroundServiceSessionState.StartDecision.Start -> Unit
        }
        if (pendingStarts.putIfAbsent(generation, result) != null) {
            result.error(
                "FOREGROUND_START_IN_PROGRESS",
                "The same foreground generation is already starting.",
                null
            )
            return
        }
        val intent = Intent(applicationContext, FlutterLocationService::class.java).apply {
            action = ACTION_START_FOREGROUND
            putExtra(EXTRA_GENERATION, generation)
        }
        try {
            ContextCompat.startForegroundService(applicationContext, intent)
        } catch (error: RuntimeException) {
            pendingStarts.remove(generation)
            result.error("FOREGROUND_START_FAILED", error.message, null)
        }
    }

    fun stopForegroundMode(generation: Long): Map<String, Any?> {
        val pending = pendingStarts.remove(generation)
        if (pending != null) {
            canceledStarts.add(generation)
            pending.error(
                "FOREGROUND_START_CANCELED",
                "Foreground start was canceled before promotion.",
                null
            )
            return foregroundStopPayload(generation, stopped = true, stale = false)
        }
        return when (val decision = foregroundSession.stop(generation)) {
            is ForegroundServiceSessionState.StopDecision.Stopped -> {
                Log.d(TAG, "Stop foreground generation $generation.")
                transportHealthState.recordForegroundStopped(generation)
                stopForegroundAndStartedLifetime(decision.startId)
                foregroundStopPayload(generation, stopped = true, stale = false)
            }
            ForegroundServiceSessionState.StopDecision.Absent ->
                foregroundStopPayload(generation, stopped = false, stale = false)
            is ForegroundServiceSessionState.StopDecision.Stale ->
                foregroundStopPayload(
                    generation,
                    stopped = false,
                    stale = true,
                    activeGeneration = decision.activeGeneration
                )
        }
    }

    private fun stopForegroundAndStartedLifetime(startId: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }

        isForeground = false
        stopSelfResult(startId)
    }

    private fun foregroundStartPayload(generation: Long): Map<String, Any> = mapOf(
        "generation" to generation,
        "foreground" to isForeground
    )

    private fun foregroundStopPayload(
        generation: Long,
        stopped: Boolean,
        stale: Boolean,
        activeGeneration: Long? = foregroundSession.activeGeneration
    ): Map<String, Any?> = mapOf(
        "generation" to generation,
        "stopped" to stopped,
        "stale" to stale,
        "activeGeneration" to activeGeneration
    )

    @Deprecated("Use startForegroundMode with an explicit generation")
    fun enableBackgroundMode() {
        throw UnsupportedOperationException("Explicit foreground generation is required.")
    }

    @Deprecated("Use stopForegroundMode with an explicit generation")
    fun disableBackgroundMode() {
        foregroundSession.activeGeneration?.let(::stopForegroundMode)
    }

    fun changeNotificationOptions(options: NotificationOptions): Map<String, Any>? {
        backgroundNotification?.updateOptions(options, isForeground)

        return if (isForeground) {
            mapOf("channelId" to CHANNEL_ID, "notificationId" to ONGOING_NOTIFICATION_ID)
        } else {
            null
        }
    }

    fun setActivity(activity: Activity?) {
        this.activity = activity
        location?.setActivity(activity)
    }

    fun beginTransportHealthSession(): Map<String, Any?> {
        if (!checkBackgroundPermissions()) {
            return mapOf("status" to "actionRequired", "reason" to "authorizationRequired")
        }
        if (location?.checkServiceEnabled() != true) {
            return mapOf("status" to "actionRequired", "reason" to "locationServicesDisabled")
        }
        return transportHealthState.beginSession()
    }

    fun endTransportHealthSession(token: String, generation: Long): Map<String, Any?> =
        transportHealthState.endSession(token, generation)

    fun reassertTransportHealthSession(token: String, generation: Long): Map<String, Any?> {
        if (!transportHealthState.matches(token, generation)) {
            return transportHealthState.staleResult()
        }
        if (!checkBackgroundPermissions()) {
            return mapOf("status" to "actionRequired", "reason" to "authorizationRequired")
        }
        if (location?.checkServiceEnabled() != true) {
            return mapOf("status" to "actionRequired", "reason" to "locationServicesDisabled")
        }
        val activeLocation = location ?: return mapOf("status" to "notListening")
        activeLocation.reassertLocationUpdates()
        transportHealthState.reasserted(generation)
        return mapOf("status" to "reasserted", "managerGeneration" to generation)
    }

    fun getTransportHealthSnapshot(token: String, generation: Long): Map<String, Any?> {
        val status = if (transportHealthState.matches(token, generation)) "active" else "stale"
        return transportHealthState.snapshot(
            status = status,
            locationServicesEnabled = location?.checkServiceEnabled() == true,
            authorizationStatus = if (checkBackgroundPermissions()) {
                PackageManager.PERMISSION_GRANTED
            } else {
                PackageManager.PERMISSION_DENIED
            },
            authorizationReason = if (checkBackgroundPermissions()) "granted" else "denied"
        )
    }

    fun setTransportHealthEventSink(eventSink: io.flutter.plugin.common.EventChannel.EventSink?) {
        transportHealthState.setEventSink(
            eventSink?.let { sink -> { event -> sink.success(event) } }
        )
    }
}
