import Foundation
import TwilioVideo

class RoomManager: NSObject {
    private let mediaManager: MediaManager
    private let eventSink: ([String: Any?]) -> Void

    var currentRoom: Room?
    private var videoTrackRegistry: [String: VideoTrack] = [:]

    init(mediaManager: MediaManager, eventSink: @escaping ([String: Any?]) -> Void) {
        self.mediaManager = mediaManager
        self.eventSink = eventSink
        super.init()
    }

    func connect(
        token: String,
        roomName: String,
        options: [String: Any?]?
    ) -> [String: Any?] {
        let enableAudio = options?["enableAudio"] as? Bool ?? true
        let enableVideo = options?["enableVideo"] as? Bool ?? true
        let enableData = options?["enableDataTracks"] as? Bool ?? true
        let enableDominantSpeaker = options?["enableDominantSpeaker"] as? Bool ?? true
        let enableNetworkQuality = options?["enableNetworkQuality"] as? Bool ?? true

        var audioTracks: [LocalAudioTrack] = []
        if enableAudio, let audioTrack = mediaManager.createLocalAudioTrack() {
            audioTracks.append(audioTrack)
        }

        var videoTracks: [LocalVideoTrack] = []
        if enableVideo, let videoTrack = mediaManager.createLocalVideoTrack() {
            videoTracks.append(videoTrack)
            videoTrackRegistry["local"] = videoTrack
        }

        var dataTracks: [LocalDataTrack] = []
        if enableData, let dataTrack = mediaManager.createLocalDataTrack() {
            dataTracks.append(dataTrack)
        }

        let connectOptions = ConnectOptions(token: token) { builder in
            builder.roomName = roomName
            builder.audioTracks = audioTracks
            builder.videoTracks = videoTracks
            builder.dataTracks = dataTracks
            builder.isDominantSpeakerEnabled = enableDominantSpeaker
            builder.isNetworkQualityEnabled = enableNetworkQuality
        }

        sendEvent(event: "roomConnecting", data: ["roomName": roomName])

        let room = TwilioVideoSDK.connect(options: connectOptions, delegate: self)
        currentRoom = room

        return [
            "sid": room.sid,
            "name": room.name,
            "state": "connecting",
            "localParticipant": [
                "sid": "",
                "identity": "",
                "isLocal": true,
                "audioTracks": [],
                "videoTracks": [],
                "dataTracks": []
            ],
            "remoteParticipants": []
        ]
    }

    func disconnect() {
        currentRoom?.disconnect()
        currentRoom = nil
        videoTrackRegistry.removeAll()
    }

    func getVideoTrack(trackSid: String?) -> VideoTrack? {
        guard let sid = trackSid, !sid.isEmpty, sid != "local" else {
            return videoTrackRegistry["local"] ?? mediaManager.localVideoTrack
        }
        return videoTrackRegistry[sid]
    }

    private func sendEvent(event: String, data: [String: Any?]) {
        DispatchQueue.main.async {
            self.eventSink(["event": event, "data": data])
        }
    }

    private func registerRemoteParticipant(_ participant: RemoteParticipant) {
        participant.delegate = self
        for pub in participant.remoteVideoTracks {
            if pub.isTrackSubscribed, let track = pub.remoteTrack {
                videoTrackRegistry[pub.trackSid] = track
            }
        }
        for dataPub in participant.remoteDataTracks {
            if dataPub.isTrackSubscribed, let track = dataPub.remoteTrack {
                track.delegate = self
            }
        }
    }

    private func serializeRoom(_ room: Room) -> [String: Any?] {
        let localMap: [String: Any?]
        if let local = room.localParticipant {
            localMap = serializeLocalParticipant(local)
        } else {
            localMap = [:]
        }

        let remoteList = room.remoteParticipants.map { serializeRemoteParticipant($0) }

        return [
            "sid": room.sid,
            "name": room.name,
            "state": "connected",
            "localParticipant": localMap,
            "remoteParticipants": remoteList,
            "dominantSpeakerSid": room.dominantSpeaker?.sid
        ]
    }

    private func serializeLocalParticipant(_ participant: LocalParticipant) -> [String: Any?] {
        let audioTracks = participant.localAudioTracks.map { pub in
            [
                "sid": pub.trackSid,
                "name": pub.trackName,
                "trackType": "audio",
                "isSubscribed": true,
                "isEnabled": pub.isTrackEnabled
            ]
        }
        let videoTracks = participant.localVideoTracks.map { pub in
            [
                "sid": pub.trackSid,
                "name": pub.trackName,
                "trackType": "video",
                "isSubscribed": true,
                "isEnabled": pub.isTrackEnabled
            ]
        }
        let dataTracks = participant.localDataTracks.map { pub in
            [
                "sid": pub.trackSid,
                "name": pub.trackName,
                "trackType": "data",
                "isSubscribed": true,
                "isEnabled": pub.isTrackEnabled
            ]
        }

        return [
            "sid": participant.sid,
            "identity": participant.identity,
            "isLocal": true,
            "networkQualityLevel": participant.networkQualityLevel.rawValue,
            "audioTracks": audioTracks,
            "videoTracks": videoTracks,
            "dataTracks": dataTracks
        ]
    }

    private func serializeRemoteParticipant(_ participant: RemoteParticipant) -> [String: Any?] {
        let audioTracks = participant.remoteAudioTracks.map { pub in
            [
                "sid": pub.trackSid,
                "name": pub.trackName,
                "trackType": "audio",
                "isSubscribed": pub.isTrackSubscribed,
                "isEnabled": pub.isTrackEnabled
            ]
        }
        let videoTracks = participant.remoteVideoTracks.map { pub in
            [
                "sid": pub.trackSid,
                "name": pub.trackName,
                "trackType": "video",
                "isSubscribed": pub.isTrackSubscribed,
                "isEnabled": pub.isTrackEnabled
            ]
        }
        let dataTracks = participant.remoteDataTracks.map { pub in
            [
                "sid": pub.trackSid,
                "name": pub.trackName,
                "trackType": "data",
                "isSubscribed": pub.isTrackSubscribed,
                "isEnabled": pub.isTrackEnabled
            ]
        }

        return [
            "sid": participant.sid,
            "identity": participant.identity,
            "isLocal": false,
            "networkQualityLevel": participant.networkQualityLevel.rawValue,
            "audioTracks": audioTracks,
            "videoTracks": videoTracks,
            "dataTracks": dataTracks
        ]
    }
}

// MARK: - RoomDelegate
extension RoomManager: RoomDelegate {
    func roomDidConnect(room: Room) {
        currentRoom = room

        if let local = room.localParticipant {
            local.delegate = self
            for pub in local.localVideoTracks {
                if let track = pub.localTrack {
                    videoTrackRegistry[pub.trackSid] = track
                    videoTrackRegistry["local"] = track
                }
            }
        }

        for participant in room.remoteParticipants {
            registerRemoteParticipant(participant)
        }

        sendEvent(event: "roomConnected", data: serializeRoom(room))
    }

    func roomDidFailToConnect(room: Room, error: Error) {
        currentRoom = nil
        videoTrackRegistry.removeAll()
        sendEvent(event: "roomConnectFailed", data: TwilioErrorMapper.toMap(error: error))
    }

    func roomIsReconnecting(room: Room, error: Error) {
        let nsError = error as NSError
        sendEvent(event: "roomReconnecting", data: [
            "roomSid": room.sid,
            "code": nsError.code,
            "message": nsError.localizedDescription
        ])
    }

    func roomDidReconnect(room: Room) {
        sendEvent(event: "roomReconnected", data: serializeRoom(room))
    }

    func roomDidDisconnect(room: Room, error: Error?) {
        currentRoom = nil
        videoTrackRegistry.removeAll()
        let nsError = error as NSError?
        sendEvent(event: "roomDisconnected", data: [
            "roomSid": room.sid,
            "code": nsError?.code,
            "message": nsError?.localizedDescription
        ])
    }

    func participantDidConnect(room: Room, participant: RemoteParticipant) {
        registerRemoteParticipant(participant)
        sendEvent(event: "participantConnected", data: serializeRemoteParticipant(participant))
    }

    func participantDidDisconnect(room: Room, participant: RemoteParticipant) {
        for pub in participant.remoteVideoTracks {
            videoTrackRegistry.removeValue(forKey: pub.trackSid)
        }
        sendEvent(event: "participantDisconnected", data: [
            "participantSid": participant.sid,
            "identity": participant.identity
        ])
    }

    func participantIsReconnecting(room: Room, participant: RemoteParticipant) {
        sendEvent(event: "participantReconnecting", data: [
            "participantSid": participant.sid
        ])
    }

    func participantDidReconnect(room: Room, participant: RemoteParticipant) {
        sendEvent(event: "participantReconnected", data: [
            "participantSid": participant.sid
        ])
    }

    func dominantSpeakerDidChange(room: Room, participant: RemoteParticipant?) {
        sendEvent(event: "dominantSpeakerChanged", data: [
            "participantSid": participant?.sid
        ])
    }
}

// MARK: - LocalParticipantDelegate
extension RoomManager: LocalParticipantDelegate {
    func localParticipantDidPublishAudioTrack(participant: LocalParticipant, audioTrackPublication: LocalAudioTrackPublication) {
        sendEvent(event: "trackPublished", data: [
            "participantSid": participant.sid,
            "sid": audioTrackPublication.trackSid,
            "name": audioTrackPublication.trackName,
            "trackType": "audio",
            "isSubscribed": true,
            "isEnabled": audioTrackPublication.isTrackEnabled
        ])
    }

    func localParticipantDidFailToPublishAudioTrack(participant: LocalParticipant, audioTrack: LocalAudioTrack, error: Error) {
        let nsError = error as NSError
        sendEvent(event: "trackSubscriptionFailed", data: [
            "participantSid": participant.sid,
            "trackSid": audioTrack.name,
            "code": nsError.code,
            "message": nsError.localizedDescription
        ])
    }

    func localParticipantDidPublishVideoTrack(participant: LocalParticipant, videoTrackPublication: LocalVideoTrackPublication) {
        if let track = videoTrackPublication.localTrack {
            videoTrackRegistry[videoTrackPublication.trackSid] = track
            videoTrackRegistry["local"] = track
        }
        sendEvent(event: "trackPublished", data: [
            "participantSid": participant.sid,
            "sid": videoTrackPublication.trackSid,
            "name": videoTrackPublication.trackName,
            "trackType": "video",
            "isSubscribed": true,
            "isEnabled": videoTrackPublication.isTrackEnabled
        ])
    }

    func localParticipantDidFailToPublishVideoTrack(participant: LocalParticipant, videoTrack: LocalVideoTrack, error: Error) {
        let nsError = error as NSError
        sendEvent(event: "trackSubscriptionFailed", data: [
            "participantSid": participant.sid,
            "trackSid": videoTrack.name,
            "code": nsError.code,
            "message": nsError.localizedDescription
        ])
    }

    func localParticipantDidPublishDataTrack(participant: LocalParticipant, dataTrackPublication: LocalDataTrackPublication) {
        sendEvent(event: "trackPublished", data: [
            "participantSid": participant.sid,
            "sid": dataTrackPublication.trackSid,
            "name": dataTrackPublication.trackName,
            "trackType": "data",
            "isSubscribed": true,
            "isEnabled": dataTrackPublication.isTrackEnabled
        ])
    }

    func localParticipantDidFailToPublishDataTrack(participant: LocalParticipant, dataTrack: LocalDataTrack, error: Error) {
        let nsError = error as NSError
        sendEvent(event: "trackSubscriptionFailed", data: [
            "participantSid": participant.sid,
            "trackSid": dataTrack.name,
            "code": nsError.code,
            "message": nsError.localizedDescription
        ])
    }

    func localParticipantNetworkQualityLevelDidChange(participant: LocalParticipant, networkQualityLevel: NetworkQualityLevel) {
        sendEvent(event: "networkQualityChanged", data: [
            "participantSid": participant.sid,
            "level": networkQualityLevel.rawValue
        ])
    }
}

// MARK: - RemoteParticipantDelegate
extension RoomManager: RemoteParticipantDelegate {
    func remoteParticipantDidPublishAudioTrack(participant: RemoteParticipant, publication: RemoteAudioTrackPublication) {
        sendEvent(event: "trackPublished", data: [
            "participantSid": participant.sid,
            "sid": publication.trackSid,
            "name": publication.trackName,
            "trackType": "audio",
            "isSubscribed": publication.isTrackSubscribed,
            "isEnabled": publication.isTrackEnabled
        ])
    }

    func remoteParticipantDidUnpublishAudioTrack(participant: RemoteParticipant, publication: RemoteAudioTrackPublication) {
        sendEvent(event: "trackUnpublished", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "trackType": "audio"
        ])
    }

    func didSubscribeToAudioTrack(audioTrack: RemoteAudioTrack, publication: RemoteAudioTrackPublication, participant: RemoteParticipant) {
        sendEvent(event: "trackSubscribed", data: [
            "participantSid": participant.sid,
            "sid": publication.trackSid,
            "name": publication.trackName,
            "trackType": "audio",
            "isSubscribed": true,
            "isEnabled": publication.isTrackEnabled
        ])
    }

    func didUnsubscribeFromAudioTrack(audioTrack: RemoteAudioTrack, publication: RemoteAudioTrackPublication, participant: RemoteParticipant) {
        sendEvent(event: "trackUnsubscribed", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "trackType": "audio"
        ])
    }

    func didFailToSubscribeToAudioTrack(publication: RemoteAudioTrackPublication, error: Error, participant: RemoteParticipant) {
        let nsError = error as NSError
        sendEvent(event: "trackSubscriptionFailed", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "code": nsError.code,
            "message": nsError.localizedDescription
        ])
    }

    func remoteParticipantDidPublishVideoTrack(participant: RemoteParticipant, publication: RemoteVideoTrackPublication) {
        sendEvent(event: "trackPublished", data: [
            "participantSid": participant.sid,
            "sid": publication.trackSid,
            "name": publication.trackName,
            "trackType": "video",
            "isSubscribed": publication.isTrackSubscribed,
            "isEnabled": publication.isTrackEnabled
        ])
    }

    func remoteParticipantDidUnpublishVideoTrack(participant: RemoteParticipant, publication: RemoteVideoTrackPublication) {
        videoTrackRegistry.removeValue(forKey: publication.trackSid)
        sendEvent(event: "trackUnpublished", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "trackType": "video"
        ])
    }

    func didSubscribeToVideoTrack(videoTrack: RemoteVideoTrack, publication: RemoteVideoTrackPublication, participant: RemoteParticipant) {
        videoTrackRegistry[publication.trackSid] = videoTrack
        sendEvent(event: "trackSubscribed", data: [
            "participantSid": participant.sid,
            "sid": publication.trackSid,
            "name": publication.trackName,
            "trackType": "video",
            "isSubscribed": true,
            "isEnabled": publication.isTrackEnabled
        ])
    }

    func didUnsubscribeFromVideoTrack(videoTrack: RemoteVideoTrack, publication: RemoteVideoTrackPublication, participant: RemoteParticipant) {
        videoTrackRegistry.removeValue(forKey: publication.trackSid)
        sendEvent(event: "trackUnsubscribed", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "trackType": "video"
        ])
    }

    func didFailToSubscribeToVideoTrack(publication: RemoteVideoTrackPublication, error: Error, participant: RemoteParticipant) {
        let nsError = error as NSError
        sendEvent(event: "trackSubscriptionFailed", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "code": nsError.code,
            "message": nsError.localizedDescription
        ])
    }

    func remoteParticipantDidPublishDataTrack(participant: RemoteParticipant, publication: RemoteDataTrackPublication) {
        sendEvent(event: "trackPublished", data: [
            "participantSid": participant.sid,
            "sid": publication.trackSid,
            "name": publication.trackName,
            "trackType": "data",
            "isSubscribed": publication.isTrackSubscribed,
            "isEnabled": publication.isTrackEnabled
        ])
    }

    func remoteParticipantDidUnpublishDataTrack(participant: RemoteParticipant, publication: RemoteDataTrackPublication) {
        sendEvent(event: "trackUnpublished", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "trackType": "data"
        ])
    }

    func didSubscribeToDataTrack(dataTrack: RemoteDataTrack, publication: RemoteDataTrackPublication, participant: RemoteParticipant) {
        dataTrack.delegate = self
        sendEvent(event: "trackSubscribed", data: [
            "participantSid": participant.sid,
            "sid": publication.trackSid,
            "name": publication.trackName,
            "trackType": "data",
            "isSubscribed": true,
            "isEnabled": publication.isTrackEnabled
        ])
    }

    func didUnsubscribeFromDataTrack(dataTrack: RemoteDataTrack, publication: RemoteDataTrackPublication, participant: RemoteParticipant) {
        sendEvent(event: "trackUnsubscribed", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "trackType": "data"
        ])
    }

    func didFailToSubscribeToDataTrack(publication: RemoteDataTrackPublication, error: Error, participant: RemoteParticipant) {
        let nsError = error as NSError
        sendEvent(event: "trackSubscriptionFailed", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "code": nsError.code,
            "message": nsError.localizedDescription
        ])
    }

    func remoteParticipantDidEnableAudioTrack(participant: RemoteParticipant, publication: RemoteAudioTrackPublication) {
        sendEvent(event: "trackEnabled", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid
        ])
    }

    func remoteParticipantDidDisableAudioTrack(participant: RemoteParticipant, publication: RemoteAudioTrackPublication) {
        sendEvent(event: "trackDisabled", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid
        ])
    }

    func remoteParticipantDidEnableVideoTrack(participant: RemoteParticipant, publication: RemoteVideoTrackPublication) {
        sendEvent(event: "trackEnabled", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid
        ])
    }

    func remoteParticipantDidDisableVideoTrack(participant: RemoteParticipant, publication: RemoteVideoTrackPublication) {
        sendEvent(event: "trackDisabled", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid
        ])
    }

    func remoteParticipantNetworkQualityLevelDidChange(participant: RemoteParticipant, networkQualityLevel: NetworkQualityLevel) {
        sendEvent(event: "networkQualityChanged", data: [
            "participantSid": participant.sid,
            "level": networkQualityLevel.rawValue
        ])
    }
}

// MARK: - RemoteDataTrackDelegate
extension RoomManager: RemoteDataTrackDelegate {
    func remoteDataTrackDidReceiveData(remoteDataTrack: RemoteDataTrack, message: Data) {
        if let str = String(data: message, encoding: .utf8) {
            sendEvent(event: "dataTrackMessage", data: [
                "participantSid": "",
                "trackSid": remoteDataTrack.name,
                "message": str
            ])
        }
    }

    func remoteDataTrackDidReceiveString(remoteDataTrack: RemoteDataTrack, message: String) {
        sendEvent(event: "dataTrackMessage", data: [
            "participantSid": "",
            "trackSid": remoteDataTrack.name,
            "message": message
        ])
    }
}
