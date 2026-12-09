package com.example.platform_code_lab

import android.content.Context
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.example.platform_code_lab.call.CallChannels
import com.example.platform_code_lab.media.MediaPermissions
import com.example.platform_code_lab.sensors.SensorChannels
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Android half of the lab.
 *
 * Level 1 lessons (1-4) live here; each lesson is one MethodChannel and one
 * private registration function, so you can read a lesson top to bottom.
 */
class MainActivity : FlutterActivity() { // inheritance , inheriting the proper from the  flutter activity

    companion object {
        // Channel names are plain strings: nothing verifies that Dart and Kotlin
        // agree. Convention is "<reverse-domain>/<feature>". The exact same string
        // must exist in the Dart service and (for parity) in AppDelegate.swift.
        private const val CHANNEL_01 = "lab.platform_code_lab/lesson_01"
        private const val CHANNEL_02 = "lab.platform_code_lab/lesson_02"
        private const val CHANNEL_03 = "lab.platform_code_lab/lesson_03"
        private const val CHANNEL_04 = "lab.platform_code_lab/lesson_04"
    }

    /**
     * Called once per engine, before Dart runs main(), on the platform (UI) thread.
     * This is the Android replacement for the old PluginRegistry.Registrar dance:
     * register every channel here.
     */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // One binary messenger per engine; it carries every channel. Channels are
        // looked up by name inside that messenger, so keep names unique.
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        registerLesson01(messenger)
        registerLesson02(messenger)
        registerLesson03(messenger)
        registerLesson04(messenger)

        // Level 2 lives in its own package: one MethodChannel for questions
        // (availability, step totals, permissions) and six EventChannels for the
        // sensor streams themselves.
        SensorChannels.register(this, messenger)

        // Level 3 lives in its own file: one MethodChannel for call commands,
        // one EventChannel for call state. Everything else about the call
        // (notifications, service, full-screen Activity) is Android-only code
        // that Dart can start but not host.
        CallChannels.register(this, messenger)

        // The real calls feature needs CAMERA + RECORD_AUDIO at runtime before
        // ZEGO can publish anything. One channel, one answer map.
        MediaPermissions.register(this, messenger)
    }

    /**
     * The step counter asks for ACTIVITY_RECOGNITION at runtime; the answer comes
     * back here, not to the MethodChannel handler. FlutterActivity also needs it
     * (plugins use it), so `super` runs first and our handler looks at the code.
     */
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        SensorChannels.onRequestPermissionsResult(requestCode, grantResults)
        // Returns true for its own request code; the two handlers never collide
        // because each one checks the code it issued.
        MediaPermissions.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    // ---------------------------------------------------------------------
    // Lesson 1 — no arguments, String out.
    // ---------------------------------------------------------------------
    private fun registerLesson01(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_01).setMethodCallHandler { call, result ->
            // The lambda runs on the platform UI thread for every incoming call.
            // Anything slow here freezes the UI, so heavy work must move to a
            // background thread and answer from the UI thread when done.
            when (call.method) { // call.method is the string Dart passed to invokeMethod()
                "getPlatformVersion" ->
                    result.success(
                        "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})"
                    )

                "getPlatformBuildID" ->
                    result.success(
                        "Build ID ${Build.ID}"
                    )
                // No handler for this method name. Dart sees MissingPluginException,
                // not a PlatformException — a distinction worth remembering.
                else -> result.notImplemented()
            }

    
        }
    }

    // ---------------------------------------------------------------------
    // Lesson 2 — Map in, Map out, and what the argument types actually are.
    // ---------------------------------------------------------------------
    private fun registerLesson02(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_02).setMethodCallHandler { call, result ->
            when (call.method) {
                "compute" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args == null) {
                        result.error(
                            "BAD_ARGS",
                            "Expected a Map, got ${call.arguments?.javaClass?.name}",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    // Type mapping (StandardMessageCodec):
                    //   Dart int    -> java.lang.Integer (Long if it does not fit 32 bits)
                    //   Dart double -> java.lang.Double
                    //   Dart bool   -> java.lang.Boolean
                    //   Dart String -> java.lang.String
                    //   Dart null   -> null
                    // Read numbers as Number: `args["a"] as? Int` would silently fail
                    // for 5.0, which is exactly the bug this lesson is about.
                    val a = (args["a"] as? Number)?.toDouble()
                    val b = (args["b"] as? Number)?.toDouble()

                    if (a == null || b == null) {
                        result.error(
                            "BAD_ARGS",
                            "'a' and 'b' must both be numbers",
                            mapOf(
                                "a" to (args["a"]?.javaClass?.name ?: "null"),
                                "b" to (args["b"]?.javaClass?.name ?: "null")
                            )
                        )
                        return@setMethodCallHandler
                    }

                    // A HashMap of codec-friendly values goes straight back through
                    // StandardMessageCodec. null values are allowed.
                    val reply = hashMapOf<String, Any?>(
                        "sum" to a + b,
                        "difference" to a - b,
                        "product" to a * b,
                        "quotient" to if (b == 0.0) null else a / b,
                        "average" to (a+b)/args.size,
                        "nativeTypes" to mapOf(
                            "a" to (args["a"]?.javaClass?.name ?: "null"),
                            "b" to (args["b"]?.javaClass?.name ?: "null")
                        )
                    )
                    result.success(reply)
                }
                else -> result.notImplemented()
            }
        }
    }

    // ---------------------------------------------------------------------
    // Lesson 3 — real platform APIs.
    // ---------------------------------------------------------------------
    private fun registerLesson03(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_03).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceInfo" -> result.success(deviceInfo())
                else -> result.notImplemented()
            }
        }
    }

    private fun deviceInfo(): Map<String, Any?> {
        val batteryManager = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        return hashMapOf(
            // 0..100, or -1 when the platform cannot report it (often on emulators).
            "batteryLevel" to batteryManager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY),
            "deviceModel" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "osVersion" to "Android ${Build.VERSION.RELEASE}",
            "apiLevel" to Build.VERSION.SDK_INT,
            "isPhysicalDevice" to !Build.FINGERPRINT.contains("generic"),
            "locale" to Locale.getDefault().toLanguageTag(),
            "screenWidthDp" to resources.configuration.screenWidthDp,
            // iOS has no API level, so its map sends NSNull for this key instead.
            "appVersion" to appVersion()
        )
    }

    private fun appVersion(): String {
        // API 33 replaced the int-flags overload with PackageInfoFlags.
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }
        return "${info.versionName} (build ${info.longVersionCode})"
    }

    // ---------------------------------------------------------------------
    // Lesson 4 — success, error, notImplemented, delayed reply.
    // ---------------------------------------------------------------------
    private fun registerLesson04(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_04).setMethodCallHandler { call, result ->
            when (call.method) {
                "alwaysSucceeds" -> result.success("native says hi")

                "divide" -> {
                    val numbers = readNumbers(call)
                    if (numbers == null) {
                        result.error("BAD_ARGS", "Expected {a, b} as numbers", null)
                        return@setMethodCallHandler
                    }
                    val (a, b) = numbers
                    if (b == 0.0) {
                        // error(code, message, details). `details` must itself be
                        // codec-serialisable; it arrives as PlatformException.details.
                        result.error(
                            "DIVIDE_BY_ZERO",
                            "Cannot divide $a by zero",
                            mapOf("a" to a, "b" to b)
                        )
                    } else {
                        result.success(a / b)
                    }
                }

                // Registered method that deliberately pretends not to exist.
                "legacyExperimental" -> result.notImplemented()

                "slowSuccess" -> {
                    // Holding `result` and answering later is legal and common for
                    // async work. Always answer on the UI thread, and only once.
                    Handler(Looper.getMainLooper()).postDelayed({
                        result.success("...arrived 1.5 s later, from the UI thread")
                    }, 1_500)
                }

                else -> result.notImplemented()
            }
        }
    }

    /** Reads {a, b} as doubles regardless of how Dart encoded the numbers. */
    private fun readNumbers(call: MethodCall): Pair<Double, Double>? {
        val args = call.arguments as? Map<*, *> ?: return null
        val a = (args["a"] as? Number)?.toDouble() ?: return null
        val b = (args["b"] as? Number)?.toDouble() ?: return null
        return a to b
    }
}
