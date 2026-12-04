package com.example.platform_code_lab.call

import android.os.Bundle
import org.json.JSONObject

/**
 * The five states a demo call can be in.
 *
 * `ANSWERING` exists on purpose: the gap between "the user pressed accept" and
 * "the audio pipeline is ready" is where real call apps show a spinner. Keeping
 * the state in the enum makes that gap visible instead of pretending it is instant.
 */
enum class CallState {
    RINGING,
    ANSWERING,
    ACTIVE,
    ENDED,
    MISSED,
    DECLINED;

    companion object {
        fun from(raw: String?): CallState = values().firstOrNull { it.name == raw } ?: RINGING
    }
}

/**
 * Everything the native screens need to draw a call, and nothing more.
 *
 * This type crosses three boundaries, so it has exactly three encoders:
 *  - [toBundle]   Intent extras (the notification -> Activity hop, and cold start)
 *  - [toJson]     SharedPreferences (the process died between those hops)
 *  - [toChannelMap] StandardMessageCodec (native -> Dart over the EventChannel)
 *
 * Lesson: the call has to be describable as plain data, or the UI cannot be
 * rebuilt in a fresh process. Objects that live in memory only (a "call object")
 * vanish exactly when you need them most.
 */
data class CallSession(
    val callId: String,
    val callerName: String,
    val callerHandle: String,
    val startedAt: Long,
    val expiresAt: Long,
    val state: CallState,
) {

    val isRinging: Boolean
        get() = state == CallState.RINGING || state == CallState.ANSWERING

    fun toBundle(): Bundle = Bundle().apply {
        putString(K_CALL_ID, callId)
        putString(K_CALLER_NAME, callerName)
        putString(K_CALLER_HANDLE, callerHandle)
        putLong(K_STARTED_AT, startedAt)
        putLong(K_EXPIRES_AT, expiresAt)
        putString(K_STATE, state.name)
    }

    fun toJson(): String = JSONObject().apply {
        put(K_CALL_ID, callId)
        put(K_CALLER_NAME, callerName)
        put(K_CALLER_HANDLE, callerHandle)
        put(K_STARTED_AT, startedAt)
        put(K_EXPIRES_AT, expiresAt)
        put(K_STATE, state.name)
    }.toString()

    /** Keys are camelCase so the Dart model can read them without a mapping table. */
    fun toChannelMap(): Map<String, Any?> = hashMapOf(
        "callId" to callId,
        "callerName" to callerName,
        "callerHandle" to callerHandle,
        "startedAt" to startedAt,
        "expiresAt" to expiresAt,
        "state" to state.name,
        // Long -> Dart int. Handy for "3s left" labels without a second call.
        "secondsRemaining" to ((expiresAt - System.currentTimeMillis()) / 1000L).coerceAtLeast(0L),
    )

    companion object {
        /** How long the phone rings before the call is marked missed. */
        const val RING_TIMEOUT_MS = 45_000L

        private const val K_CALL_ID = "callId"
        private const val K_CALLER_NAME = "callerName"
        private const val K_CALLER_HANDLE = "callerHandle"
        private const val K_STARTED_AT = "startedAt"
        private const val K_EXPIRES_AT = "expiresAt"
        private const val K_STATE = "state"

        /**
         * Builds a session from the "incoming call" payload. A real backend sends
         * this over FCM/socket; the lab types it into a Dart TextField, which is
         * the same payload through a different pipe.
         */
        fun create(callerName: String, callerHandle: String, callId: String?): CallSession {
            val now = System.currentTimeMillis()
            return CallSession(
                callId = callId?.takeIf { it.isNotBlank() } ?: "call-$now",
                callerName = callerName.ifBlank { "Unknown caller" },
                callerHandle = callerHandle.ifBlank { "unknown" },
                startedAt = now,
                expiresAt = now + RING_TIMEOUT_MS,
                state = CallState.RINGING,
            )
        }

        fun fromBundle(bundle: Bundle?): CallSession? {
            if (bundle == null) return null
            val id = bundle.getString(K_CALL_ID) ?: return null
            return CallSession(
                callId = id,
                callerName = bundle.getString(K_CALLER_NAME) ?: "Unknown caller",
                callerHandle = bundle.getString(K_CALLER_HANDLE) ?: "unknown",
                startedAt = bundle.getLong(K_STARTED_AT, System.currentTimeMillis()),
                expiresAt = bundle.getLong(K_EXPIRES_AT, System.currentTimeMillis() + RING_TIMEOUT_MS),
                state = CallState.from(bundle.getString(K_STATE)),
            )
        }

        fun fromJson(raw: String?): CallSession? {
            if (raw.isNullOrBlank()) return null
            return try {
                val json = JSONObject(raw)
                CallSession(
                    callId = json.getString(K_CALL_ID),
                    callerName = json.optString(K_CALLER_NAME, "Unknown caller"),
                    callerHandle = json.optString(K_CALLER_HANDLE, "unknown"),
                    startedAt = json.optLong(K_STARTED_AT, System.currentTimeMillis()),
                    expiresAt = json.optLong(K_EXPIRES_AT, System.currentTimeMillis() + RING_TIMEOUT_MS),
                    state = CallState.from(json.optString(K_STATE, CallState.RINGING.name)),
                )
            } catch (error: Exception) {
                // Corrupt prefs must never crash the call screen: a call with no
                // state is better than an app that dies while the phone rings.
                null
            }
        }
    }
}
