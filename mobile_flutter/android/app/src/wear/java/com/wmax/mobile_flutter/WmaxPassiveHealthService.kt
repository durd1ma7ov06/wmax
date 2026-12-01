package com.wmax.mobile_flutter

import android.content.Context
import androidx.health.services.client.PassiveListenerService
import androidx.health.services.client.data.DataPointContainer
import androidx.health.services.client.data.HealthEvent
import androidx.health.services.client.data.UserActivityInfo
import androidx.health.services.client.data.UserActivityState
import org.json.JSONArray
import org.json.JSONObject

class WmaxPassiveHealthService : PassiveListenerService() {
    override fun onHealthEventReceived(event: HealthEvent) {
        if (event.type != HealthEvent.Type.FALL_DETECTED) return
        val at = event.eventTime
        val samples = JSONArray().put(
            JSONObject()
                .put("metric", "fall_detected")
                .put("recorded_at", at.toString())
                .put("value_text", "fall_detected")
                .put("source_record_id", "fall-${at.toEpochMilli()}"),
        )
        enqueueBatch(samples)
    }

    override fun onUserActivityInfoReceived(info: UserActivityInfo) {
        val state = when (info.userActivityState) {
            UserActivityState.USER_ACTIVITY_ASLEEP -> "asleep"
            UserActivityState.USER_ACTIVITY_EXERCISE -> "exercise"
            UserActivityState.USER_ACTIVITY_PASSIVE -> "passive"
            else -> return
        }
        val changedAt = info.stateChangeTime
        val prefs = getSharedPreferences("wmax_health_state", Context.MODE_PRIVATE).edit()
        prefs.putString("activity_state", state)
            .putString("activity_state_at", changedAt.toString())
        if (state == "asleep") {
            prefs.putString("sleep_stage", "asleep")
                .putString("sleep_at", changedAt.toString())
        }
        prefs.apply()

        val samples = JSONArray().put(
            JSONObject()
                .put("metric", "activity_state")
                .put("recorded_at", changedAt.toString())
                .put("value_text", state)
                .put("source_record_id", "activity-state-${changedAt.toEpochMilli()}"),
        )
        enqueueBatch(samples)
    }

    override fun onNewDataPointsReceived(dataPoints: DataPointContainer) {
        WearPassiveDataCollector.collect(this, dataPoints, "passive_service")
    }

    private fun enqueueBatch(samples: JSONArray) {
        WearHealthOutbox.enqueueHealthBatch(
            context = this,
            source = "wear_health_services",
            samples = samples,
            collector = "health_services_passive",
        )
    }
}
