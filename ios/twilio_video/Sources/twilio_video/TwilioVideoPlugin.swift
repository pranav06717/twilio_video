import Flutter
import UIKit
import AVFoundation
import AVFAudio

public class TwilioVideoPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {
    private var methodChannel: FlutterMethodChannel?
    private var eventChannel: FlutterEventChannel?
    private var eventSink: FlutterEventSink?

    private var mediaManager: MediaManager?
    private var roomManager: RoomManager?

    public static func register(with registrar: FlutterPluginRegistrar) {
        let instance = TwilioVideoPlugin()

        let methodChannel = FlutterMethodChannel(name: "twilio_video/methods", binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(instance, channel: methodChannel)
        instance.methodChannel = methodChannel

        let eventChannel = FlutterEventChannel(name: "twilio_video/events", binaryMessenger: registrar.messenger())
        eventChannel.setStreamHandler(instance)
        instance.eventChannel = eventChannel

        let mm = MediaManager()
        instance.mediaManager = mm

        let rm = RoomManager(mediaManager: mm) { eventMap in
            DispatchQueue.main.async {
                instance.eventSink?(eventMap)
            }
        }
        instance.roomManager = rm

        let factory = TwilioVideoViewFactory(roomManager: rm)
        registrar.register(factory, withId: "twilio_video/video_view")
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let mm = mediaManager, let rm = roomManager else {
            result(FlutterError(code: "UNINITIALIZED", message: "Plugin managers are not initialized", details: nil))
            return
        }

        switch call.method {
        case "requestPermissions":
            handleRequestPermissions(result: result)
        case "connect":
            guard let args = call.arguments as? [String: Any],
                  let token = args["token"] as? String,
                  let roomName = args["roomName"] as? String else {
                result(FlutterError(code: "INVALID_ARGUMENTS", message: "token and roomName are required", details: nil))
                return
            }
            let options = args["options"] as? [String: Any]
            let roomInfo = rm.connect(token: token, roomName: roomName, options: options)
            result(roomInfo)
        case "disconnect":
            rm.disconnect()
            result(nil)
        case "setAudioEnabled":
            let args = call.arguments as? [String: Any]
            let enabled = args?["enabled"] as? Bool ?? true
            mm.setAudioEnabled(enabled)
            result(nil)
        case "setVideoEnabled":
            let args = call.arguments as? [String: Any]
            let enabled = args?["enabled"] as? Bool ?? true
            mm.setVideoEnabled(enabled)
            result(nil)
        case "switchCamera":
            mm.switchCamera { [weak self] success, isFront in
                DispatchQueue.main.async {
                    if success {
                        self?.eventSink?([
                            "event": "cameraSwitched",
                            "data": ["isFrontCamera": isFront]
                        ])
                    }
                    result(success)
                }
            }
        case "publishData":
            let args = call.arguments as? [String: Any]
            let message = args?["message"] as? String ?? ""
            let success = mm.publishData(message)
            result(success)
        case "dispose":
            rm.disconnect()
            mm.releaseMedia()
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func handleRequestPermissions(result: @escaping FlutterResult) {
        var cameraGranted = false
        var micGranted = false

        let group = DispatchGroup()

        group.enter()
        AVCaptureDevice.requestAccess(for: .video) { granted in
            cameraGranted = granted
            group.leave()
        }

        group.enter()
        if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission { granted in
                micGranted = granted
                group.leave()
            }
        } else {
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                micGranted = granted
                group.leave()
            }
        }

        group.notify(queue: .main) {
            result(cameraGranted && micGranted)
        }
    }

    public func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        self.eventSink = events
        return nil
    }

    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        self.eventSink = nil
        return nil
    }
}
