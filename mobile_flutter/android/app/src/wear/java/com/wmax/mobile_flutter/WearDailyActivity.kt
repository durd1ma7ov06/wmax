package com.wmax.mobile_flutter

import android.content.Context
import android.os.SystemClock
import androidx.health.services.client.data.DataPointContainer
import androidx.health.services.client.data.DataType
import java.time.Instant

/** Keep local display totals consistent across foreground and background delivery. */
object WearDailyActivity {
    @Synchronized
    fun update(context: Context, data: DataPointContainer, source: String) {
        val prefs = context.getSharedPreferences("wmax_health_state", Context.MODE_PRIVATE)
        val editor = prefs.edit()
        val boot = Instant.ofEpochMilli(System.currentTimeMillis() - SystemClock.elapsedRealtime())
        var received = false
        fun put(key: String, timeKey: String, value: Double, at: Instant, integer: Boolean = false) {
            if (!value.isFinite() || value < 0 || at.isAfter(Instant.now().plusSeconds(5))) return
            val prior = prefs.getString(timeKey, null)?.let { runCatching { Instant.parse(it) }.getOrNull() }
            if (prior != null && at.isBefore(prior)) return
            if (integer) editor.putLong(key, value.toLong()) else editor.putFloat(key, value.toFloat())
            editor.putString(timeKey, at.toString())
            received = true
        }
        data.getData(DataType.STEPS_DAILY).maxByOrNull { it.endDurationFromBoot }?.let {
            put("daily_steps", "daily_steps_at", it.value.toDouble(), it.getEndInstant(boot), true)
        }
        data.getData(DataType.DISTANCE_DAILY).maxByOrNull { it.endDurationFromBoot }?.let {
            put("daily_distance_m", "daily_distance_at", it.value, it.getEndInstant(boot))
        }
        data.getData(DataType.CALORIES_DAILY).maxByOrNull { it.endDurationFromBoot }?.let {
            put("daily_calories_kcal", "daily_calories_at", it.value, it.getEndInstant(boot))
        }
        if (received) editor.putString("activity_received_at", Instant.now().toString())
            .putString("activity_source", source).apply()
    }
}
