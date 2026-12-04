package com.example.platform_code_lab.call

import android.content.Context
import android.content.Intent
import com.example.platform_code_lab.MainActivity

/**
 * One place for every string that crosses a process/component boundary.
 *
 * These are *not* channel method names (those live in CallChannels). They are
 * Intent actions, used between:
 *   notification action -> CallActionReceiver -> CallService
 *   CallService          -> CallActivity (via the notification's full-screen intent)
 *
 * Actions are namespaced with the application id so they cannot collide with
 * another app's broadcasts. They are explicit intents (component set), so the
 * receiver does not need to be exported at all.
 */
object CallActions {
    private const val PREFIX = "com.example.platform_code_lab.call.action."

    const val ACTION_START = PREFIX + "START"
    const val ACTION_ANSWER = PREFIX + "ANSWER"
    const val ACTION_DECLINE = PREFIX + "DECLINE"
    const val ACTION_END = PREFIX + "END"

    const val EXTRA_SESSION = "extra_session"
    const val EXTRA_CALL_ID = "extra_call_id"

    /**
     * True when CallService owns the call (lessons 14-17).
     * False for lesson 13, which launches the screen with no service behind it,
     * so the very first lesson has no ringtone and no notification to debug.
     */
    const val EXTRA_MANAGED_BY_SERVICE = "extra_managed_by_service"

    fun serviceIntent(
        context: Context,
        action: String,
        session: CallSession? = null,
        callId: String? = null,
    ): Intent = Intent(context, CallService::class.java).apply {
        this.action = action
        session?.let { putExtra(EXTRA_SESSION, it.toBundle()) }
        callId?.let { putExtra(EXTRA_CALL_ID, it) }
    }

    /**
     * The Intent behind the full-screen intent *and* the notification's tap
     * target. Same Intent for both, so there is one code path into the screen.
     */
    fun callActivityIntent(
        context: Context,
        session: CallSession,
        managedByService: Boolean,
    ): Intent = Intent(context, CallActivity::class.java).apply {
        putExtra(EXTRA_SESSION, session.toBundle())
        putExtra(EXTRA_MANAGED_BY_SERVICE, managedByService)
        putExtra(EXTRA_CALL_ID, session.callId)
    }

    /** Used by the "missed call" notification to bring the app back to Flutter. */
    fun mainAppIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
}
