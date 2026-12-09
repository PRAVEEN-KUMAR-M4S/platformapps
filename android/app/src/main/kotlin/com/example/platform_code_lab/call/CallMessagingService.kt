package com.example.platform_code_lab.call

import android.content.Intent
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingService

/**
 * The bridge from an incoming FCM push to the native call screen.
 *
 * Why this does not live in Dart:
 *  - an FCM data push that arrives while the app is backgrounded or killed can
 *    only run native code; the Dart isolate is not started, so a MethodChannel
 *    call has no receiver
 *  - the platform can launch an Activity from a notification's full-screen
 *    intent, and [CallService] already posts exactly that notification
 *
 * So the flow is: push -> this service -> [CallService] (ringtone, vibration,
 * notification with full-screen intent) -> [CallActivity] (the call screen).
 *
 * IMPORTANT for the sender: this code only runs for a **data-only** message.
 * If the push contains a `notification` block, Android draws that notification
 * itself when the app is not in the foreground and never calls this method.
 *
 * The class extends the FlutterFire base service and calls `super` first, so a
 * push that is not a call still reaches Dart's `onMessage` /
 * `onMessageOpenedApp` listeners unchanged.
 */
class CallMessagingService : FlutterFirebaseMessagingService() {

    companion object {
        private const val TAG = "CallMessagingService"
    }

    override fun onMessageReceived(message: RemoteMessage) {
        // Dart listeners keep working (foreground banner, tap-to-open, other
        // push types). Our work happens after it, so a throw here cannot stop
        // Flutter from receiving the message.
        super.onMessageReceived(message)

        val data = message.data
        val callId = first(data, "call_id", "callId", "id")
        Log.i(
            TAG,
            "Push received (priority=${message.priority}, hasNotification=${message.notification != null}, " +
                "callId=$callId, keys=${data.keys})",
        )
        if (callId.isNullOrBlank()) {
            // Not a call push (token refresh notice, chat, etc.): nothing to ring.
            return
        }

        val session = CallSession.create(
            callerName = first(data, "caller_name", "callerName", "from_name")
                ?: message.notification?.title.orEmpty(),
            // The handle is only shown as the small line under the name. Caller
            // id is the most useful value; room id is a fallback so the screen is
            // never blank.
            callerHandle = first(
                data,
                "caller_handle",
                "callerHandle",
                "caller_id",
                "caller_user_id",
                "room_id",
                "roomId",
            ).orEmpty(),
            callId = callId,
        )

        ring(session)
    }

    /**
     * Starts the ringing state, and never leaves the user with nothing.
     *
     * From Android 12 a background app may not start a foreground service, with
     * one exception: it is processing a high-priority FCM message. When that
     * exception does not apply, the service start throws. The call must still be
     * visible, so we post the same notification directly — its full-screen
     * intent still opens [CallActivity] when the device is locked.
     */
    private fun ring(session: CallSession) {
        // App is open and visible: a full-screen intent is deliberately
        // downgraded to a heads-up banner, so open the screen ourselves.
        if (isAppVisible() && openScreen(session)) {
            Log.i(TAG, "App visible: opened the call screen for ${session.callId}")
        }

        try {
            CallService.start(this, session)
            Log.i(TAG, "Ringing via CallService for ${session.callId}")
            return
        } catch (error: Exception) {
            Log.w(TAG, "CallService refused to start for ${session.callId}", error)
        }

        // Fallback: no foreground service, same notification.
        try {
            CallNotifications.ensureChannels(this)
            NotificationManagerCompat.from(this)
                .notify(CallNotifications.ID_INCOMING, CallNotifications.incoming(this, session))
            Log.i(TAG, "Posted the call notification directly for ${session.callId}")
        } catch (error: Exception) {
            Log.e(TAG, "Could not show anything for ${session.callId}", error)
        }
    }

    private fun openScreen(session: CallSession): Boolean = try {
        startActivity(
            CallActions
                .callActivityIntent(this, session, managedByService = true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        true
    } catch (error: Exception) {
        // Background activity start is blocked on Android 10+: the notification
        // is then the only legal way in.
        Log.w(TAG, "Could not open the call screen directly", error)
        false
    }

    /**
     * True only while one of this app's activities is on screen. The check is
     * restricted to our own process, so no other app's state is read.
     */
    private fun isAppVisible(): Boolean {
        val manager = getSystemService(android.app.ActivityManager::class.java) ?: return false
        return try {
            manager.getRunningAppProcesses()
                ?.firstOrNull { it.pid == android.os.Process.myPid() }
                ?.importance == android.app.ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
        } catch (error: Exception) {
            false
        }
    }

    /** The payload key spelling depends on the sender; accept the common ones. */
    private fun first(data: Map<String, String>, vararg keys: String): String? {
        for (key in keys) {
            val value = data[key]
            if (!value.isNullOrBlank()) return value
        }
        return null
    }
}
