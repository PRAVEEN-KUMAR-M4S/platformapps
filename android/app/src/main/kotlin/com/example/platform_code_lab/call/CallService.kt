package com.example.platform_code_lab.call

import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Owns the life of one demo call: ringtone, vibration, timeout, notification,
 * and the state machine that everything else observes.
 *
 * Why a foreground service and not "just an Activity":
 *  - the Activity can be destroyed at any time (rotation, back, task swipe) while
 *    the call is still ringing; the ringtone must not stop with it
 *  - a background process cannot start an Activity on Android 10+; the
 *    notification's full-screen intent is the supported way to reach the screen
 *  - `foregroundServiceType="phoneCall"` is the only type the platform accepts
 *    for a call that outlives the UI, and it requires MANAGE_OWN_CALLS
 *
 * All work happens on the main thread. That is deliberate for a lab: every
 * callback here is short (start a ringtone, update a notification), and the
 * teaching point is that a Handler on the main looper is enough for UI-timed
 * work — audio and signalling are the parts that need their own threads.
 */
class CallService : Service() {

    private val handler by lazy { Handler(Looper.getMainLooper()) }
    private var audioManager: AudioManager? = null
    private var ringtone: Ringtone? = null
    private var vibrator: Vibrator? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var timeout: Runnable? = null
    private var session: CallSession? = null

    companion object {
        private const val TAG = "CallService"

        /** Entry point used by Flutter and by the debug button in the lab. */
        fun start(context: Context, session: CallSession) {
            // startForegroundService, not startService: the app may be in the
            // background, and the service must promote itself to foreground.
            ContextCompat.startForegroundService(
                context,
                CallActions.serviceIntent(context, CallActions.ACTION_START, session = session),
            )
        }

        /**
         * Answer / decline / end from outside the service.
         *
         * startService is correct here (not startForegroundService): the caller
         * is reacting to a notification this service is currently showing, so
         * the service is alive and already foreground.
         */
        fun control(context: Context, action: String, callId: String) {
            try {
                context.startService(CallActions.serviceIntent(context, action, callId = callId))
            } catch (error: IllegalStateException) {
                // Background start refused (the service was already gone).
                Log.w(TAG, "Could not deliver $action for $callId", error)
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        CallNotifications.ensureChannels(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: CallActions.ACTION_START

        if (action == CallActions.ACTION_START) {
            val incoming = CallSession.fromBundle(intent?.getBundleExtra(CallActions.EXTRA_SESSION))
            if (incoming == null) {
                // Nothing to ring for: never leave a foreground service behind.
                stopSelf()
                return START_NOT_STICKY
            }
            beginRinging(incoming)
        } else {
            val active = session
            val callId = intent?.getStringExtra(CallActions.EXTRA_CALL_ID)
            // Stale action: the notification outlived its call. Better to ignore
            // it than to end somebody else's call.
            if (active == null || (callId != null && callId != active.callId)) {
                if (session == null) stopSelf()
                return START_NOT_STICKY
            }
            when (action) {
                CallActions.ACTION_ANSWER -> answer(active)
                CallActions.ACTION_DECLINE -> finish(active, CallState.DECLINED, "declined")
                CallActions.ACTION_END -> finish(active, CallState.ENDED, "ended")
            }
        }
        return START_NOT_STICKY
    }

    // ---------------------------------------------------------------------
    // State machine
    // ---------------------------------------------------------------------

    private fun beginRinging(incoming: CallSession) {
        val existing = session
        if (existing?.callId == incoming.callId && existing.isRinging) {
            // Duplicate START (notification tapped twice, provider retry).
            // Ringing again would double the ringtone.
            return
        }

        cancelTimeout()
        teardownAudio()
        session = incoming
        CallPrefs.saveActive(this, incoming)

        // Must be called before anything slow, or Android kills the process.
        startForeground(
            CallNotifications.ID_INCOMING,
            CallNotifications.incoming(this, incoming),
        )

        CallBridge.update(incoming, "incoming")
        wakeScreen()
        startRingtone()
        startVibration()
        acquireWakeLock()

        val runnable = Runnable {
            val current = session
            if (current != null && current.isRinging) {
                finish(current, CallState.MISSED, "timeout")
            }
        }
        timeout = runnable
        // Derive the delay from expiresAt so a re-created service still times
        // out at the right moment instead of restarting the clock.
        val delay = (incoming.expiresAt - System.currentTimeMillis()).coerceAtLeast(1_000L)
        handler.postDelayed(runnable, delay)
    }

    private fun answer(active: CallSession) {
        cancelTimeout()
        stopRingtone()

        // startedAt is reset here: the in-call timer must count from "answered",
        // not from "started ringing", or it lies by the ringing duration.
        val answered = active.copy(state = CallState.ACTIVE, startedAt = System.currentTimeMillis())
        session = answered
        CallPrefs.saveActive(this, answered)

        startForeground(
            CallNotifications.ID_ONGOING,
            CallNotifications.ongoing(this, answered, "Call in progress"),
        )
        NotificationManagerCompat.from(this).cancel(CallNotifications.ID_INCOMING)

        CallBridge.update(answered, "answered")
        acquireWakeLock()
    }

    private fun finish(active: CallSession, state: CallState, reason: String) {
        cancelTimeout()
        teardownAudio()
        session = null

        val ended = active.copy(state = state)
        CallPrefs.clearActive(this)
        CallPrefs.saveLast(this, ended)

        if (state == CallState.MISSED) {
            NotificationManagerCompat.from(this)
                .notify(CallNotifications.ID_MISSED, CallNotifications.missed(this, ended))
        }

        CallBridge.update(ended, reason)

        // Removing the foreground notification and stopping in this order keeps
        // the service from being treated as an ongoing call after it is gone.
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun cancelTimeout() {
        timeout?.let { handler.removeCallbacks(it) }
        timeout = null
    }

    // ---------------------------------------------------------------------
    // Ringtone / vibration / audio focus
    // ---------------------------------------------------------------------

    private fun startRingtone() {
        requestAudioFocus()
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        ringtone = try {
            RingtoneManager.getRingtone(this, uri)?.apply {
                audioAttributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    isLooping = true
                }
                play()
            }
        } catch (error: Exception) {
            // Emulators and some devices have no default ringtone; vibration
            // still tells the user something is happening.
            Log.w(TAG, "No ringtone available", error)
            null
        }
    }

    private fun stopRingtone() {
        ringtone?.stop()
        ringtone = null
        vibrator?.cancel()
        vibrator = null
        abandonAudioFocus()
    }

    private fun startVibration() {
        val deviceVibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
        vibrator = deviceVibrator ?: return

        // ring 0.8 s, pause 0.6 s, repeat from index 0 until cancelled
        val pattern = longArrayOf(0L, 800L, 600L, 800L)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            deviceVibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
        } else {
            @Suppress("DEPRECATION")
            deviceVibrator.vibrate(pattern, 0)
        }
    }

    private fun requestAudioFocus() {
        val manager = audioManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                .build()
            audioFocusRequest = request
            manager.requestAudioFocus(request)
        } else {
            @Suppress("DEPRECATION")
            manager.requestAudioFocus(
                null,
                AudioManager.STREAM_RING,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
            )
        }
    }

    private fun abandonAudioFocus() {
        val manager = audioManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            audioFocusRequest?.let { manager.abandonAudioFocusRequest(it) }
            audioFocusRequest = null
        } else {
            @Suppress("DEPRECATION")
            manager.abandonAudioFocus(null)
        }
    }

    /**
     * Turns the display on for an incoming call.
     *
     * CallActivity also sets FLAG_TURN_SCREEN_ON, but some vendor ROMs (MIUI)
     * then still leave a sleeping display off, so the phone rings in a dark
     * pocket and the user sees nothing. A wake lock with ACQUIRE_CAUSES_WAKEUP
     * is the one mechanism those builds do honour. It is short-lived on
     * purpose: the Activity's own screen-on flag takes over once it is drawn.
     */
    @Suppress("DEPRECATION")
    private fun wakeScreen() {
        val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
        try {
            powerManager.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or
                    PowerManager.ACQUIRE_CAUSES_WAKEUP or
                    PowerManager.ON_AFTER_RELEASE,
                "platform_code_lab:incoming_call_screen",
            ).apply {
                setReferenceCounted(false)
                acquire(10_000L)
            }
        } catch (error: Exception) {
            // The window flag is still there as a second attempt.
            Log.w(TAG, "Could not wake the screen", error)
        }
    }

    /**
     * Keeps the CPU awake so the ringtone survives the screen turning off.
     * A partial wake lock is the right kind here: the *screen* stays off, the
     * ringtone keeps playing. The Activity turns the screen on when it appears.
     */
    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "platform_code_lab:incoming_call",
        ).apply {
            setReferenceCounted(false)
            acquire(2 * 60 * 1000L) // hard ceiling: never leak a wake lock
        }
    }

    private fun teardownAudio() {
        stopRingtone()
        if (wakeLock?.isHeld == true) wakeLock?.release()
        wakeLock = null
    }

    override fun onDestroy() {
        cancelTimeout()
        teardownAudio()
        super.onDestroy()
    }
}
