package com.example.platform_code_lab.sensors

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Level 2 — the sensor lab. One MethodChannel for questions ("which sensors are
 * there?"), six EventChannels for the data itself.
 *
 * The split is the lesson: anything with a single answer is a method; anything
 * that keeps producing values is a stream. Polling a MethodChannel in a Timer is
 * the mistake this level exists to prevent.
 */
object SensorChannels {

    const val METHOD_CHANNEL = "lab.platform_code_lab/sensors"

    private const val ACCELEROMETER = "lab.platform_code_lab/sensors/accelerometer"
    private const val GYROSCOPE = "lab.platform_code_lab/sensors/gyroscope"
    private const val MAGNETOMETER = "lab.platform_code_lab/sensors/magnetometer"
    private const val LIGHT = "lab.platform_code_lab/sensors/light"
    private const val PROXIMITY = "lab.platform_code_lab/sensors/proximity"
    private const val STEP_COUNTER = "lab.platform_code_lab/sensors/step"

    private const val PERMISSION_REQUEST_CODE = 4101

    /** Held while the system permission dialog is open; answer it in onRequestPermissionsResult. */
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var activity: Activity? = null

    fun register(activity: Activity, messenger: BinaryMessenger) {
        this.activity = activity
        val manager = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager

        val streams = listOf(
            ACCELEROMETER to VectorSensorStream(manager, Sensor.TYPE_ACCELEROMETER),
            GYROSCOPE to VectorSensorStream(manager, Sensor.TYPE_GYROSCOPE),
            MAGNETOMETER to VectorSensorStream(manager, Sensor.TYPE_MAGNETIC_FIELD),
            LIGHT to ScalarSensorStream(manager, Sensor.TYPE_LIGHT),
            PROXIMITY to ProximityStream(manager),
            STEP_COUNTER to StepStream(manager, activity.applicationContext),
        )
        // Every EventChannel needs its own handler object: the handler *is* the
        // subscription state (listener + sink), so sharing one across channels
        // would mix the streams together.
        for ((name, handler) in streams) {
            EventChannel(messenger, name).setStreamHandler(handler)
        }

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "availability" -> result.success(availability(manager))

                "sensorInfo" -> result.success(
                    listOf(
                        Sensor.TYPE_ACCELEROMETER,
                        Sensor.TYPE_GYROSCOPE,
                        Sensor.TYPE_MAGNETIC_FIELD,
                        Sensor.TYPE_LIGHT,
                        Sensor.TYPE_PROXIMITY,
                        Sensor.TYPE_STEP_COUNTER,
                    ).mapNotNull { type -> sensorInfo(manager, type) }
                )

                "dailySteps" -> result.success(stepSnapshotMap(StepCounter.current(context())))

                "resetDailySteps" -> result.success(stepSnapshotMap(StepCounter.reset(context())))

                "hasActivityPermission" -> result.success(hasActivityPermission())

                "requestActivityPermission" -> requestActivityPermission(result)

                else -> result.notImplemented()
            }
        }
    }

    private fun context(): Context = activity?.applicationContext
        ?: throw IllegalStateException("SensorChannels.register was not called")

    /**
     * Keys match the Dart side's sensor list. A missing sensor is normal on
     * emulators (no step counter, no proximity), so this is data, not an error.
     */
    private fun availability(manager: SensorManager): Map<String, Boolean> = mapOf(
        "accelerometer" to (manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null),
        "gyroscope" to (manager.getDefaultSensor(Sensor.TYPE_GYROSCOPE) != null),
        "magnetometer" to (manager.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD) != null),
        "light" to (manager.getDefaultSensor(Sensor.TYPE_LIGHT) != null),
        "proximity" to (manager.getDefaultSensor(Sensor.TYPE_PROXIMITY) != null),
        "stepCounter" to (manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null),
    )

    private fun sensorInfo(manager: SensorManager, type: Int): Map<String, Any?>? {
        val sensor = manager.getDefaultSensor(type) ?: return null
        return mapOf(
            "key" to keyFor(type),
            "name" to sensor.name,
            "vendor" to sensor.vendor,
            "type" to type,
            "maxRange" to sensor.maximumRange.toDouble(),
            "resolution" to sensor.resolution.toDouble(),
            "power" to sensor.power.toDouble(),
            "minDelayUs" to sensor.minDelay,
            // Hardware vs a software emulation: affects accuracy and power use.
            "isWakeUp" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP && sensor.isWakeUpSensor),
        )
    }

    private fun keyFor(type: Int): String = when (type) {
        Sensor.TYPE_ACCELEROMETER -> "accelerometer"
        Sensor.TYPE_GYROSCOPE -> "gyroscope"
        Sensor.TYPE_MAGNETIC_FIELD -> "magnetometer"
        Sensor.TYPE_LIGHT -> "light"
        Sensor.TYPE_PROXIMITY -> "proximity"
        Sensor.TYPE_STEP_COUNTER -> "stepCounter"
        else -> "unknown"
    }

    private fun stepSnapshotMap(snapshot: StepSnapshot): Map<String, Any?> = mapOf(
        "daily" to snapshot.daily,
        "raw" to snapshot.raw,
        "date" to snapshot.date,
    )

    // ------------------------------------------------------------------
    // ACTIVITY_RECOGNITION (Android 10+) gates TYPE_STEP_COUNTER.
    // ------------------------------------------------------------------

    private fun hasActivityPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return true // introduced in API 29
        val ctx = context()
        return ctx.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) ==
            PackageManager.PERMISSION_GRANTED
    }

    /**
     * Asks the system for the permission and answers the *pending* Dart call from
     * onRequestPermissionsResult. Result may only be used once, so it is cleared
     * before the callback is answered.
     */
    private fun requestActivityPermission(result: MethodChannel.Result) {
        if (hasActivityPermission()) {
            result.success(true)
            return
        }
        val activity = activity
        if (activity == null) {
            result.error("NO_ACTIVITY", "No Activity to ask for the permission.", null)
            return
        }
        if (pendingPermissionResult != null) {
            // A second request while the dialog is up would overwrite the first
            // Result and leave one Dart Future hanging forever.
            result.error("ALREADY_ASKING", "A permission dialog is already open.", null)
            return
        }
        pendingPermissionResult = result
        activity.requestPermissions(
            arrayOf(Manifest.permission.ACTIVITY_RECOGNITION),
            PERMISSION_REQUEST_CODE
        )
    }

    /** Called from MainActivity.onRequestPermissionsResult. Returns true if it was ours. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != PERMISSION_REQUEST_CODE) return false
        val result = pendingPermissionResult ?: return true
        pendingPermissionResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        result.success(granted)
        return true
    }
}
