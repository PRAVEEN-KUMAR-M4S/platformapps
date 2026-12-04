package com.example.platform_code_lab.call

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import com.example.platform_code_lab.R

/**
 * All notification construction for the call demo.
 *
 * The important single line is `setFullScreenIntent(screenIntent, true)`.
 * Without it, an incoming call is a banner and nothing else. With it, the
 * system launches CallActivity over the keyguard — but only when the device is
 * locked/off. Unlocked, the system deliberately downgrades it to a heads-up
 * notification; that is not a bug you can code around (see lesson 14).
 */
object CallNotifications {

    const val CHANNEL_INCOMING = "lab_incoming_call"
    const val CHANNEL_ONGOING = "lab_ongoing_call"
    const val CHANNEL_MISSED = "lab_missed_calls"

    const val ID_INCOMING = 4201
    const val ID_ONGOING = 4202
    const val ID_MISSED = 4203

    /**
     * Channels are immutable after creation: changing importance here does
     * nothing on an install that already created the channel. Uninstall or
     * change the id while iterating.
     */
    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return

        if (manager.getNotificationChannel(CHANNEL_INCOMING) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_INCOMING,
                    "Incoming calls (lab)",
                    // HIGH is required for a full-screen intent to be considered
                    // at all; LOW channels never escalate to the screen.
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Full-screen incoming call screen"
                    // The service plays the ringtone itself, so the notification
                    // must stay silent or you get two ringtones.
                    setSound(null, null)
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
            )
        }

        if (manager.getNotificationChannel(CHANNEL_ONGOING) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ONGOING,
                    "Ongoing calls (lab)",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "Required while the call foreground service runs"
                    setSound(null, null)
                    enableVibration(false)
                }
            )
        }

        if (manager.getNotificationChannel(CHANNEL_MISSED) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_MISSED,
                    "Missed calls (lab)",
                    NotificationManager.IMPORTANCE_DEFAULT,
                )
            )
        }
    }

    fun incoming(context: Context, session: CallSession): Notification {
        ensureChannels(context)
        val screenIntent = PendingIntent.getActivity(
            context,
            session.callId.hashCode(),
            CallActions.callActivityIntent(context, session, managedByService = true),
            pendingFlags(),
        )

        return NotificationCompat.Builder(context, CHANNEL_INCOMING)
            .setSmallIcon(R.drawable.ic_stat_call)
            .setContentTitle(session.callerName)
            .setContentText("Incoming call")
            .setSubText(session.callerHandle)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            // The whole lesson, in one line.
            .setFullScreenIntent(screenIntent, true)
            .setContentIntent(screenIntent)
            .addAction(0, "Decline", actionIntent(context, CallActions.ACTION_DECLINE, session))
            .addAction(0, "Answer", actionIntent(context, CallActions.ACTION_ANSWER, session))
            .build()
    }

    /** Shown while the call is active so the foreground service has a notification. */
    fun ongoing(context: Context, session: CallSession, label: String): Notification {
        ensureChannels(context)
        val openScreen = PendingIntent.getActivity(
            context,
            session.callId.hashCode() + 7,
            CallActions.callActivityIntent(context, session, managedByService = true),
            pendingFlags(),
        )

        return NotificationCompat.Builder(context, CHANNEL_ONGOING)
            .setSmallIcon(R.drawable.ic_stat_call)
            .setContentTitle(session.callerName)
            .setContentText(label)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setOngoing(true)
            .setSilent(true)
            .setContentIntent(openScreen)
            .addAction(0, "End", actionIntent(context, CallActions.ACTION_END, session))
            .build()
    }

    fun missed(context: Context, session: CallSession): Notification {
        ensureChannels(context)
        val openApp = PendingIntent.getActivity(
            context,
            session.callId.hashCode() + 13,
            CallActions.mainAppIntent(context),
            pendingFlags(),
        )

        return NotificationCompat.Builder(context, CHANNEL_MISSED)
            .setSmallIcon(R.drawable.ic_stat_call)
            .setContentTitle("Missed call")
            .setContentText(session.callerName)
            .setCategory(NotificationCompat.CATEGORY_MISSED_CALL)
            .setAutoCancel(true)
            .setContentIntent(openApp)
            .build()
    }

    private fun actionIntent(context: Context, action: String, session: CallSession): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            (session.callId + action).hashCode(),
            Intent(context, CallActionReceiver::class.java).apply {
                this.action = action
                putExtra(CallActions.EXTRA_CALL_ID, session.callId)
            },
            pendingFlags(),
        )

    /**
     * IMMUTABLE is mandatory from Android 12 or the call throws.
     * UPDATE_CURRENT is what lets a re-used request code pick up new extras
     * instead of replaying the first caller's name forever.
     */
    private fun pendingFlags(): Int =
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
}
