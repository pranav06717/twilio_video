import Foundation
import AVFoundation
import TwilioVideo

class MediaManager: NSObject {
    var localAudioTrack: LocalAudioTrack?
    var localVideoTrack: LocalVideoTrack?
    var localDataTrack: LocalDataTrack?

    private var cameraSource: CameraSource?
    private var frontCameraDevice: AVCaptureDevice?
    private var backCameraDevice: AVCaptureDevice?
    private var currentCameraDevice: AVCaptureDevice?
    private var pendingAudioEnabled: Bool = true
    private var pendingVideoEnabled: Bool = true

    override init() {
        super.init()
        initCameraDevices()
    }

    private func initCameraDevices() {
        frontCameraDevice = CameraSource.captureDevice(position: .front)
        backCameraDevice = CameraSource.captureDevice(position: .back)
        currentCameraDevice = frontCameraDevice ?? backCameraDevice
    }

    func createLocalAudioTrack() -> LocalAudioTrack? {
        if localAudioTrack == nil {
            localAudioTrack = LocalAudioTrack(options: nil, enabled: pendingAudioEnabled, name: "microphone")
        }
        return localAudioTrack
    }

    func setAudioEnabled(_ enabled: Bool) {
        pendingAudioEnabled = enabled
        localAudioTrack?.isEnabled = enabled
    }

    func createLocalVideoTrack() -> LocalVideoTrack? {
        if let existing = localVideoTrack {
            return existing
        }

        if currentCameraDevice == nil {
            initCameraDevices()
        }

        guard let device = currentCameraDevice else {
            print("TwilioMediaManager: No camera device available")
            return nil
        }

        let options = CameraSourceOptions { builder in
            // Default configuration
        }

        guard let camera = CameraSource(options: options, delegate: self) else {
            print("TwilioMediaManager: Failed to initialize CameraSource")
            return nil
        }

        cameraSource = camera
        guard let videoTrack = LocalVideoTrack(source: camera, enabled: pendingVideoEnabled, name: "camera") else {
            print("TwilioMediaManager: Failed to initialize LocalVideoTrack")
            return nil
        }

        camera.startCapture(device: device) { captureDevice, videoFormat, error in
            if let error = error {
                print("TwilioMediaManager: Camera startCapture error: \(error.localizedDescription)")
            } else {
                print("TwilioMediaManager: Camera capture started successfully")
            }
        }

        localVideoTrack = videoTrack
        return videoTrack
    }

    func setVideoEnabled(_ enabled: Bool) {
        pendingVideoEnabled = enabled
        localVideoTrack?.isEnabled = enabled
    }

    func switchCamera(completion: @escaping (Bool, Bool) -> Void) {
        guard let camera = cameraSource else {
            print("TwilioMediaManager: switchCamera failed - no active camera source (e.g., Simulator or video disabled)")
            completion(false, false)
            return
        }

        let newDevice: AVCaptureDevice? = (currentCameraDevice?.position == .front) ? backCameraDevice : frontCameraDevice
        guard let targetDevice = newDevice else {
            print("TwilioMediaManager: switchCamera failed - no alternate camera device available")
            completion(false, false)
            return
        }

        camera.selectCaptureDevice(targetDevice) { [weak self] captureDevice, videoFormat, error in
            guard let self = self else {
                completion(false, false)
                return
            }
            if let error = error {
                print("TwilioMediaManager: Failed to switch camera: \(error.localizedDescription)")
                completion(false, false)
            } else {
                self.currentCameraDevice = targetDevice
                let isFront = (targetDevice.position == .front)
                completion(true, isFront)
            }
        }
    }

    func isUsingFrontCamera() -> Bool {
        return currentCameraDevice?.position == .front
    }

    func createLocalDataTrack() -> LocalDataTrack? {
        if localDataTrack == nil {
            localDataTrack = LocalDataTrack()
        }
        return localDataTrack
    }

    func publishData(_ message: String) -> Bool {
        guard let dataTrack = localDataTrack else {
            return false
        }
        dataTrack.sendString(message)
        return true
    }

    func releaseMedia() {
        cameraSource?.stopCapture()
        cameraSource = nil
        localVideoTrack = nil
        localAudioTrack = nil
        localDataTrack = nil
        currentCameraDevice = nil
        pendingAudioEnabled = true
        pendingVideoEnabled = true
    }
}

extension MediaManager: CameraSourceDelegate {
    func cameraSourceDidFail(source: CameraSource, error: Error) {
        print("TwilioMediaManager: CameraSource failed with error: \(error.localizedDescription)")
    }

    func cameraSourceWasInterrupted(source: CameraSource, reason: AVCaptureSession.InterruptionReason) {
        print("TwilioMediaManager: CameraSource interrupted with reason: \(reason.rawValue)")
    }
}
