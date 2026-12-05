package com.example.platform_code_lab.sensors

import android.content.Context
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** One consistent snapshot of the step counter, as Dart receives it. */
data class StepSnapshot(val daily: Int, val raw: Long, val date: String)

/**
 * Turns the raw "steps since boot" counter into a daily count.
 *
 * Why native and not Dart: the counter must survive the app being killed, and it
 * already lives behind a hardware sensor here, so SharedPreferences next to the
 * sensor code is the shortest correct path. `shared_preferences` on Dart would do
 * the same thing with an extra plugin in between.
 */
object StepCounter {

    private const val PREFS = "lab_step_counter"
    private const val KEY_DATE = "date"
    private const val KEY_DAILY = "daily"
    private const val KEY_LAST_RAW = "last_raw"

    /** java.time needs API 26 and minSdk is lower here, so the old formatter stays. */
    fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun current(context: Context): StepSnapshot {
        val p = prefs(context)
        val today = today()
        val storedDate = p.getString(KEY_DATE, null)
        // A new day starts at zero; the hardware counter keeps climbing regardless.
        val daily = if (storedDate == today) p.getInt(KEY_DAILY, 0) else 0
        return StepSnapshot(daily, p.getLong(KEY_LAST_RAW, -1L), today)
    }

    fun reset(context: Context): StepSnapshot {
        val p = prefs(context)
        p.edit()
            .putString(KEY_DATE, today())
            .putInt(KEY_DAILY, 0)
            // Baseline cleared: the next event re-baselines, so the reset sticks.
            .putLong(KEY_LAST_RAW, -1L)
            .apply()
        return StepSnapshot(0, -1L, today())
    }

    /**
     * Adds the delta since the last event to today's total.
     *
     * The delta is the whole trick: `raw` is steps since boot, so it must be
     * differenced. Two edge cases matter:
     *  - raw < lastRaw  -> the device rebooted (or the counter reset): re-baseline.
     *  - first event of the day -> no baseline yet, so add zero.
     */
    fun record(context: Context, raw: Long): StepSnapshot {
        val p = prefs(context)
        val today = today()
        val storedDate = p.getString(KEY_DATE, null)
        val sameDay = storedDate == today

        var daily = if (sameDay) p.getInt(KEY_DAILY, 0) else 0
        val lastRaw = if (sameDay) p.getLong(KEY_LAST_RAW, -1L) else -1L

        if (lastRaw >= 0L && raw > lastRaw) {
            daily += (raw - lastRaw).toInt()
        }

        p.edit()
            .putString(KEY_DATE, today)
            .putInt(KEY_DAILY, daily)
            .putLong(KEY_LAST_RAW, raw)
            .apply()

        return StepSnapshot(daily, raw, today)
    }
}
