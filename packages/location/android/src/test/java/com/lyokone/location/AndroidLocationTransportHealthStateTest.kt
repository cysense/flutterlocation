package com.lyokone.location

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AndroidLocationTransportHealthStateTest {
    @Test
    fun beginRequiresExactPromotedServiceAndCoordinateTransport() {
        val state = AndroidLocationTransportHealthState { 100L }
        state.recordServiceCreated()

        assertEquals("notListening", state.beginSession()["status"])

        state.recordClientBound()
        state.recordForegroundPromoted(generation = 7L, startId = 41)
        state.setCoordinateStreamListening(true)
        state.setLocationRequestActive(true)

        val begin = state.beginSession()
        val snapshot = state.snapshot("active", true, 0, "granted")

        assertEquals("started", begin["status"])
        assertEquals(7L, begin["managerGeneration"])
        assertEquals(7L, snapshot["serviceGeneration"])
        assertEquals(41, snapshot["serviceStartId"])
        assertEquals(1, snapshot["boundClientCount"])
        assertTrue(snapshot["startedServiceActive"] as Boolean)
        assertTrue(snapshot["foregroundServiceActive"] as Boolean)
        assertTrue(snapshot["locationRequestActive"] as Boolean)
        @Suppress("UNCHECKED_CAST")
        val lifecycle = snapshot["serviceLifecycleEventCounts"] as Map<String, Long>
        assertEquals(1L, lifecycle["serviceCreated"])
        assertEquals(1L, lifecycle["foregroundPromoted"])
    }

    @Test
    fun nativeDeliveryCadenceUsesFixedBucketsAndTracksMaximum() {
        var now = 100L
        val state = AndroidLocationTransportHealthState { now }
        activate(state)
        state.beginSession()

        state.recordNativeDelivery()
        now += 900L
        state.recordNativeDelivery()
        now += 2_500L
        state.recordNativeDelivery()
        now += 31_000L
        state.recordNativeDelivery()

        val snapshot = state.snapshot("active", true, 0, "granted")
        assertEquals(4L, snapshot["nativeDeliverySequence"])
        assertEquals(31_000L, snapshot["maximumNativeDeliveryIntervalMs"])
        @Suppress("UNCHECKED_CAST")
        val cadence = snapshot["nativeDeliveryCadenceBucketCounts"] as Map<String, Long>
        assertEquals(mapOf("le1000ms" to 1L, "le5000ms" to 1L, "gt30000ms" to 1L), cadence)
    }

    @Test
    fun staleEndCannotInvalidateActiveGeneration() {
        val state = AndroidLocationTransportHealthState { 100L }
        activate(state)
        val begin = state.beginSession()
        val token = begin["sessionToken"] as String

        assertEquals("stale", state.endSession(token, 6L)["status"])
        assertTrue(state.snapshot("active", true, 0, "granted")["sessionActive"] as Boolean)
        assertEquals("ended", state.endSession(token, 7L)["status"])
        assertFalse(state.snapshot("inactive", true, 0, "granted")["sessionActive"] as Boolean)
    }

    @Test
    fun activityUnbindIsObservedWithoutEndingStartedForegroundLifetime() {
        val events = mutableListOf<Map<String, Any?>>()
        val state = AndroidLocationTransportHealthState { 100L }
        activate(state)
        state.setEventSink(events::add)
        state.beginSession()

        state.recordClientUnbound()

        val snapshot = state.snapshot("active", true, 0, "granted")
        assertEquals(0, snapshot["boundClientCount"])
        assertTrue(snapshot["startedServiceActive"] as Boolean)
        assertTrue(snapshot["foregroundServiceActive"] as Boolean)
        assertTrue(events.any { it["eventType"] == "serviceLifecycle" && it["reason"] == "clientUnbound" })
    }

    private fun activate(state: AndroidLocationTransportHealthState) {
        state.recordServiceCreated()
        state.recordClientBound()
        state.recordForegroundPromoted(generation = 7L, startId = 41)
        state.setCoordinateStreamListening(true)
        state.setLocationRequestActive(true)
    }
}
