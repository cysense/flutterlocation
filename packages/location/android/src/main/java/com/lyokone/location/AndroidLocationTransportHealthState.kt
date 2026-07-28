package com.lyokone.location

import java.util.UUID

internal class AndroidLocationTransportHealthState(
    private val monotonicNowMs: () -> Long = { android.os.SystemClock.elapsedRealtime() }
) {
    private var sessionToken: String? = null
    private var managerGeneration: Long = 0
    private var nativeDeliverySequence: Long = 0
    private var eventSequence: Long = 0
    private var lastNativeDeliveryMonotonicMs: Long = 0
    private var maximumNativeDeliveryIntervalMs: Long = 0
    private val cadenceCounts = linkedMapOf<String, Long>()
    private val lifecycleCounts = linkedMapOf<String, Long>()
    private var eventSink: ((Map<String, Any?>) -> Unit)? = null

    private var startedServiceActive = false
    private var foregroundServiceActive = false
    private var serviceGeneration: Long = 0
    private var serviceStartId: Int = 0
    private var boundClientCount = 0
    private var coordinateStreamListening = false
    private var locationRequestActive = false

    @Synchronized
    fun recordServiceCreated() = recordLifecycle("serviceCreated")

    @Synchronized
    fun recordClientBound() {
        boundClientCount += 1
        recordLifecycle("clientBound")
    }

    @Synchronized
    fun recordClientUnbound() {
        if (boundClientCount > 0) {
            boundClientCount -= 1
        }
        recordLifecycle("clientUnbound")
    }

    @Synchronized
    fun recordForegroundPromoted(generation: Long, startId: Int) {
        startedServiceActive = true
        foregroundServiceActive = true
        serviceGeneration = generation
        serviceStartId = startId
        recordLifecycle("foregroundPromoted")
    }

    @Synchronized
    fun recordForegroundStopped(generation: Long) {
        if (serviceGeneration != generation) {
            return
        }
        foregroundServiceActive = false
        startedServiceActive = false
        recordLifecycle("foregroundStopped")
    }

    @Synchronized
    fun recordServiceDestroyed() {
        locationRequestActive = false
        coordinateStreamListening = false
        foregroundServiceActive = false
        startedServiceActive = false
        recordLifecycle("serviceDestroyed")
    }

    @Synchronized
    fun setCoordinateStreamListening(listening: Boolean) {
        if (coordinateStreamListening == listening) {
            return
        }
        coordinateStreamListening = listening
        recordLifecycle(if (listening) "coordinateStreamAttached" else "coordinateStreamDetached")
    }

    @Synchronized
    fun setLocationRequestActive(active: Boolean, reasserted: Boolean = false) {
        if (reasserted) {
            locationRequestActive = true
            recordLifecycle("locationRequestReasserted")
            return
        }
        if (locationRequestActive == active) {
            return
        }
        locationRequestActive = active
        recordLifecycle(if (active) "locationRequestStarted" else "locationRequestStopped")
    }

    @Synchronized
    fun recordNativeDelivery() {
        val now = monotonicNowMs()
        if (sessionToken == null) {
            return
        }
        if (lastNativeDeliveryMonotonicMs > 0 && now >= lastNativeDeliveryMonotonicMs) {
            val interval = now - lastNativeDeliveryMonotonicMs
            maximumNativeDeliveryIntervalMs = maxOf(maximumNativeDeliveryIntervalMs, interval)
            val bucket = cadenceBucket(interval)
            cadenceCounts[bucket] = (cadenceCounts[bucket] ?: 0) + 1
        }
        nativeDeliverySequence += 1
        lastNativeDeliveryMonotonicMs = now
    }

    @Synchronized
    fun beginSession(): Map<String, Any?> {
        if (sessionToken != null) {
            return mapOf(
                "status" to "conflict",
                "managerGeneration" to managerGeneration
            )
        }
        if (!startedServiceActive || !foregroundServiceActive || serviceGeneration <= 0) {
            return mapOf("status" to "notListening", "reason" to "foregroundServiceInactive")
        }
        if (!coordinateStreamListening || !locationRequestActive) {
            return mapOf("status" to "notListening", "reason" to "coordinateTransportInactive")
        }
        sessionToken = UUID.randomUUID().toString()
        managerGeneration = serviceGeneration
        nativeDeliverySequence = 0
        eventSequence = 0
        lastNativeDeliveryMonotonicMs = 0
        maximumNativeDeliveryIntervalMs = 0
        cadenceCounts.clear()
        emitEvent("sessionStarted", "recordingAuthorityBound")
        return mapOf(
            "status" to "started",
            "sessionToken" to sessionToken,
            "managerGeneration" to managerGeneration
        )
    }

    @Synchronized
    fun endSession(token: String, generation: Long): Map<String, Any?> {
        if (!matches(token, generation)) {
            return staleResult()
        }
        emitEvent("sessionEnded", "recordingAuthorityReleased")
        sessionToken = null
        return mapOf("status" to "ended", "managerGeneration" to generation)
    }

    @Synchronized
    fun matches(token: String, generation: Long): Boolean =
        sessionToken == token && managerGeneration == generation

    @Synchronized
    fun setEventSink(sink: ((Map<String, Any?>) -> Unit)?) {
        eventSink = sink
        if (sink != null && sessionToken != null) {
            emitEvent("snapshot", "listenerAttached")
        }
    }

    @Synchronized
    fun snapshot(
        status: String,
        locationServicesEnabled: Boolean,
        authorizationStatus: Int,
        authorizationReason: String
    ): Map<String, Any?> = snapshotInternal(
        status,
        locationServicesEnabled,
        authorizationStatus,
        authorizationReason
    )

    @Synchronized
    fun staleResult(): Map<String, Any?> = mapOf(
        "status" to "stale",
        "managerGeneration" to managerGeneration
    )

    @Synchronized
    fun reasserted(generation: Long) {
        if (managerGeneration == generation && sessionToken != null) {
            setLocationRequestActive(active = true, reasserted = true)
            emitEvent("reasserted", "exactSessionReassert")
        }
    }

    private fun recordLifecycle(reason: String) {
        lifecycleCounts[reason] = (lifecycleCounts[reason] ?: 0) + 1
        if (sessionToken != null) {
            emitEvent("serviceLifecycle", reason)
        }
    }

    private fun emitEvent(eventType: String, reason: String) {
        val sink = eventSink ?: return
        eventSequence += 1
        val event = snapshotInternal(
            status = "event",
            locationServicesEnabled = true,
            authorizationStatus = 0,
            authorizationReason = "granted"
        ).toMutableMap()
        event["eventType"] = eventType
        event["reason"] = reason
        event["eventSequence"] = eventSequence
        sink(event)
    }

    private fun snapshotInternal(
        status: String,
        locationServicesEnabled: Boolean,
        authorizationStatus: Int,
        authorizationReason: String
    ): Map<String, Any?> = mapOf(
        "schemaVersion" to 3,
        "platform" to "android",
        "status" to status,
        "managerGeneration" to managerGeneration,
        "nativeDeliverySequence" to nativeDeliverySequence,
        "eventSequence" to eventSequence,
        "lastNativeDeliveryMonotonicMs" to lastNativeDeliveryMonotonicMs.toDouble(),
        "maximumNativeDeliveryIntervalMs" to maximumNativeDeliveryIntervalMs,
        "nativeDeliveryCadenceBucketCounts" to cadenceCounts.toMap(),
        "observedMonotonicMs" to monotonicNowMs().toDouble(),
        "sessionActive" to (sessionToken != null),
        "coordinateStreamListening" to coordinateStreamListening,
        "transportHealthListening" to (eventSink != null),
        "locationServicesEnabled" to locationServicesEnabled,
        "authorizationStatus" to authorizationStatus,
        "authorizationReason" to authorizationReason,
        "allowsBackgroundLocationUpdates" to foregroundServiceActive,
        "pausesLocationUpdatesAutomatically" to false,
        "applicationState" to 0,
        "startedServiceActive" to startedServiceActive,
        "foregroundServiceActive" to foregroundServiceActive,
        "serviceGeneration" to serviceGeneration,
        "serviceStartId" to serviceStartId,
        "boundClientCount" to boundClientCount,
        "locationRequestActive" to locationRequestActive,
        "serviceLifecycleEventCounts" to lifecycleCounts.toMap()
    )

    private fun cadenceBucket(intervalMs: Long): String = when {
        intervalMs <= 1000 -> "le1000ms"
        intervalMs <= 2000 -> "le2000ms"
        intervalMs <= 5000 -> "le5000ms"
        intervalMs <= 10000 -> "le10000ms"
        intervalMs <= 30000 -> "le30000ms"
        else -> "gt30000ms"
    }
}
