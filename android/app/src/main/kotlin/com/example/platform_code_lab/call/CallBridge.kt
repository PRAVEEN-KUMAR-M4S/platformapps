package com.example.platform_code_lab.call

import io.flutter.plugin.common.EventChannel

/**
 * The single in-process point where call state changes become visible.
 *
 * Two audiences, one source of truth:
 *  - native listeners (CallActivity) so the screen updates while Flutter is dead
 *  - the Dart EventChannel sink, so the app sees the same events when it is alive
 *
 * Buffering matters. Dart is frequently not listening when the interesting
 * event happens: the app was killed, the Activity answered the call, then the
 * user opened the app. Events emitted before `onListen` are queued and flushed
 * on attach, so the app learns what happened instead of seeing a silent state.
 *
 * Everything here is called on the platform main thread (Service and Activity
 * both run there), which is what EventChannel.EventSink requires.
 */
object CallBridge {

    private val listeners = mutableSetOf<(CallSession) -> Unit>()
    private val bufferedEvents = mutableListOf<Map<String, Any?>>()
    private var sink: EventChannel.EventSink? = null

    var current: CallSession? = null
        private set

    /** Set while a call is unresolved; cleared when Dart consumes it. */
    var pendingCallId: String? = null

    fun setEventSink(newSink: EventChannel.EventSink?) {
        sink = newSink
        if (newSink == null) return
        // 1) snapshot so a late listener is never blind to the current call
        current?.let { newSink.success(it.toChannelMap()) }
        // 2) everything that happened while nobody was listening
        bufferedEvents.forEach { newSink.success(it) }
        bufferedEvents.clear()
    }

    fun update(session: CallSession, reason: String? = null) {
        current = session
        if (session.state == CallState.RINGING) {
            pendingCallId = session.callId
        }
        // Native listeners first: the call screen must never wait for Dart.
        listeners.toList().forEach { listener -> listener(session) }

        val event = hashMapOf<String, Any?>(
            "callId" to session.callId,
            "callerName" to session.callerName,
            "state" to session.state.name,
            "reason" to reason,
            "startedAt" to session.startedAt,
        )
        val activeSink = sink
        if (activeSink == null) {
            bufferedEvents.add(event)
            if (bufferedEvents.size > 20) bufferedEvents.removeAt(0)
        } else {
            activeSink.success(event)
        }
    }

    fun addListener(listener: (CallSession) -> Unit) {
        listeners.add(listener)
        current?.let(listener)
    }

    fun removeListener(listener: (CallSession) -> Unit) {
        listeners.remove(listener)
    }
}
