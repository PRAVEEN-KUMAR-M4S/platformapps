package com.example.platform_code_lab.call

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The Dart-facing half of Level 3.
 *
 * One MethodChannel for commands, one EventChannel for state. Splitting them is
 * the whole point of lessons 15 and 16: a command has a caller who is waiting
 * for a reply, a state change does not — it happens while Dart may not even be
 * running.
 *
 * MethodChannel methods:
 *   showCallScreen            lesson 13: open the native screen, no service
 *   triggerIncomingCall       lessons 14+: notification + service + full-screen intent
 *   answer / decline / end    control the running call (callId as String arg)
 *   status                    { canUseFullScreenIntent, notificationsEnabled }
 *   currentCall               snapshot of the live call, or null
 *   consumePendingCall        the call the app missed while it was closed
 *   requestNotificationPermission / openFullScreenIntentSettings
 */
object CallChannels {

    const val METHOD_CHANNEL = "lab.platform_code_lab/call"
    const val EVENT_CHANNEL = "lab.platform_code_lab/call_events"

    private const val REQUEST_POST_NOTIFICATIONS = 9101

    fun register(activity: Activity, messenger: BinaryMessenger) {
        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    // Flush buffered events + current snapshot (see CallBridge).
                    CallBridge.setEventSink(events)
                }

                override fun onCancel(arguments: Any?) {
                    // Dart stopped listening (screen disposed). Keep buffering.
                    CallBridge.setEventSink(null)
                }
            },
        )

        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "showCallScreen" -> {
                    val session = readSession(call)
                    val intent = CallActions
                        .callActivityIntent(activity, session, managedByService = false)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    activity.startActivity(intent)
                    result.success(true)
                }

                "triggerIncomingCall" -> {
                    val session = readSession(call)
                    CallService.start(activity, session)
                    result.success(true)
                }

                "answer" -> control(activity, call, CallActions.ACTION_ANSWER, result)
                "decline" -> control(activity, call, CallActions.ACTION_DECLINE, result)
                "end" -> control(activity, call, CallActions.ACTION_END, result)

                "status" -> result.success(
                    hashMapOf(
                        "canUseFullScreenIntent" to canUseFullScreenIntent(activity),
                        "notificationsEnabled" to
                            NotificationManagerCompat.from(activity).areNotificationsEnabled(),
                    ),
                )

                "currentCall" -> result.success(CallBridge.current?.toChannelMap())

                "consumePendingCall" -> {
                    CallBridge.pendingCallId = null
                    val session = CallBridge.current
                        ?: CallPrefs.loadActive(activity)
                        ?: CallPrefs.loadLast(activity)
                    result.success(session?.toChannelMap())
                }

                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        activity.requestPermissions(
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            REQUEST_POST_NOTIFICATIONS,
                        )
                    }
                    // The user's answer arrives in onRequestPermissionsResult, not
                    // here: caller should re-read status() after returning.
                    result.success(true)
                }

                "openFullScreenIntentSettings" -> {
                    activity.startActivity(settingsIntent(activity).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun control(
        activity: Activity,
        call: MethodCall,
        action: String,
        result: MethodChannel.Result,
    ) {
        val callId = call.arguments as? String
        if (callId.isNullOrBlank()) {
            result.error("BAD_ARGS", "Pass the callId as a String argument", null)
            return
        }
        CallService.control(activity, action, callId)
        result.success(true)
    }

    private fun readSession(call: MethodCall): CallSession {
        val args = call.arguments as? Map<*, *>
        val name = (args?.get("callerName") as? String).orEmpty()
        val handle = (args?.get("callerHandle") as? String).orEmpty()
        val callId = args?.get("callId") as? String
        return CallSession.create(name, handle, callId)
    }

    /**
     * Android 14 turned USE_FULL_SCREEN_INTENT into a special app access
     * permission. Below 34 it is a normal install-time permission, so true.
     */
    private fun canUseFullScreenIntent(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
        val manager = context.getSystemService(NotificationManager::class.java) ?: return false
        return manager.canUseFullScreenIntent()
    }

    private fun settingsIntent(context: Context): Intent =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            Intent(
                Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                Uri.parse("package:${context.packageName}"),
            )
        } else {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        }
}
