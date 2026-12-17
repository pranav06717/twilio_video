package com.vccl.twiliovideo.twilio_video

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.vccl.twiliovideo.twilio_video.media.MediaManager
import com.vccl.twiliovideo.twilio_video.room.RoomManager
import com.vccl.twiliovideo.twilio_video.view.TwilioVideoViewFactory
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import io.flutter.plugin.common.PluginRegistry

/** TwilioVideoPlugin */
class TwilioVideoPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodCallHandler,
    EventChannel.StreamHandler,
    PluginRegistry.RequestPermissionsResultListener {

    companion object {
        private const val METHOD_CHANNEL_NAME = "twilio_video/methods"
        private const val EVENT_CHANNEL_NAME = "twilio_video/events"
        private const val VIEW_TYPE_NAME = "twilio_video/video_view"
        private const val PERMISSION_REQUEST_CODE = 9382
    }

    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private var eventSink: EventChannel.EventSink? = null

    private var context: Context? = null
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null

    private var mediaManager: MediaManager? = null
    private var roomManager: RoomManager? = null

    private var pendingPermissionResult: Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val appContext = binding.applicationContext
        context = appContext

        val mm = MediaManager(appContext)
        mediaManager = mm

        val rm = RoomManager(appContext, mm) { eventMap ->
            Handler(Looper.getMainLooper()).post {
                eventSink?.success(eventMap)
            }
        }
        roomManager = rm

        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL_NAME)
        methodChannel.setMethodCallHandler(this)

        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL_NAME)
        eventChannel.setStreamHandler(this)

        binding.platformViewRegistry.registerViewFactory(
            VIEW_TYPE_NAME,
            TwilioVideoViewFactory(rm)
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        disposeInternal()
        context = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activity = null
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activity = null
        activityBinding = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        val mm = mediaManager
        val rm = roomManager

        when (call.method) {
            "requestPermissions" -> {
                handleRequestPermissions(result)
            }
            "connect" -> {
                val token = call.argument<String>("token")
                val roomName = call.argument<String>("roomName")
                val options = call.argument<Map<String, Any?>>("options")

                if (token == null || roomName == null || rm == null) {
                    result.error("INVALID_ARGUMENTS", "Token and roomName are required", null)
                    return
                }

                try {
                    val roomInfo = rm.connect(token, roomName, options)
                    result.success(roomInfo)
                } catch (e: Exception) {
                    result.error("CONNECT_EXCEPTION", e.message, null)
                }
            }
            "disconnect" -> {
                rm?.disconnect()
                result.success(null)
            }
            "setAudioEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: true
                mm?.setAudioEnabled(enabled)
                result.success(null)
            }
            "setVideoEnabled" -> {
                val enabled = call.argument<Boolean>("enabled") ?: true
                mm?.setVideoEnabled(enabled)
                result.success(null)
            }
            "switchCamera" -> {
                val switched = mm?.switchCamera { isFront ->
                    eventSink?.success(
                        mapOf(
                            "event" to "cameraSwitched",
                            "data" to mapOf("isFrontCamera" to isFront)
                        )
                    )
                } ?: false
                result.success(switched)
            }
            "publishData" -> {
                val message = call.argument<String>("message") ?: ""
                val success = mm?.publishData(message) ?: false
                result.success(success)
            }
            "dispose" -> {
                disposeInternal()
                result.success(null)
            }
            else -> {
                result.notImplemented()
            }
        }
    }

    private fun handleRequestPermissions(result: Result) {
        val act = activity
        val ctx = context
        if (act == null || ctx == null) {
            result.success(false)
            return
        }

        val permissions = mutableListOf(
            Manifest.permission.CAMERA,
            Manifest.permission.RECORD_AUDIO
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            permissions.add(Manifest.permission.BLUETOOTH_CONNECT)
        }

        val neededPermissions = permissions.filter {
            ContextCompat.checkSelfPermission(ctx, it) != PackageManager.PERMISSION_GRANTED
        }

        if (neededPermissions.isEmpty()) {
            result.success(true)
        } else {
            pendingPermissionResult = result
            ActivityCompat.requestPermissions(
                act,
                neededPermissions.toTypedArray(),
                PERMISSION_REQUEST_CODE
            )
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean {
        if (requestCode == PERMISSION_REQUEST_CODE) {
            val allGranted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermissionResult?.success(allGranted)
            pendingPermissionResult = null
            return true
        }
        return false
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun disposeInternal() {
        roomManager?.disconnect()
        mediaManager?.release()
    }
}
