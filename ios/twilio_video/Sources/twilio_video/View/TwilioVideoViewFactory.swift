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
    private var boundTrack: VideoTrack?

    init(
        frame: CGRect,
        viewIdentifier viewId: Int64,
        arguments args: [String: Any]?,
        roomManager: RoomManager
    ) {
        self.roomManager = roomManager
        self.videoView = VideoView(frame: frame)
        super.init()

        let trackSid = args?["trackSid"] as? String
        let isLocal = args?["isLocal"] as? Bool ?? false
        let mirror = args?["mirror"] as? Bool ?? false
        let scaleTypeStr = args?["scaleType"] as? String ?? "fill"

        videoView.shouldMirror = mirror
        videoView.contentMode = (scaleTypeStr.lowercased() == "fit") ? .scaleAspectFit : .scaleAspectFill
        videoView.clipsToBounds = true

        let targetTrackSid = isLocal ? "local" : trackSid
        bindToTrack(targetTrackSid)
    }

    private func bindToTrack(_ trackSid: String?) {
        guard let track = roomManager.getVideoTrack(trackSid: trackSid) else {
            print("TwilioVideoPlatformView: VideoTrack not found for \(trackSid ?? "nil")")
            return
        }
        boundTrack = track
        track.addRenderer(videoView)
        print("TwilioVideoPlatformView: Attached VideoView to track \(trackSid ?? "local")")
    }

    func view() -> UIView {
        return videoView
    }

    deinit {
        if let track = boundTrack {
            track.removeRenderer(videoView)
            boundTrack = nil
        }
    }
}
