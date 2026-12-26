## 0.1.5

* Updated `README.md` to mark iOS (`15.0+`) as supported and document installation and setup steps for Android, iOS (SwiftPM / CocoaPods), and Web.

## 0.1.4

* Fixed iOS compile error by switching `dataTrack.sendString(message)` back to `dataTrack.send(message)` (`NS_SWIFT_NAME(send(_:))` in `TwilioVideo 5.11.3`).
* Fixed iOS compile error by coalescing optional `participant.sid ?? ""` when storing `dataTrackMetadata` in `RoomManager.swift`.

## 0.1.3

* Fixed iOS compile error by removing `IsacCodec` (removed in `TwilioVideo 5.11.x`) from `RoomManager.swift`.
* Fixed iOS compile error by calling `dataTrack.sendString(message)` instead of `dataTrack.send(message)` in `MediaManager.swift`.

## 0.1.2

* Updated iOS microphone permission request to use `AVAudioApplication.requestRecordPermission` on iOS 17+ with fallback to `AVAudioSession` on iOS 15–16.
* Added dynamic video track observer binding in `RoomManager` and `TwilioVideoPlatformView` so views mounted before track creation/subscription attach automatically and detach cleanly on unpublish/disconnect.
* Fixed incoming `dataTrackMessage` events on iOS to preserve `participantSid` and publication `trackSid` using cached metadata.
* Applied `audioCodecs` and `videoCodecs` preferences from `TwilioConnectOptions` to iOS `ConnectOptions`.
* Emitted `trackPublicationFailed` (`TrackPublicationFailedEvent`) instead of `trackSubscriptionFailed` for local track publish failures on iOS.
* Persisted pre-`connect` `setAudioEnabled`/`setVideoEnabled` state in iOS `MediaManager`, fixed strong `self` capture and diagnostic logging in `switchCamera`, and surfaced `publishData` failures as `PlatformException(code: 'PUBLISH_DATA_FAILED')` in `MethodChannelTwilioVideo`.

## 0.1.1

* Updated repository, issue tracker, and author metadata URLs.

## 0.1.0

* Stable release of `twilio_video` for Android and Web, with iOS support in pre-release.

## 0.1.0-dev.1

* Initial pre-release of `twilio_video`.
* Room connection, disconnection, reconnection, and dominant speaker / network quality events.
* Local audio/video/data tracks, camera switching, and `TwilioVideoView` rendering on Android (`PlatformViewLink`), iOS (`UiKitView`), and Web (`HtmlElementView`).
* Tested on Android and Web; iOS implementation is included as pre-release/untested.
