package com.example.platform_code_lab.call

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives the Answer / Decline / End actions from the notification.
 *
 * Notification actions cannot call a service method directly, so they send a
 * broadcast that names the action. A receiver is used (not an Activity) because
 * answering a call must never open the app UI: it is a background operation.
 *
 * The receiver is not exported; the intents are explicit and only this app can
 * build them.
 */
class CallActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val callId = intent.getStringExtra(CallActions.EXTRA_CALL_ID) ?: return
        CallService.control(context, action, callId)
    }
}
