import Flutter
import UIKit
import TwilioVideo

class TwilioVideoViewFactory: NSObject, FlutterPlatformViewFactory {
    private let roomManager: RoomManager

    init(roomManager: RoomManager) {
        self.roomManager = roomManager
        super.init()
    }

    func create(
        withFrame frame: CGRect,
        viewIdentifier viewId: Int64,
        arguments args: Any?
    ) -> FlutterPlatformView {
        let creationParams = args as? [String: Any]
        return TwilioVideoPlatformView(
            frame: frame,
            viewIdentifier: viewId,
            arguments: creationParams,
            roomManager: roomManager
        )
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        return FlutterStandardMessageCodec.sharedInstance()
    }
}

class TwilioVideoPlatformView: NSObject, FlutterPlatformView {
    private let videoView: VideoView
    private let roomManager: RoomManager
    private let targetTrackSid: String?
    private var boundTrack: VideoTrack?
    private var observerId: UUID?

    init(
        frame: CGRect,
        viewIdentifier viewId: Int64,
        arguments args: [String: Any]?,
        roomManager: RoomManager
    ) {
        self.roomManager = roomManager
        self.videoView = VideoView(frame: frame)

        let trackSid = args?["trackSid"] as? String
        let isLocal = args?["isLocal"] as? Bool ?? false
        let mirror = args?["mirror"] as? Bool ?? false
        let scaleTypeStr = args?["scaleType"] as? String ?? "fill"

        self.targetTrackSid = isLocal ? "local" : trackSid
        super.init()

        videoView.shouldMirror = mirror
        videoView.contentMode = (scaleTypeStr.lowercased() == "fit") ? .scaleAspectFit : .scaleAspectFill
        videoView.clipsToBounds = true

        observerId = roomManager.addTrackObserver(trackSid: targetTrackSid) { [weak self] track in
            self?.updateBoundTrack(track)
        }
    }

    private func updateBoundTrack(_ track: VideoTrack?) {
        if let current = boundTrack, let next = track, current === next {
            return
        }
        if boundTrack == nil && track == nil {
            return
        }
        if let oldTrack = boundTrack {
            oldTrack.removeRenderer(videoView)
            boundTrack = nil
        }
        if let newTrack = track {
            boundTrack = newTrack
            newTrack.addRenderer(videoView)
            print("TwilioVideoPlatformView: Attached VideoView to track \(targetTrackSid ?? "local")")
        }
    }

    func view() -> UIView {
        return videoView
    }

    deinit {
        if let id = observerId {
            roomManager.removeTrackObserver(trackSid: targetTrackSid, id: id)
            observerId = nil
        }
        if let track = boundTrack {
            track.removeRenderer(videoView)
            boundTrack = nil
        }
    }
}
