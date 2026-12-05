package com.example.platform_code_lab.sensors

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/**
 * Base class for "one EventChannel <-> one Sensor".
 *
 * The two callbacks that matter are onListen and onCancel:
 *
 *   Dart: stream.listen(...)        -> native: onListen  -> registerListener
 *   Dart: subscription.cancel()     -> native: onCancel  -> unregisterListener
 *
 * Everything a sensor produces is *pushed* to Dart, so a MethodChannel (call and
 * wait for a reply) is the wrong shape: you would have to poll. EventChannel is
 * the one-way street, and the sink is only valid between onListen and onCancel.
 */
abstract class SensorStream(protected val manager: SensorManager) :
    EventChannel.StreamHandler {

    private var listener: SensorEventListener? = null
    private var sink: EventChannel.EventSink? = null
    private var lastAccuracy: Int = 0

    /** android.hardware.Sensor.TYPE_* this channel subscribes to. */
    protected abstract val sensorType: Int

    /**
     * SENSOR_DELAY_GAME is ~20 ms (~50 Hz), SENSOR_DELAY_UI ~60 ms.
     * A faster period does not mean faster data: the hardware caps it, and every
     * extra event crosses the platform channel, so do not ask for more than you draw.
     */
    protected open val samplingPeriodUs: Int = SensorManager.SENSOR_DELAY_GAME

    /** The payload shape of this channel, without the common fields the base adds. */
    protected abstract fun payload(event: SensorEvent): Map<String, Any?>

    /** Called once the sensor was resolved, for subclasses that need its metadata. */
    protected open fun onSensorAvailable(sensor: Sensor) {}

    final override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        if (listener != null) {
            // A second listen() on the same EventChannel would otherwise leak the
            // first listener and double every event. Better to fail loudly.
            events.error(
                "ALREADY_LISTENING",
                "Only one subscription per sensor channel; cancel the first one.",
                null
            )
            return
        }

        // getDefaultSensor returns null when the hardware (or the emulator) has no
        // such sensor. That is normal, not an exception: report it and let the UI
        // show "not available" instead of crashing.
        val sensor = manager.getDefaultSensor(sensorType)
        if (sensor == null) {
            events.error("NO_SENSOR", "No sensor of type $sensorType on this device.", sensorType)
            return
        }

        onSensorAvailable(sensor)
        sink = events

        val newListener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                // Called on the thread that registered the listener: the main looper
                // here. Keep this cheap; the codec copy happens on this call too.
                val map = HashMap<String, Any?>(payload(event))
                // event.accuracy is deprecated in API 34; onAccuracyChanged is the
                // supported source. It arrives after the first reading on most devices.
                map["accuracy"] = if (event.accuracy != 0) event.accuracy else lastAccuracy
                // Hardware timestamp, nanoseconds since boot. Comparing it to
                // SystemClock is how you spot a stale or duplicated stream.
                map["timestampNanos"] = event.timestamp
                sink?.success(map)
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
                lastAccuracy = accuracy
            }
        }

        listener = newListener
        // Explicit main-looper handler: sensor callbacks then arrive on the UI
        // thread, which is where the channel belongs. Move to a HandlerThread if a
        // future lesson does real work per event.
        manager.registerListener(
            newListener,
            sensor,
            samplingPeriodUs,
            Handler(Looper.getMainLooper())
        )
    }

    final override fun onCancel(arguments: Any?) {
        // Must unregister, or the radio/sensor keeps running with no consumer and
        // the battery drain looks like a bug in Flutter.
        listener?.let { manager.unregisterListener(it) }
        listener = null
        sink = null
    }

    /** Called when the engine goes away; onCancel is not guaranteed in that case. */
    fun dispose() {
        listener?.let { manager.unregisterListener(it) }
        listener = null
        sink = null
    }
}

/** Accelerometer (m/s^2) and gyroscope (rad/s): three axes. */
class VectorSensorStream(
    manager: SensorManager,
    override val sensorType: Int,
    private val periodUs: Int = SensorManager.SENSOR_DELAY_GAME,
) : SensorStream(manager) {

    override val samplingPeriodUs: Int = periodUs

    override fun payload(event: SensorEvent): Map<String, Any?> = mapOf(
        "x" to event.values[0].toDouble(),
        "y" to event.values[1].toDouble(),
        "z" to event.values[2].toDouble(),
    )
}

/** Ambient light (lux): a single value. */
class ScalarSensorStream(
    manager: SensorManager,
    override val sensorType: Int,
    private val periodUs: Int = SensorManager.SENSOR_DELAY_NORMAL,
) : SensorStream(manager) {

    override val samplingPeriodUs: Int = periodUs

    override fun payload(event: SensorEvent): Map<String, Any?> = mapOf(
        "value" to event.values[0].toDouble(),
    )
}

/**
 * Proximity is an *on-change* sensor: most devices report only two values, the
 * near distance and the far distance (often 0.0 and the max range). Do not expect
 * a continuous distance in centimetres.
 */
class ProximityStream(
    manager: SensorManager,
    private val periodUs: Int = SensorManager.SENSOR_DELAY_NORMAL,
) : SensorStream(manager) {

    override val sensorType: Int = Sensor.TYPE_PROXIMITY
    override val samplingPeriodUs: Int = periodUs

    private var maxRange: Float = 0f

    override fun onSensorAvailable(sensor: Sensor) {
        maxRange = sensor.maximumRange
    }

    override fun payload(event: SensorEvent): Map<String, Any?> {
        val value = event.values[0]
        return mapOf(
            "value" to value.toDouble(),
            "maxRange" to maxRange.toDouble(),
            // "near" is a convention, not a platform guarantee: anything below the
            // maximum range means something is in front of the sensor.
            "isNear" to (maxRange > 0f && value < maxRange),
        )
    }
}

/**
 * TYPE_STEP_COUNTER reports steps *since boot*, so the raw number is useless in a
 * UI. The persisted daily count is the interesting value; see [StepCounter].
 *
 * This sensor also needs the ACTIVITY_RECOGNITION runtime permission on Android 10+,
 * otherwise it silently delivers nothing.
 */
class StepStream(
    manager: SensorManager,
    private val context: Context,
) : SensorStream(manager) {

    override val sensorType: Int = Sensor.TYPE_STEP_COUNTER
    override val samplingPeriodUs: Int = SensorManager.SENSOR_DELAY_NORMAL

    override fun payload(event: SensorEvent): Map<String, Any?> {
        val raw = event.values[0].toLong()
        val snapshot = StepCounter.record(context, raw)
        return mapOf(
            "daily" to snapshot.daily,
            "raw" to snapshot.raw,
            "date" to snapshot.date,
        )
    }
}
