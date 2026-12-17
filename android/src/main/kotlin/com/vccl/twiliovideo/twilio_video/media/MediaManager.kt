package com.vccl.twiliovideo.twilio_video.media

import android.content.Context
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.twilio.video.Camera2Capturer
import com.twilio.video.LocalAudioTrack
import com.twilio.video.LocalDataTrack
import com.twilio.video.LocalVideoTrack
import com.twilio.video.VideoCapturer

class MediaManager(private val context: Context) {
    companion object {
        private const val TAG = "TwilioMediaManager"
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    var localAudioTrack: LocalAudioTrack? = null
        private set
    var localVideoTrack: LocalVideoTrack? = null
        private set
    var localDataTrack: LocalDataTrack? = null
        private set

    private var cameraCapturer: Camera2Capturer? = null
    private var frontCameraId: String? = null
    private var backCameraId: String? = null
    private var currentCameraId: String? = null

    init {
        initCameraIds()
    }

    private fun initCameraIds() {
        try {
            val cameraManager = context.getSystemService(Context.CAMERA_SERVICE) as? CameraManager
            if (cameraManager != null) {
                for (id in cameraManager.cameraIdList) {
                    val characteristics = cameraManager.getCameraCharacteristics(id)
                    val facing = characteristics.get(CameraCharacteristics.LENS_FACING)
                    if (facing == CameraCharacteristics.LENS_FACING_FRONT && frontCameraId == null) {
                        frontCameraId = id
                    } else if (facing == CameraCharacteristics.LENS_FACING_BACK && backCameraId == null) {
                        backCameraId = id
                    }
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error initializing camera IDs: ${e.message}")
        }
    }

    fun createLocalAudioTrack(): LocalAudioTrack? {
        if (localAudioTrack == null) {
            localAudioTrack = LocalAudioTrack.create(context, true, "microphone")
        }
        return localAudioTrack
    }

    fun setAudioEnabled(enabled: Boolean) {
        localAudioTrack?.enable(enabled)
    }

    fun createLocalVideoTrack(): LocalVideoTrack? {
        if (localVideoTrack != null) {
            return localVideoTrack
        }

        val targetCameraId = frontCameraId ?: backCameraId
        if (targetCameraId == null) {
            Log.e(TAG, "No camera found on device")
            return null
        }

        try {
            val capturerListener = object : Camera2Capturer.Listener {
                override fun onFirstFrameAvailable() {
                    Log.d(TAG, "Camera2Capturer: onFirstFrameAvailable")
                }

                override fun onCameraSwitched(newCameraId: String) {
                    Log.d(TAG, "Camera2Capturer: onCameraSwitched to $newCameraId")
                    currentCameraId = newCameraId
                }

                override fun onError(camera2CapturerException: Camera2Capturer.Exception) {
                    Log.e(TAG, "Camera2Capturer: error ${camera2CapturerException.message}")
                }
            }

            cameraCapturer = Camera2Capturer(context, targetCameraId, capturerListener)
            currentCameraId = targetCameraId
            localVideoTrack = LocalVideoTrack.create(context, true, cameraCapturer as VideoCapturer, "camera")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to create LocalVideoTrack: ${e.message}")
        }

        return localVideoTrack
    }

    fun setVideoEnabled(enabled: Boolean) {
        localVideoTrack?.enable(enabled)
    }

    fun switchCamera(onSwitched: ((Boolean) -> Unit)? = null): Boolean {
        val capturer = cameraCapturer ?: return false
        val newTargetId = if (currentCameraId == frontCameraId) {
            backCameraId ?: return false
        } else {
            frontCameraId ?: return false
        }

        return try {
            capturer.switchCamera(newTargetId)
            currentCameraId = newTargetId
            val isFront = (newTargetId == frontCameraId)
            onSwitched?.invoke(isFront)
            true
        } catch (e: Exception) {
            Log.e(TAG, "Failed to switch camera: ${e.message}")
            false
        }
    }

    fun isUsingFrontCamera(): Boolean {
        return currentCameraId == frontCameraId
    }

    fun createLocalDataTrack(): LocalDataTrack? {
        if (localDataTrack == null) {
            localDataTrack = LocalDataTrack.create(context)
        }
        return localDataTrack
    }

    fun publishData(message: String): Boolean {
        val dataTrack = localDataTrack ?: return false
        dataTrack.send(message)
        return true
    }

    fun release() {
        try {
            localVideoTrack?.release()
            localVideoTrack = null

            localAudioTrack?.release()
            localAudioTrack = null

            localDataTrack?.release()
            localDataTrack = null

            cameraCapturer = null
            currentCameraId = null
        } catch (e: Exception) {
            Log.e(TAG, "Error releasing MediaManager: ${e.message}")
        }
    }
}
