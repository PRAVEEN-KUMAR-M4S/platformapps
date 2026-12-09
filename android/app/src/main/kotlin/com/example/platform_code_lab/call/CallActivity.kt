package com.example.platform_code_lab.call

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.WindowManager
import android.widget.TextView
import android.widget.Toast
import com.example.platform_code_lab.R

/**
 * The custom call screen: plain Android Views, started by a full-screen intent.
 *
 * Why this is not Flutter:
 *  - the Flutter engine needs 1-2 s to boot; the phone is ringing now
 *  - Flutter can only draw inside its own Activity, and it must be launched by
 *    the system as a call screen, which means a native Activity that shows over
 *    the keyguard
 *  - the Activity has to exist even when the Dart isolate was never started
 *
 * The Activity is deliberately dumb: it renders a [CallSession] and forwards
 * button presses to [CallService]. All state lives in the service, so rotation,
 * process death and "user opened the app instead" cannot corrupt the call.
 */
class CallActivity : Activity() {

    private var session: CallSession? = null
    private var managedByService = false
    private var handler: Handler? = null
    private var ticker: Runnable? = null

    /** Service updates arrive here while this screen is visible. */
    private val onSessionChanged: (CallSession) -> Unit = { updated ->
        val current = session
        if (current == null || updated.callId != current.callId) {
            // A different call is now active: this screen is stale.
            finish()
        } else {
            val stateChanged = updated.state != current.state
            session = updated
            if (stateChanged) render(updated)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        managedByService = intent.getBooleanExtra(CallActions.EXTRA_MANAGED_BY_SERVICE, false)
        // Three sources, in order of freshness: the Intent that opened us, the
        // active call from prefs (process was recreated), the in-memory bridge.
        session = CallSession.fromBundle(intent.getBundleExtra(CallActions.EXTRA_SESSION))
            ?: CallPrefs.loadActive(this)
            ?: CallBridge.current

        val value = session
        if (value == null) {
            // Opened with nothing to show (stale notification tap).
            Toast.makeText(this, "This call is no longer active", Toast.LENGTH_SHORT).show()
            finish()
            return
        }

        showOverKeyguard()
        handler = Handler(Looper.getMainLooper())
        if (managedByService) CallBridge.addListener(onSessionChanged)
        render(value)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val updated = CallSession.fromBundle(intent.getBundleExtra(CallActions.EXTRA_SESSION)) ?: return
        session = updated
        render(updated)
    }

    override fun onDestroy() {
        CallBridge.removeListener(onSessionChanged)
        stopTicker()
        super.onDestroy()
    }

    /**
     * The three flags that make a call screen a call screen.
     *
     * Without showWhenLocked the Activity is created but stays behind the
     * keyguard; without turnScreenOn it opens on a black screen; without
     * dismissing the keyguard the user has to swipe before answering.
     */
    private fun showOverKeyguard() {
        // Set the window flags first, and on every version. MIUI and other vendor
        // ROMs do not always apply setShowWhenLocked()/setTurnScreenOn(): the
        // window then has neither flag, so a locked phone keeps ringing with the
        // screen off and the call UI stays behind the keyguard. The explicit
        // flags are what the window manager actually reads.
        @Suppress("DEPRECATION")
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
        )
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        // Keep the platform's own bookkeeping in sync too (keyguard occlusion and
        // screen-on accounting are tracked per Activity, not per window flag).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }

        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && keyguard?.isKeyguardLocked == true) {
            // null callback: we do not need to wait, the call UI is already drawn.
            keyguard.requestDismissKeyguard(this, null)
        }
    }

    private fun render(value: CallSession) {
        when (value.state) {
            CallState.RINGING, CallState.ANSWERING -> showRinging(value)
            CallState.ACTIVE -> showInCall(value)
            CallState.ENDED, CallState.DECLINED, CallState.MISSED -> {
                stopTicker()
                finish()
            }
        }
    }

    private fun showRinging(value: CallSession) {
        stopTicker()
        setContentView(R.layout.activity_call)
        findViewById<TextView>(R.id.call_caller_name).text = value.callerName
        findViewById<TextView>(R.id.call_caller_handle).text = value.callerHandle

        findViewById<View>(R.id.call_accept).setOnClickListener { answerPressed() }
        findViewById<View>(R.id.call_decline).setOnClickListener { declinePressed() }
    }

    private fun showInCall(value: CallSession) {
        setContentView(R.layout.activity_in_call)
        findViewById<TextView>(R.id.in_call_name).text = value.callerName
        findViewById<TextView>(R.id.in_call_handle).text = value.callerHandle

        // Demo controls: they change the label, not the audio, because this lab
        // has no media stream. The point is where the state lives, not the DSP.
        val muteLabel = findViewById<TextView>(R.id.in_call_mute_label)
        findViewById<View>(R.id.in_call_mute).setOnClickListener {
            val muted = muteLabel.tag == "muted"
            muteLabel.tag = if (muted) "live" else "muted"
            muteLabel.text = if (muted) "Mute" else "Muted"
        }

        val speakerLabel = findViewById<TextView>(R.id.in_call_speaker_label)
        findViewById<View>(R.id.in_call_speaker).setOnClickListener {
            val on = speakerLabel.tag == "on"
            speakerLabel.tag = if (on) "off" else "on"
            speakerLabel.text = if (on) "Speaker" else "Speaker on"
        }

        findViewById<View>(R.id.in_call_end).setOnClickListener { endPressed() }
        findViewById<TextView>(R.id.in_call_open_app).setOnClickListener { openFlutterApp() }

        startTicker(value.startedAt)
    }

    // ---------------------------------------------------------------------
    // Buttons
    // ---------------------------------------------------------------------

    private fun answerPressed() {
        val current = session ?: return
        if (managedByService) {
            // The service owns the call: ask it to answer, then wait for the
            // ACTIVE event. Do not flip local state, or the screen will show a
            // call that the audio layer never started.
            CallService.control(this, CallActions.ACTION_ANSWER, current.callId)
        } else {
            // Lesson 13 has no service behind it on purpose: the state change is
            // local and the notes say so.
            val answered = current.copy(state = CallState.ACTIVE, startedAt = System.currentTimeMillis())
            session = answered
            render(answered)
        }
    }

    private fun declinePressed() {
        val current = session ?: return
        if (managedByService) CallService.control(this, CallActions.ACTION_DECLINE, current.callId)
        finish()
    }

    private fun endPressed() {
        val current = session ?: return
        if (managedByService) CallService.control(this, CallActions.ACTION_END, current.callId)
        finish()
    }

    /**
     * The hand-off point of lesson 17: native UI while ringing and during the
     * call, Flutter UI when the user asks for the app. The pendingCallId tells
     * the Dart side which call to show, because by then the event may already
     * have happened while nobody was listening.
     */
    private fun openFlutterApp() {
        val current = session ?: return
        CallBridge.pendingCallId = current.callId
        startActivity(CallActions.mainAppIntent(this))
    }

    @Deprecated("Deprecated in API 33, still the supported hook on older devices")
    override fun onBackPressed() {
        // Back means decline while ringing, never "leave the call screen open".
        declinePressed()
    }

    // ---------------------------------------------------------------------
    // In-call timer
    // ---------------------------------------------------------------------

    private fun startTicker(startedAt: Long) {
        stopTicker()
        val timerView = findViewById<TextView>(R.id.in_call_timer)
        val runnable = object : Runnable {
            override fun run() {
                val elapsedSeconds = ((System.currentTimeMillis() - startedAt) / 1000L).coerceAtLeast(0L)
                timerView.text = String.format("%02d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)
                handler?.postDelayed(this, 1_000L)
            }
        }
        ticker = runnable
        handler?.post(runnable)
    }

    private fun stopTicker() {
        ticker?.let { handler?.removeCallbacks(it) }
        ticker = null
    }
}
