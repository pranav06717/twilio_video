package com.vccl.twiliovideo.twilio_video.room

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.twilio.video.*
import com.vccl.twiliovideo.twilio_video.media.MediaManager
import com.vccl.twiliovideo.twilio_video.utils.TwilioErrorMapper
import java.nio.ByteBuffer
import java.util.concurrent.ConcurrentHashMap

class RoomManager(
    private val context: Context,
    private val mediaManager: MediaManager,
    private val eventSink: (Map<String, Any?>) -> Unit
) {
    companion object {
        private const val TAG = "TwilioRoomManager"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    var currentRoom: Room? = null
        private set

    // Track registry: trackSid -> VideoTrack (for both local and remote video tracks)
    private val videoTrackRegistry = ConcurrentHashMap<String, VideoTrack>()

    // Local participant listener
    private val localParticipantListener = object : LocalParticipant.Listener {
        override fun onAudioTrackPublished(
            localParticipant: LocalParticipant,
            localAudioTrackPublication: LocalAudioTrackPublication
        ) {
            sendEvent("trackPublished", mapOf(
                "participantSid" to localParticipant.sid,
                "sid" to localAudioTrackPublication.trackSid,
                "name" to localAudioTrackPublication.trackName,
                "trackType" to "audio",
                "isSubscribed" to true,
                "isEnabled" to localAudioTrackPublication.isTrackEnabled
            ))
        }

        override fun onAudioTrackPublicationFailed(
            localParticipant: LocalParticipant,
            localAudioTrack: LocalAudioTrack,
            twilioException: TwilioException
        ) {
            sendEvent("trackSubscriptionFailed", mapOf(
                "participantSid" to localParticipant.sid,
                "trackSid" to (localAudioTrack.name ?: ""),
                "code" to twilioException.code,
                "message" to (twilioException.message ?: "")
            ))
        }

        override fun onVideoTrackPublished(
            localParticipant: LocalParticipant,
            localVideoTrackPublication: LocalVideoTrackPublication
        ) {
            localVideoTrackPublication.localVideoTrack?.let { track ->
                videoTrackRegistry[localVideoTrackPublication.trackSid] = track
                videoTrackRegistry["local"] = track
            }
            sendEvent("trackPublished", mapOf(
                "participantSid" to localParticipant.sid,
                "sid" to localVideoTrackPublication.trackSid,
                "name" to localVideoTrackPublication.trackName,
                "trackType" to "video",
                "isSubscribed" to true,
                "isEnabled" to localVideoTrackPublication.isTrackEnabled
            ))
        }

        override fun onVideoTrackPublicationFailed(
            localParticipant: LocalParticipant,
            localVideoTrack: LocalVideoTrack,
            twilioException: TwilioException
        ) {
            sendEvent("trackSubscriptionFailed", mapOf(
                "participantSid" to localParticipant.sid,
                "trackSid" to (localVideoTrack.name ?: ""),
                "code" to twilioException.code,
                "message" to (twilioException.message ?: "")
            ))
        }

        override fun onDataTrackPublished(
            localParticipant: LocalParticipant,
            localDataTrackPublication: LocalDataTrackPublication
        ) {
            sendEvent("trackPublished", mapOf(
                "participantSid" to localParticipant.sid,
                "sid" to localDataTrackPublication.trackSid,
                "name" to localDataTrackPublication.trackName,
                "trackType" to "data",
                "isSubscribed" to true,
                "isEnabled" to localDataTrackPublication.isTrackEnabled
            ))
        }

        override fun onDataTrackPublicationFailed(
            localParticipant: LocalParticipant,
            localDataTrack: LocalDataTrack,
            twilioException: TwilioException
        ) {
            sendEvent("trackSubscriptionFailed", mapOf(
                "participantSid" to localParticipant.sid,
                "trackSid" to (localDataTrack.name ?: ""),
                "code" to twilioException.code,
                "message" to (twilioException.message ?: "")
            ))
        }

        override fun onNetworkQualityLevelChanged(
            localParticipant: LocalParticipant,
            networkQualityLevel: NetworkQualityLevel
        ) {
            sendEvent("networkQualityChanged", mapOf(
                "participantSid" to localParticipant.sid,
                "level" to networkQualityLevel.ordinal
            ))
        }
    }

    // Remote participant listener factory
    private fun createRemoteParticipantListener(): RemoteParticipant.Listener {
        return object : RemoteParticipant.Listener {
            override fun onAudioTrackPublished(
                remoteParticipant: RemoteParticipant,
                remoteAudioTrackPublication: RemoteAudioTrackPublication
            ) {
                sendEvent("trackPublished", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "sid" to remoteAudioTrackPublication.trackSid,
                    "name" to remoteAudioTrackPublication.trackName,
                    "trackType" to "audio",
                    "isSubscribed" to remoteAudioTrackPublication.isTrackSubscribed,
                    "isEnabled" to remoteAudioTrackPublication.isTrackEnabled
                ))
            }

            override fun onAudioTrackUnpublished(
                remoteParticipant: RemoteParticipant,
                remoteAudioTrackPublication: RemoteAudioTrackPublication
            ) {
                sendEvent("trackUnpublished", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteAudioTrackPublication.trackSid,
                    "trackType" to "audio"
                ))
            }

            override fun onAudioTrackSubscribed(
                remoteParticipant: RemoteParticipant,
                remoteAudioTrackPublication: RemoteAudioTrackPublication,
                remoteAudioTrack: RemoteAudioTrack
            ) {
                sendEvent("trackSubscribed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "sid" to remoteAudioTrackPublication.trackSid,
                    "name" to remoteAudioTrackPublication.trackName,
                    "trackType" to "audio",
                    "isSubscribed" to true,
                    "isEnabled" to remoteAudioTrackPublication.isTrackEnabled
                ))
            }

            override fun onAudioTrackUnsubscribed(
                remoteParticipant: RemoteParticipant,
                remoteAudioTrackPublication: RemoteAudioTrackPublication,
                remoteAudioTrack: RemoteAudioTrack
            ) {
                sendEvent("trackUnsubscribed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteAudioTrackPublication.trackSid,
                    "trackType" to "audio"
                ))
            }

            override fun onAudioTrackSubscriptionFailed(
                remoteParticipant: RemoteParticipant,
                remoteAudioTrackPublication: RemoteAudioTrackPublication,
                twilioException: TwilioException
            ) {
                sendEvent("trackSubscriptionFailed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteAudioTrackPublication.trackSid,
                    "code" to twilioException.code,
                    "message" to (twilioException.message ?: "")
                ))
            }

            override fun onVideoTrackPublished(
                remoteParticipant: RemoteParticipant,
                remoteVideoTrackPublication: RemoteVideoTrackPublication
            ) {
                sendEvent("trackPublished", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "sid" to remoteVideoTrackPublication.trackSid,
                    "name" to remoteVideoTrackPublication.trackName,
                    "trackType" to "video",
                    "isSubscribed" to remoteVideoTrackPublication.isTrackSubscribed,
                    "isEnabled" to remoteVideoTrackPublication.isTrackEnabled
                ))
            }

            override fun onVideoTrackUnpublished(
                remoteParticipant: RemoteParticipant,
                remoteVideoTrackPublication: RemoteVideoTrackPublication
            ) {
                videoTrackRegistry.remove(remoteVideoTrackPublication.trackSid)
                sendEvent("trackUnpublished", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteVideoTrackPublication.trackSid,
                    "trackType" to "video"
                ))
            }

            override fun onVideoTrackSubscribed(
                remoteParticipant: RemoteParticipant,
                remoteVideoTrackPublication: RemoteVideoTrackPublication,
                remoteVideoTrack: RemoteVideoTrack
            ) {
                videoTrackRegistry[remoteVideoTrackPublication.trackSid] = remoteVideoTrack
                sendEvent("trackSubscribed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "sid" to remoteVideoTrackPublication.trackSid,
                    "name" to remoteVideoTrackPublication.trackName,
                    "trackType" to "video",
                    "isSubscribed" to true,
                    "isEnabled" to remoteVideoTrackPublication.isTrackEnabled
                ))
            }

            override fun onVideoTrackUnsubscribed(
                remoteParticipant: RemoteParticipant,
                remoteVideoTrackPublication: RemoteVideoTrackPublication,
                remoteVideoTrack: RemoteVideoTrack
            ) {
                videoTrackRegistry.remove(remoteVideoTrackPublication.trackSid)
                sendEvent("trackUnsubscribed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteVideoTrackPublication.trackSid,
                    "trackType" to "video"
                ))
            }

            override fun onVideoTrackSubscriptionFailed(
                remoteParticipant: RemoteParticipant,
                remoteVideoTrackPublication: RemoteVideoTrackPublication,
                twilioException: TwilioException
            ) {
                sendEvent("trackSubscriptionFailed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteVideoTrackPublication.trackSid,
                    "code" to twilioException.code,
                    "message" to (twilioException.message ?: "")
                ))
            }

            override fun onDataTrackPublished(
                remoteParticipant: RemoteParticipant,
                remoteDataTrackPublication: RemoteDataTrackPublication
            ) {
                sendEvent("trackPublished", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "sid" to remoteDataTrackPublication.trackSid,
                    "name" to remoteDataTrackPublication.trackName,
                    "trackType" to "data",
                    "isSubscribed" to remoteDataTrackPublication.isTrackSubscribed,
                    "isEnabled" to remoteDataTrackPublication.isTrackEnabled
                ))
            }

            override fun onDataTrackUnpublished(
                remoteParticipant: RemoteParticipant,
                remoteDataTrackPublication: RemoteDataTrackPublication
            ) {
                sendEvent("trackUnpublished", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteDataTrackPublication.trackSid,
                    "trackType" to "data"
                ))
            }

            override fun onDataTrackSubscribed(
                remoteParticipant: RemoteParticipant,
                remoteDataTrackPublication: RemoteDataTrackPublication,
                remoteDataTrack: RemoteDataTrack
            ) {
                remoteDataTrack.setListener(object : RemoteDataTrack.Listener {
                    override fun onMessage(remoteDataTrack: RemoteDataTrack, messageBuffer: ByteBuffer) {
                        val bytes = ByteArray(messageBuffer.remaining())
                        messageBuffer.duplicate().get(bytes)
                        val message = String(bytes, Charsets.UTF_8)
                        sendEvent("dataTrackMessage", mapOf(
                            "participantSid" to remoteParticipant.sid,
                            "trackSid" to remoteDataTrackPublication.trackSid,
                            "message" to message
                        ))
                    }

                    override fun onMessage(remoteDataTrack: RemoteDataTrack, message: String) {
                        sendEvent("dataTrackMessage", mapOf(
                            "participantSid" to remoteParticipant.sid,
                            "trackSid" to remoteDataTrackPublication.trackSid,
                            "message" to message
                        ))
                    }
                })
                sendEvent("trackSubscribed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "sid" to remoteDataTrackPublication.trackSid,
                    "name" to remoteDataTrackPublication.trackName,
                    "trackType" to "data",
                    "isSubscribed" to true,
                    "isEnabled" to remoteDataTrackPublication.isTrackEnabled
                ))
            }

            override fun onDataTrackUnsubscribed(
                remoteParticipant: RemoteParticipant,
                remoteDataTrackPublication: RemoteDataTrackPublication,
                remoteDataTrack: RemoteDataTrack
            ) {
                sendEvent("trackUnsubscribed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteDataTrackPublication.trackSid,
                    "trackType" to "data"
                ))
            }

            override fun onDataTrackSubscriptionFailed(
                remoteParticipant: RemoteParticipant,
                remoteDataTrackPublication: RemoteDataTrackPublication,
                twilioException: TwilioException
            ) {
                sendEvent("trackSubscriptionFailed", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteDataTrackPublication.trackSid,
                    "code" to twilioException.code,
                    "message" to (twilioException.message ?: "")
                ))
            }

            override fun onAudioTrackEnabled(
                remoteParticipant: RemoteParticipant,
                remoteAudioTrackPublication: RemoteAudioTrackPublication
            ) {
                sendEvent("trackEnabled", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteAudioTrackPublication.trackSid
                ))
            }

            override fun onAudioTrackDisabled(
                remoteParticipant: RemoteParticipant,
                remoteAudioTrackPublication: RemoteAudioTrackPublication
            ) {
                sendEvent("trackDisabled", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteAudioTrackPublication.trackSid
                ))
            }

            override fun onVideoTrackEnabled(
                remoteParticipant: RemoteParticipant,
                remoteVideoTrackPublication: RemoteVideoTrackPublication
            ) {
                sendEvent("trackEnabled", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteVideoTrackPublication.trackSid
                ))
            }

            override fun onVideoTrackDisabled(
                remoteParticipant: RemoteParticipant,
                remoteVideoTrackPublication: RemoteVideoTrackPublication
            ) {
                sendEvent("trackDisabled", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "trackSid" to remoteVideoTrackPublication.trackSid
                ))
            }

            override fun onNetworkQualityLevelChanged(
                remoteParticipant: RemoteParticipant,
                networkQualityLevel: NetworkQualityLevel
            ) {
                sendEvent("networkQualityChanged", mapOf(
                    "participantSid" to remoteParticipant.sid,
                    "level" to networkQualityLevel.ordinal
                ))
            }
        }
    }

    private fun registerRemoteParticipant(participant: RemoteParticipant) {
        participant.setListener(createRemoteParticipantListener())
        // Inspect existing track publications
        for (pub in participant.remoteVideoTracks) {
            if (pub.isTrackSubscribed) {
                pub.remoteVideoTrack?.let { track ->
                    videoTrackRegistry[pub.trackSid] = track
                }
            }
        }
    }

    private val roomListener = object : Room.Listener {
        override fun onConnected(room: Room) {
            Log.d(TAG, "Room connected: ${room.name} (${room.sid})")
            currentRoom = room

            // Register local participant
            room.localParticipant?.let { local ->
                local.setListener(localParticipantListener)
                for (pub in local.localVideoTracks) {
                    pub.localVideoTrack?.let { track ->
                        videoTrackRegistry[pub.trackSid] = track
                        videoTrackRegistry["local"] = track
                    }
                }
            }

            // Register existing remote participants
            for (participant in room.remoteParticipants) {
                registerRemoteParticipant(participant)
            }

            sendEvent("roomConnected", serializeRoom(room))
        }

        override fun onConnectFailure(room: Room, twilioException: TwilioException) {
            Log.e(TAG, "Room connect failure: ${twilioException.message}")
            currentRoom = null
            videoTrackRegistry.clear()
            sendEvent("roomConnectFailed", TwilioErrorMapper.toMap(twilioException))
        }

        override fun onReconnecting(room: Room, twilioException: TwilioException) {
            Log.w(TAG, "Room reconnecting: ${twilioException.message}")
            sendEvent("roomReconnecting", mapOf(
                "roomSid" to room.sid,
                "code" to twilioException.code,
                "message" to twilioException.message
            ))
        }

        override fun onReconnected(room: Room) {
            Log.d(TAG, "Room reconnected")
            sendEvent("roomReconnected", serializeRoom(room))
        }

        override fun onDisconnected(room: Room, twilioException: TwilioException?) {
            Log.d(TAG, "Room disconnected: ${room.name}")
            currentRoom = null
            videoTrackRegistry.clear()
            sendEvent("roomDisconnected", mapOf(
                "roomSid" to room.sid,
                "code" to twilioException?.code,
                "message" to twilioException?.message
            ))
        }

        override fun onParticipantConnected(room: Room, remoteParticipant: RemoteParticipant) {
            Log.d(TAG, "Participant connected: ${remoteParticipant.identity}")
            registerRemoteParticipant(remoteParticipant)
            sendEvent("participantConnected", serializeParticipant(remoteParticipant))
        }

        override fun onParticipantDisconnected(room: Room, remoteParticipant: RemoteParticipant) {
            Log.d(TAG, "Participant disconnected: ${remoteParticipant.identity}")
            for (pub in remoteParticipant.videoTracks) {
                videoTrackRegistry.remove(pub.trackSid)
            }
            sendEvent("participantDisconnected", mapOf(
                "participantSid" to remoteParticipant.sid,
                "identity" to remoteParticipant.identity
            ))
        }

        override fun onParticipantReconnecting(room: Room, remoteParticipant: RemoteParticipant) {
            sendEvent("participantReconnecting", mapOf(
                "participantSid" to remoteParticipant.sid
            ))
        }

        override fun onParticipantReconnected(room: Room, remoteParticipant: RemoteParticipant) {
            sendEvent("participantReconnected", mapOf(
                "participantSid" to remoteParticipant.sid
            ))
        }

        override fun onRecordingStarted(room: Room) {}
        override fun onRecordingStopped(room: Room) {}

        override fun onDominantSpeakerChanged(room: Room, remoteParticipant: RemoteParticipant?) {
            sendEvent("dominantSpeakerChanged", mapOf(
                "participantSid" to remoteParticipant?.sid
            ))
        }
    }

    fun connect(
        token: String,
        roomName: String,
        options: Map<String, Any?>?
    ): Map<String, Any?> {
        val enableAudio = options?.get("enableAudio") as? Boolean ?: true
        val enableVideo = options?.get("enableVideo") as? Boolean ?: true
        val enableData = options?.get("enableDataTracks") as? Boolean ?: true
        val enableDominantSpeaker = options?.get("enableDominantSpeaker") as? Boolean ?: true
        val enableNetworkQuality = options?.get("enableNetworkQuality") as? Boolean ?: true

        val audioTracks = mutableListOf<LocalAudioTrack>()
        if (enableAudio) {
            mediaManager.createLocalAudioTrack()?.let { audioTracks.add(it) }
        }

        val videoTracks = mutableListOf<LocalVideoTrack>()
        if (enableVideo) {
            mediaManager.createLocalVideoTrack()?.let {
                videoTracks.add(it)
                videoTrackRegistry["local"] = it
            }
        }

        val dataTracks = mutableListOf<LocalDataTrack>()
        if (enableData) {
            mediaManager.createLocalDataTrack()?.let { dataTracks.add(it) }
        }

        val connectOptionsBuilder = ConnectOptions.Builder(token)
            .roomName(roomName)
            .audioTracks(audioTracks)
            .videoTracks(videoTracks)
            .dataTracks(dataTracks)
            .enableDominantSpeaker(enableDominantSpeaker)
            .enableNetworkQuality(enableNetworkQuality)

        sendEvent("roomConnecting", mapOf("roomName" to roomName))

        val room = Video.connect(context, connectOptionsBuilder.build(), roomListener)
        currentRoom = room

        return mapOf(
            "sid" to (room.sid ?: ""),
            "name" to room.name,
            "state" to "connecting",
            "localParticipant" to mapOf(
                "sid" to "",
                "identity" to "",
                "isLocal" to true,
                "audioTracks" to emptyList<Map<String, Any>>(),
                "videoTracks" to emptyList<Map<String, Any>>(),
                "dataTracks" to emptyList<Map<String, Any>>()
            ),
            "remoteParticipants" to emptyList<Map<String, Any>>()
        )
    }

    fun disconnect() {
        try {
            currentRoom?.disconnect()
            currentRoom = null
            videoTrackRegistry.clear()
        } catch (e: Exception) {
            Log.e(TAG, "Error disconnecting room: ${e.message}")
        }
    }

    fun getVideoTrack(trackSid: String?): VideoTrack? {
        if (trackSid == null || trackSid == "local" || trackSid.isEmpty()) {
            return videoTrackRegistry["local"] ?: mediaManager.localVideoTrack
        }
        return videoTrackRegistry[trackSid]
    }

    private fun sendEvent(event: String, data: Map<String, Any?>) {
        mainHandler.post {
            eventSink(mapOf("event" to event, "data" to data))
        }
    }

    private fun serializeRoom(room: Room): Map<String, Any?> {
        val local = room.localParticipant
        val localMap = if (local != null) serializeLocalParticipant(local) else emptyMap()

        val remoteList = room.remoteParticipants.map { serializeParticipant(it) }

        return mapOf(
            "sid" to room.sid,
            "name" to room.name,
            "state" to room.state.name.lowercase(),
            "localParticipant" to localMap,
            "remoteParticipants" to remoteList,
            "dominantSpeakerSid" to room.dominantSpeaker?.sid
        )
    }

    private fun serializeLocalParticipant(participant: LocalParticipant): Map<String, Any?> {
        val audioTracks = participant.audioTracks.map {
            mapOf(
                "sid" to it.trackSid,
                "name" to it.trackName,
                "trackType" to "audio",
                "isSubscribed" to true,
                "isEnabled" to it.isTrackEnabled
            )
        }
        val videoTracks = participant.videoTracks.map {
            mapOf(
                "sid" to it.trackSid,
                "name" to it.trackName,
                "trackType" to "video",
                "isSubscribed" to true,
                "isEnabled" to it.isTrackEnabled
            )
        }
        val dataTracks = participant.dataTracks.map {
            mapOf(
                "sid" to it.trackSid,
                "name" to it.trackName,
                "trackType" to "data",
                "isSubscribed" to true,
                "isEnabled" to it.isTrackEnabled
            )
        }

        return mapOf(
            "sid" to participant.sid,
            "identity" to participant.identity,
            "isLocal" to true,
            "networkQualityLevel" to participant.networkQualityLevel.ordinal,
            "audioTracks" to audioTracks,
            "videoTracks" to videoTracks,
            "dataTracks" to dataTracks
        )
    }

    private fun serializeParticipant(participant: RemoteParticipant): Map<String, Any?> {
        val audioTracks = participant.remoteAudioTracks.map {
            mapOf(
                "sid" to it.trackSid,
                "name" to it.trackName,
                "trackType" to "audio",
                "isSubscribed" to it.isTrackSubscribed,
                "isEnabled" to it.isTrackEnabled
            )
        }
        val videoTracks = participant.remoteVideoTracks.map {
            mapOf(
                "sid" to it.trackSid,
                "name" to it.trackName,
                "trackType" to "video",
                "isSubscribed" to it.isTrackSubscribed,
                "isEnabled" to it.isTrackEnabled
            )
        }
        val dataTracks = participant.remoteDataTracks.map {
            mapOf(
                "sid" to it.trackSid,
                "name" to it.trackName,
                "trackType" to "data",
                "isSubscribed" to it.isTrackSubscribed,
                "isEnabled" to it.isTrackEnabled
            )
        }

        return mapOf(
            "sid" to participant.sid,
            "identity" to participant.identity,
            "isLocal" to false,
            "networkQualityLevel" to participant.networkQualityLevel.ordinal,
            "audioTracks" to audioTracks,
            "videoTracks" to videoTracks,
            "dataTracks" to dataTracks
        )
    }
}
