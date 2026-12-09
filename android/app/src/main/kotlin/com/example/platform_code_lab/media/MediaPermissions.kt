package com.example.platform_code_lab.media

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Camera and microphone permission for the ZEGO call screen.
 *
 * Why not a plugin: permission_handler would raise this app's compileSdk and
 * pull a large dependency in for two permission strings. The Flutter engine
 * already gives us `requestPermissions` on the Activity, and the answer comes
 * back through `onRequestPermissionsResult` — the same place the step counter
 * lesson already listens.
 *
 * Only one request can be in flight per process: Android drops the result of a
 * second request made before the first is answered, so the second caller is
 * refused instead of left waiting forever.
 */
object MediaPermissions {

    private const val CHANNEL = "lab.platform_code_lab/media"
    private const val REQUEST_CODE = 4201

    private var pending: MethodChannel.Result? = null

    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestMediaPermissions" -> request(activity, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun request(activity: Activity, result: MethodChannel.Result) {
        if (hasCamera(activity) && hasMicrophone(activity)) {
            result.success(mapOf("camera" to true, "microphone" to true))
            return
        }
        if (pending != null) {
            result.error("BUSY", "Another permission request is still open", null)
            return
        }
        pending = result
        activity.requestPermissions(
            arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO),
            REQUEST_CODE
        )
    }

    /**
     * Returns true when this result belonged to the media request, so the caller
     * can stop checking other handlers.
     */
    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = pending ?: return true
        pending = null

        var camera = false
        var microphone = false
        permissions.forEachIndexed { index, permission ->
            val granted = grantResults.getOrNull(index) == PackageManager.PERMISSION_GRANTED
            when (permission) {
                Manifest.permission.CAMERA -> camera = granted
                Manifest.permission.RECORD_AUDIO -> microphone = granted
            }
        }
        result.success(mapOf("camera" to camera, "microphone" to microphone))
        return true
    }

    private fun hasCamera(activity: Activity): Boolean =
        activity.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    private fun hasMicrophone(activity: Activity): Boolean =
        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
}
