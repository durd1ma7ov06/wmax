package com.wmax.mobile_flutter

import android.content.Context
import android.content.pm.PackageManager
import android.Manifest
import androidx.core.content.ContextCompat
import androidx.health.services.client.HealthServices
import androidx.health.services.client.data.DataType
import androidx.health.services.client.data.ExerciseType
import androidx.health.services.client.data.HealthEvent
import androidx.health.services.client.data.PassiveMonitoringCapabilities
import androidx.health.services.client.data.PassiveListenerConfig
import java.util.concurrent.TimeUnit
import java.util.concurrent.Executor

object WearHealthServices {
    private var visible = false
    private var visibleCallback: androidx.health.services.client.PassiveListenerCallback? = null
    private var lastFlushElapsed = -300_000L
    private var measurement: androidx.health.services.client.MeasureCallback? = null
    private val handler = android.os.Handler(android.os.Looper.getMainLooper())
    private var stopMeasurement: Runnable? = null

    /** A bounded spot check while the UI is visible; passive collection stays independent. */
    @JvmStatic
    fun startMeasurement(context: Context) {
        stopMeasurement(context)
        val app = context.applicationContext
        val prefs = app.getSharedPreferences("wmax_health_state", Context.MODE_PRIVATE)
        val client = HealthServices.getClient(app).measureClient
        val callback = object : androidx.health.services.client.MeasureCallback {
            override fun onAvailabilityChanged(
                dataType: androidx.health.services.client.data.DeltaDataType<*, *>,
                availability: androidx.health.services.client.data.Availability,
            ) {
                prefs.edit().putString("measurement_state", availability.toString()).apply()
            }
            override fun onRegistrationFailed(throwable: Throwable) {
                if (measurement !== this) return
                stopMeasurement(app)
                prefs.edit().putString("measurement_state", "error").apply()
            }
            override fun onDataReceived(data: androidx.health.services.client.data.DataPointContainer) {
                val boot = java.time.Instant.ofEpochMilli(System.currentTimeMillis() - android.os.SystemClock.elapsedRealtime())
                for (point in data.getData(DataType.HEART_RATE_BPM)) {
                    val accuracy = (point.accuracy as? androidx.health.services.client.data.HeartRateAccuracy)?.sensorStatus
                    recordObservation(app, point.getTimeInstant(boot), point.value, accuracy, "measure")
                    if (accuracy == androidx.health.services.client.data.HeartRateAccuracy.SensorStatus.NO_CONTACT ||
                        accuracy == androidx.health.services.client.data.HeartRateAccuracy.SensorStatus.UNRELIABLE ||
                        accuracy == androidx.health.services.client.data.HeartRateAccuracy.SensorStatus.ACCURACY_LOW) {
                        prefs.edit().putString("measurement_state", "check_contact").apply()
                        continue
                    }
                    if (point.value.isFinite() && point.value in 20.0..260.0) {
                        prefs.edit().putString("measurement_state", "reading").apply()
                    }
                }
            }
        }
        try {
            prefs.edit().putString("measurement_state", "measuring").apply()
            measurement = callback
            client.registerMeasureCallback(DataType.HEART_RATE_BPM, callback)
            if (measurement === callback) {
                val stop = Runnable { stopMeasurement(app) }
                stopMeasurement = stop
                handler.postDelayed(stop, 60_000)
            }
        } catch (_: Exception) {
            measurement = null
            prefs.edit().putString("measurement_state", "error").apply()
        }
    }

    @JvmStatic
    fun isMeasuring(): Boolean = measurement != null

    @JvmStatic
    fun stopMeasurement(context: Context) {
        stopMeasurement?.let { handler.removeCallbacks(it) }
        stopMeasurement = null
        measurement?.let {
            HealthServices.getClient(context.applicationContext).measureClient
                .unregisterMeasureCallbackAsync(DataType.HEART_RATE_BPM, it)
        }
        measurement = null
        context.getSharedPreferences("wmax_health_state", Context.MODE_PRIVATE)
            .edit().putString("measurement_state", "idle").apply()
    }

    /** Local display metadata is timestamp ordered across measure and passive callbacks. */
    @Synchronized
    fun recordObservation(context: Context, at: java.time.Instant, value: Double,
                          accuracy: androidx.health.services.client.data.HeartRateAccuracy.SensorStatus?, source: String) {
        val prefs = context.getSharedPreferences("wmax_health_state", Context.MODE_PRIVATE)
        val previous = prefs.getString("heart_rate_observation_at", null)?.let {
            runCatching { java.time.Instant.parse(it) }.getOrNull()
        }
        if (previous != null && at.isBefore(previous)) return
        val status = sensorStatusName(accuracy)
        val editor = prefs.edit().putString("heart_rate_observation_at", at.toString())
            .putString("heart_rate_observation_status", status)
        if (status in setOf("ACCURACY_HIGH", "ACCURACY_MEDIUM", "UNKNOWN") && value.isFinite() && value in 20.0..260.0) {
            editor.putFloat("heart_rate_bpm", value.toFloat()).putString("heart_rate_at", at.toString())
                .putString("heart_rate_sensor_status", status).putString("heart_rate_source", source)
        }
        editor.apply()
    }

    private fun report(context: Context, callback: WearHealthRegistrationCallback, ok: Boolean, message: String?) {
        context.getSharedPreferences("wmax_health_state", Context.MODE_PRIVATE).edit()
            .putBoolean("monitoring_registered", ok).putString("monitoring_error", if (ok) null else message).apply()
        callback.onComplete(ok, message)
    }

    fun sensorStatusName(status: androidx.health.services.client.data.HeartRateAccuracy.SensorStatus?): String = when(status) {
        androidx.health.services.client.data.HeartRateAccuracy.SensorStatus.ACCURACY_HIGH -> "ACCURACY_HIGH"
        androidx.health.services.client.data.HeartRateAccuracy.SensorStatus.ACCURACY_MEDIUM -> "ACCURACY_MEDIUM"
        androidx.health.services.client.data.HeartRateAccuracy.SensorStatus.ACCURACY_LOW -> "ACCURACY_LOW"
        androidx.health.services.client.data.HeartRateAccuracy.SensorStatus.UNRELIABLE -> "UNRELIABLE"
        androidx.health.services.client.data.HeartRateAccuracy.SensorStatus.NO_CONTACT -> "NO_CONTACT"
        else -> "UNKNOWN"
    }

    @JvmStatic
    fun hide(context: Context) {
        visible = false
        visibleCallback?.let {
            HealthServices.getClient(context.applicationContext).passiveMonitoringClient.clearPassiveListenerCallbackAsync()
        }
        visibleCallback = null
    }

    private fun listenWhileVisible(context: Context, config: PassiveListenerConfig) {
        if (!visible || visibleCallback != null) return
        val app = context.applicationContext
        val callback = object : androidx.health.services.client.PassiveListenerCallback {
            override fun onNewDataPointsReceived(data: androidx.health.services.client.data.DataPointContainer) {
                WearPassiveDataCollector.collect(app, data, "visible_callback")
            }
            override fun onRegistrationFailed(throwable: Throwable) {
                visibleCallback = null
                app.getSharedPreferences("wmax_health_state", Context.MODE_PRIVATE).edit()
                    .putString("visible_monitoring_error", throwable.javaClass.simpleName).apply()
            }
            override fun onPermissionLost() { hide(app) }
        }
        visibleCallback = callback
        HealthServices.getClient(app).passiveMonitoringClient.setPassiveListenerCallback(config, callback)
    }

    /** Restore an already authorized subscription; never grant permissions silently. */
    @JvmStatic
    fun ensureMonitoring(context: Context) {
        visible = true;
        val heart = if (android.os.Build.VERSION.SDK_INT >= 36) "android.permission.health.READ_HEART_RATE" else Manifest.permission.BODY_SENSORS
        val background = if (android.os.Build.VERSION.SDK_INT >= 36) "android.permission.health.READ_HEALTH_DATA_IN_BACKGROUND" else "android.permission.BODY_SENSORS_BACKGROUND"
        if (ContextCompat.checkSelfPermission(context, heart) != PackageManager.PERMISSION_GRANTED) return
        if (android.os.Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(context, background) != PackageManager.PERMISSION_GRANTED) return
        register(context, object : WearHealthRegistrationCallback {
            override fun onComplete(registered: Boolean, message: String?) = Unit
        })
    }

    @JvmStatic
    fun capabilitySnapshot(context: Context): Map<String, Any> {
        val healthClient = HealthServices.getClient(context)
        val passive = healthClient.passiveMonitoringClient
            .getCapabilitiesAsync().get(25, TimeUnit.SECONDS)
        val exercise = healthClient.exerciseClient
            .getCapabilitiesAsync().get(25, TimeUnit.SECONDS)
        val exerciseTypes = exercise.supportedExerciseTypes.map { type ->
            val capabilities = exercise.getExerciseTypeCapabilities(type)
            mapOf(
                "type" to type.name,
                "data_types" to capabilities.supportedDataTypes.map { it.toString() },
                "supports_auto_pause" to capabilities.supportsAutoPauseAndResume,
            )
        }
        val supported = passive.supportedDataTypesPassiveMonitoring
        context.getSharedPreferences("wmax_health_state", Context.MODE_PRIVATE).edit()
            .putBoolean("supports_steps", DataType.STEPS_DAILY in supported)
            .putBoolean("supports_distance", DataType.DISTANCE_DAILY in supported)
            .putBoolean("supports_calories", DataType.CALORIES_DAILY in supported).apply()
        return mapOf(
            "wear_os" to true,
            "passive_data_types" to passive.supportedDataTypesPassiveMonitoring
                .map { it.toString() },
            "exercise_types" to exerciseTypes,
        )
    }

    private fun listenerConfig(context: Context, capabilities: PassiveMonitoringCapabilities): PassiveListenerConfig {
        val supported = capabilities.supportedDataTypesPassiveMonitoring
        val requested: MutableSet<DataType<*, *>> = mutableSetOf(DataType.HEART_RATE_BPM)
        val canReadActivity = ContextCompat.checkSelfPermission(context, Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED
        if (canReadActivity) {
            requested.addAll(
                setOf(
                    DataType.STEPS,
                    DataType.STEPS_DAILY,
                    DataType.FLOORS,
                    DataType.ELEVATION_GAIN,
                    DataType.CALORIES_DAILY,
                    DataType.DISTANCE_DAILY,
                    DataType.VO2_MAX,
                ).filter { it in supported },
            )
        }
        val healthEvents = if (
            canReadActivity &&
            HealthEvent.Type.FALL_DETECTED in capabilities.supportedHealthEventTypes
        ) {
            setOf(HealthEvent.Type.FALL_DETECTED)
        } else {
            emptySet()
        }
        return PassiveListenerConfig.builder()
            .setDataTypes(requested)
            .setShouldUserActivityInfoBeRequested(canReadActivity)
            .setHealthEventTypes(healthEvents)
            .build()
    }

    @JvmStatic
    fun registerBlocking(context: Context): String? {
        return try {
            val client = HealthServices.getClient(context).passiveMonitoringClient
            val capabilities = client.getCapabilitiesAsync().get(25, TimeUnit.SECONDS)
            if (DataType.HEART_RATE_BPM !in capabilities.supportedDataTypesPassiveMonitoring) {
                return "HEART_RATE_UNSUPPORTED"
            }
            val config = listenerConfig(context, capabilities)
            client.setPassiveListenerServiceAsync(WmaxPassiveHealthService::class.java, config)
                .get(25, TimeUnit.SECONDS)
            null
        } catch (error: Exception) {
            error.message ?: "HEALTH_SERVICES_REGISTRATION_FAILED"
        }
    }

    @JvmStatic
    fun register(context: Context, callback: WearHealthRegistrationCallback) {
        val client = HealthServices.getClient(context).passiveMonitoringClient
        val capabilitiesFuture = client.getCapabilitiesAsync()
        capabilitiesFuture.addListener(
            {
                try {
                    val capabilities = capabilitiesFuture.get()
                    if (DataType.HEART_RATE_BPM !in capabilities.supportedDataTypesPassiveMonitoring) {
                        report(context, callback, false, "HEART_RATE_UNSUPPORTED")
                    } else {
                        val config = listenerConfig(context, capabilities)
                        val registration = client.setPassiveListenerServiceAsync(
                            WmaxPassiveHealthService::class.java,
                            config,
                        )
                        registration.addListener(
                            {
                                try {
                                    registration.get()
                                    val now = android.os.SystemClock.elapsedRealtime()
                                    if (now - lastFlushElapsed >= 300_000L || now < lastFlushElapsed) {
                                        lastFlushElapsed = now
                                        client.flushAsync()
                                    }
                                    listenWhileVisible(context, config)
                                    report(context, callback, true, null)
                                } catch (error: Exception) {
                                    report(context, callback,
                                        false,
                                        error.message ?: "HEALTH_SERVICES_REGISTRATION_FAILED",
                                    )
                                }
                            },
                            Executor { command -> command.run() },
                        )
                    }
                } catch (error: Exception) {
                    report(context, callback, false, error.message ?: "HEALTH_SERVICES_UNAVAILABLE")
                }
            },
            Executor { command -> command.run() },
        )
    }

    /** Re-route readings queued before pairing to the watch's own upload. */
    @JvmStatic
    fun flushOutbox(context: Context) = WearHealthOutbox.scheduleFlush(context)
}
