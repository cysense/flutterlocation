package com.lyokone.location

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ForegroundServiceSessionStateTest {
    @Test
    fun exactGenerationOwnsStartAndStop() {
        val state = ForegroundServiceSessionState()

        assertEquals(
            ForegroundServiceSessionState.StartDecision.Start,
            state.acknowledgeStart(7, 41)
        )
        assertEquals(7L, state.activeGeneration)
        assertEquals(41, state.activeStartId)
        assertEquals(
            ForegroundServiceSessionState.StopDecision.Stopped(41),
            state.stop(7)
        )
        assertNull(state.activeGeneration)
        assertNull(state.activeStartId)
    }

    @Test
    fun staleStopCannotTerminateNewGeneration() {
        val state = ForegroundServiceSessionState()
        state.acknowledgeStart(12, 51)

        assertEquals(
            ForegroundServiceSessionState.StopDecision.Stale(12),
            state.stop(11)
        )
        assertEquals(12L, state.activeGeneration)
        assertEquals(51, state.activeStartId)
    }

    @Test
    fun differentStartCannotReplaceActiveGeneration() {
        val state = ForegroundServiceSessionState()
        state.acknowledgeStart(3, 19)

        assertEquals(
            ForegroundServiceSessionState.StartDecision.Conflict(3),
            state.beginStart(4)
        )
        assertEquals(3L, state.activeGeneration)
    }
}
