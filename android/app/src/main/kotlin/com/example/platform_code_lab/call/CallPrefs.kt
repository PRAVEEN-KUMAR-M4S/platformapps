package com.example.platform_code_lab.call

import android.content.Context

/**
 * SharedPreferences is enough here because a call is one small record.
 *
 * Two keys, not one, on purpose:
 *  - KEY_ACTIVE holds the call that is happening *now* (cleared when it ends)
 *  - KEY_LAST holds the most recently finished call, so Dart can still report
 *    "that call you answered while the app was closed ended 2 minutes ago"
 *
 * If you only kept KEY_ACTIVE, every cold start after a call would correctly
 * find nothing and incorrectly lose the outcome. That is the bug lesson 16 is about.
 */
object CallPrefs {
    private const val FILE = "platform_code_lab_calls"
    private const val KEY_ACTIVE = "active_call"
    private const val KEY_LAST = "last_call"

    private fun prefs(context: Context) = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun saveActive(context: Context, session: CallSession) {
        prefs(context).edit().putString(KEY_ACTIVE, session.toJson()).apply()
    }

    fun clearActive(context: Context) {
        prefs(context).edit().remove(KEY_ACTIVE).apply()
    }

    fun loadActive(context: Context): CallSession? =
        CallSession.fromJson(prefs(context).getString(KEY_ACTIVE, null))

    fun saveLast(context: Context, session: CallSession) {
        prefs(context).edit().putString(KEY_LAST, session.toJson()).apply()
    }

    fun loadLast(context: Context): CallSession? =
        CallSession.fromJson(prefs(context).getString(KEY_LAST, null))
}
