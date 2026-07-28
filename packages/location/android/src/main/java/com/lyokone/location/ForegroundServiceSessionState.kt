package com.lyokone.location

internal class ForegroundServiceSessionState {
    sealed interface StartDecision {
        data object Start : StartDecision
        data object AlreadyActive : StartDecision
        data class Conflict(val activeGeneration: Long) : StartDecision
    }

    sealed interface StopDecision {
        data class Stopped(val startId: Int) : StopDecision
        data object Absent : StopDecision
        data class Stale(val activeGeneration: Long) : StopDecision
    }

    var activeGeneration: Long? = null
        private set

    var activeStartId: Int? = null
        private set

    fun beginStart(generation: Long): StartDecision {
        val active = activeGeneration
        return when {
            active == null -> StartDecision.Start
            active == generation -> StartDecision.AlreadyActive
            else -> StartDecision.Conflict(active)
        }
    }

    fun acknowledgeStart(generation: Long, startId: Int): StartDecision {
        return when (val decision = beginStart(generation)) {
            StartDecision.Start -> {
                activeGeneration = generation
                activeStartId = startId
                StartDecision.Start
            }
            else -> decision
        }
    }

    fun stop(generation: Long): StopDecision {
        val active = activeGeneration ?: return StopDecision.Absent
        if (active != generation) {
            return StopDecision.Stale(active)
        }
        val startId = activeStartId ?: return StopDecision.Absent
        activeGeneration = null
        activeStartId = null
        return StopDecision.Stopped(startId)
    }
}
