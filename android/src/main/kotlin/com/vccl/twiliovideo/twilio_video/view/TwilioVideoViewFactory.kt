package com.vccl.twiliovideo.twilio_video.view

import android.content.Context
import android.util.Log
import android.view.View
import com.twilio.video.VideoScaleType
import com.twilio.video.VideoTrack
import com.twilio.video.VideoView
import com.vccl.twiliovideo.twilio_video.room.RoomManager
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class TwilioVideoViewFactory(
    private val roomManager: RoomManager
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val creationParams = args as? Map<String, Any?>
        return TwilioVideoPlatformView(context, roomManager, creationParams)
    }
}

class TwilioVideoPlatformView(
    context: Context,
    private val roomManager: RoomManager,
    creationParams: Map<String, Any?>?
) : PlatformView {

    companion object {
        private const val TAG = "TwilioVideoPlatformView"
    }

    private val videoView: VideoView = VideoView(context)
    private var boundTrack: VideoTrack? = null

    init {
        val trackSid = creationParams?.get("trackSid") as? String
        val isLocal = creationParams?.get("isLocal") as? Boolean ?: false
        val mirror = creationParams?.get("mirror") as? Boolean ?: false
        val scaleTypeStr = creationParams?.get("scaleType") as? String ?: "fill"

        videoView.mirror = mirror
        videoView.videoScaleType = when (scaleTypeStr.lowercase()) {
            "fit" -> VideoScaleType.ASPECT_FIT
            "balanced" -> VideoScaleType.ASPECT_BALANCED
            else -> VideoScaleType.ASPECT_FILL
        }

        val targetTrackSid = if (isLocal) "local" else trackSid
        bindToTrack(targetTrackSid)
    }

    private fun bindToTrack(trackSid: String?) {
        try {
            val track = roomManager.getVideoTrack(trackSid)
            if (track != null) {
                boundTrack = track
                track.addSink(videoView)
                Log.d(TAG, "Bound VideoView to track: $trackSid")
            } else {
                Log.w(TAG, "VideoTrack not found for trackSid: $trackSid")
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error binding VideoTrack to VideoView: ${e.message}")
        }
    }

    override fun getView(): View {
        return videoView
    }

    override fun dispose() {
        try {
            boundTrack?.removeSink(videoView)
            boundTrack = null
            videoView.release()
            Log.d(TAG, "Disposed TwilioVideoPlatformView")
        } catch (e: Exception) {
            Log.e(TAG, "Error disposing TwilioVideoPlatformView: ${e.message}")
        }
    }
}
