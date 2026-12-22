import Foundation
import TwilioVideo

class RoomManager: NSObject {
    private let mediaManager: MediaManager
    private let eventSink: ([String: Any?]) -> Void

    var currentRoom: Room?
    private var videoTrackRegistry: [String: VideoTrack] = [:]
    private var trackObservers: [String: [UUID: (VideoTrack?) -> Void]] = [:]
    private var dataTrackMetadata: [ObjectIdentifier: (participantSid: String, trackSid: String)] = [:]

    init(mediaManager: MediaManager, eventSink: @escaping ([String: Any?]) -> Void) {
        self.mediaManager = mediaManager
        self.eventSink = eventSink
        super.init()
    }

    private static func normalizedTrackKey(_ trackSid: String?) -> String {
        guard let sid = trackSid, !sid.isEmpty, sid != "local" else {
            return "local"
        }
        return sid
    }

    private static func parseAudioCodecs(_ raw: String?) -> [AudioCodec] {
        guard let raw = raw else { return [] }
        return raw.split(separator: ",").compactMap { token in
            switch token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "opus": return OpusCodec()
            case "isac": return IsacCodec()
            case "pcma": return PcmaCodec()
            case "pcmu": return PcmuCodec()
            case "g722": return G722Codec()
            default: return nil
            }
        }
    }

    private static func parseVideoCodecs(_ raw: String?) -> [VideoCodec] {
        guard let raw = raw else { return [] }
        return raw.split(separator: ",").compactMap { token in
            switch token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "vp8": return Vp8Codec()
            case "vp9": return Vp9Codec()
            case "h264": return H264Codec()
            default: return nil
            }
        }
    }

    @discardableResult
    func addTrackObserver(trackSid: String?, handler: @escaping (VideoTrack?) -> Void) -> UUID {
        let key = Self.normalizedTrackKey(trackSid)
        let id = UUID()
        let register = { [weak self] in
            guard let self = self else { return }
            var map = self.trackObservers[key] ?? [:]
            map[id] = handler
            self.trackObservers[key] = map
            handler(self.getVideoTrack(trackSid: key))
        }
        if Thread.isMainThread {
            register()
        } else {
            DispatchQueue.main.async(execute: register)
        }
        return id
    }

    func removeTrackObserver(trackSid: String?, id: UUID) {
        let key = Self.normalizedTrackKey(trackSid)
        let unregister = { [weak self] in
            guard let self = self else { return }
            self.trackObservers[key]?.removeValue(forKey: id)
            if self.trackObservers[key]?.isEmpty == true {
                self.trackObservers.removeValue(forKey: key)
            }
        }
        if Thread.isMainThread {
            unregister()
        } else {
            DispatchQueue.main.async(execute: unregister)
        }
    }

    private func notifyTrackObservers(for key: String, track: VideoTrack?) {
        let emit = { [weak self] in
            guard let self = self, let observers = self.trackObservers[key] else { return }
            for handler in observers.values {
                handler(track)
            }
        }
        if Thread.isMainThread {
            emit()
        } else {
            DispatchQueue.main.async(execute: emit)
        }
    }

    private func clearTrackState() {
        let keysToNotify = Array(Set(videoTrackRegistry.keys).union(trackObservers.keys))
        videoTrackRegistry.removeAll()
        dataTrackMetadata.removeAll()
        for key in keysToNotify {
            notifyTrackObservers(for: key, track: nil)
        }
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
        let preferredAudioCodecs = Self.parseAudioCodecs(options?["audioCodecs"] as? String)
        let preferredVideoCodecs = Self.parseVideoCodecs(options?["videoCodecs"] as? String)

        var audioTracks: [LocalAudioTrack] = []
        if enableAudio, let audioTrack = mediaManager.createLocalAudioTrack() {
            audioTracks.append(audioTrack)
        }

        var videoTracks: [LocalVideoTrack] = []
        if enableVideo, let videoTrack = mediaManager.createLocalVideoTrack() {
            videoTracks.append(videoTrack)
            videoTrackRegistry["local"] = videoTrack
            notifyTrackObservers(for: "local", track: videoTrack)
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
            if !preferredAudioCodecs.isEmpty {
                builder.preferredAudioCodecs = preferredAudioCodecs
            }
            if !preferredVideoCodecs.isEmpty {
                builder.preferredVideoCodecs = preferredVideoCodecs
            }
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
        clearTrackState()
    }

    func getVideoTrack(trackSid: String?) -> VideoTrack? {
        guard let sid = trackSid, !sid.isEmpty, sid != "local" else {
            return videoTrackRegistry["local"] ?? mediaManager.localVideoTrack
        }
        return videoTrackRegistry[sid]
    }

    private func sendEvent(event: String, data: [String: Any?]) {
        DispatchQueue.main.async { [weak self] in
            self?.eventSink(["event": event, "data": data])
        }
    }

    private func registerRemoteParticipant(_ participant: RemoteParticipant) {
        participant.delegate = self
        for pub in participant.remoteVideoTracks {
            if pub.isTrackSubscribed, let track = pub.remoteTrack {
                videoTrackRegistry[pub.trackSid] = track
                notifyTrackObservers(for: pub.trackSid, track: track)
            }
        }
        for dataPub in participant.remoteDataTracks {
            if dataPub.isTrackSubscribed, let track = dataPub.remoteTrack {
                dataTrackMetadata[ObjectIdentifier(track)] = (participant.sid, dataPub.trackSid)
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
                    notifyTrackObservers(for: pub.trackSid, track: track)
                    notifyTrackObservers(for: "local", track: track)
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
        clearTrackState()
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
        clearTrackState()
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
            notifyTrackObservers(for: pub.trackSid, track: nil)
        }
        for dataPub in participant.remoteDataTracks {
            if let track = dataPub.remoteTrack {
                dataTrackMetadata.removeValue(forKey: ObjectIdentifier(track))
            }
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
        sendEvent(event: "trackPublicationFailed", data: [
            "participantSid": participant.sid,
            "trackName": audioTrack.name,
            "trackType": "audio",
            "code": nsError.code,
            "message": nsError.localizedDescription
        ])
    }

    func localParticipantDidPublishVideoTrack(participant: LocalParticipant, videoTrackPublication: LocalVideoTrackPublication) {
        if let track = videoTrackPublication.localTrack {
            videoTrackRegistry[videoTrackPublication.trackSid] = track
            videoTrackRegistry["local"] = track
            notifyTrackObservers(for: videoTrackPublication.trackSid, track: track)
            notifyTrackObservers(for: "local", track: track)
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
        sendEvent(event: "trackPublicationFailed", data: [
            "participantSid": participant.sid,
            "trackName": videoTrack.name,
            "trackType": "video",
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
        sendEvent(event: "trackPublicationFailed", data: [
            "participantSid": participant.sid,
            "trackName": dataTrack.name,
            "trackType": "data",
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
        notifyTrackObservers(for: publication.trackSid, track: nil)
        sendEvent(event: "trackUnpublished", data: [
            "participantSid": participant.sid,
            "trackSid": publication.trackSid,
            "trackType": "video"
        ])
    }

    func didSubscribeToVideoTrack(videoTrack: RemoteVideoTrack, publication: RemoteVideoTrackPublication, participant: RemoteParticipant) {
        videoTrackRegistry[publication.trackSid] = videoTrack
        notifyTrackObservers(for: publication.trackSid, track: videoTrack)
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
        notifyTrackObservers(for: publication.trackSid, track: nil)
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
        dataTrackMetadata[ObjectIdentifier(dataTrack)] = (participant.sid, publication.trackSid)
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
        dataTrackMetadata.removeValue(forKey: ObjectIdentifier(dataTrack))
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
            let metadata = dataTrackMetadata[ObjectIdentifier(remoteDataTrack)]
            sendEvent(event: "dataTrackMessage", data: [
                "participantSid": metadata?.participantSid ?? "",
                "trackSid": metadata?.trackSid ?? remoteDataTrack.name,
                "message": str
            ])
        }
    }

    func remoteDataTrackDidReceiveString(remoteDataTrack: RemoteDataTrack, message: String) {
        let metadata = dataTrackMetadata[ObjectIdentifier(remoteDataTrack)]
        sendEvent(event: "dataTrackMessage", data: [
            "participantSid": metadata?.participantSid ?? "",
            "trackSid": metadata?.trackSid ?? remoteDataTrack.name,
            "message": message
        ])
    }
}
