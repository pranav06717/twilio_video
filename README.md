# twilio_video

A Flutter plugin for Twilio Programmable Video rooms, audio/video tracks, and native/web video rendering across Android, iOS, and Web.

## Platform Support & Requirements

| Platform | Status | Underlying SDK |
| :--- | :--- | :--- |
| Android (`minSdk 24`) | Supported | `com.twilio:video-android:7.10.4` |
| iOS (`15.0+`) | Supported | `TwilioVideo 5.11.3` (SwiftPM / CocoaPods) |
| Web | Supported | Twilio Video JS SDK `2.35.0` (loaded dynamically) |

---

## Installation & Platform Setup

Add the plugin to your `pubspec.yaml`:

```yaml
dependencies:
  twilio_video: ^0.1.5
```

### Android

- Set `minSdk = 24` (or higher) and `compileSdk = 36` (with Java/Kotlin 17) in your app's `android/app/build.gradle(.kts)`.
- The plugin automatically declares `CAMERA`, `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS`, `ACCESS_NETWORK_STATE`, `BLUETOOTH`, and `BLUETOOTH_CONNECT` in its manifest.
- Ensure `INTERNET` is declared in your app's `android/app/src/main/AndroidManifest.xml` for release builds:

```xml
<uses-permission android:name="android.permission.INTERNET" />
```

- Request runtime camera and microphone permissions with `TwilioVideo.requestPermissions()` before calling `TwilioVideo.connect()`.

### iOS

- Minimum deployment target is **iOS 15.0**. Update `platform :ios, '15.0'` in `ios/Podfile` (if using CocoaPods) and your Runner target's deployment target in Xcode.
- Add camera and microphone usage descriptions to your app's `ios/Runner/Info.plist`:

```xml
<key>NSCameraUsageDescription</key>
<string>Requires camera access for video calling.</string>
<key>NSMicrophoneUsageDescription</key>
<string>Requires microphone access for audio calling.</string>
```

- Works with either **Swift Package Manager** (`https://github.com/twilio/twilio-video-ios`, `from: "5.11.3"`) or **CocoaPods** (`TwilioVideo ~> 5.11.3`). To enable SwiftPM in Flutter:

```bash
flutter config --enable-swift-package-manager
```

> `5.11.3` is the final `TwilioVideo` release published to CocoaPods Trunk; future `6.x+` upgrades require SwiftPM.

- Request permissions with `TwilioVideo.requestPermissions()` before connecting. (On iOS 17+, this uses `AVAudioApplication.requestRecordPermission`, falling back to `AVAudioSession` on iOS 15–16.)
- **Simulator note:** iOS Simulator has no physical camera device, so `switchCamera()` returns `false`. Test camera capture and switching on a physical device.

### Web

- No manual `<script>` tag is required; `TwilioVideoWeb` dynamically loads Twilio Video JS SDK `2.35.0` on demand.
- Serve your app over **HTTPS** (or `localhost` during development) so browsers allow camera and microphone access via `getUserMedia`.

---

## Plugin API & How to Use

### 1. Request Camera & Microphone Permissions — `TwilioVideo.requestPermissions()`

Call before joining a room to prompt for camera and microphone access:

```dart
final bool granted = await TwilioVideo.requestPermissions();
if (!granted) {
  // Handle denied permissions
  return;
}
```

### 2. Listen to Room, Participant, Track & Network Events — `TwilioVideo.events`

Subscribe to the broadcast `Stream<TwilioEvent>` before calling `connect()`:

```dart
final subscription = TwilioVideo.events.listen((event) {
  if (event is RoomConnectedEvent) {
    final RoomInfo room = event.roomInfo;
    // room.sid, room.name, room.localParticipant, room.remoteParticipants
  } else if (event is RoomConnectFailedEvent) {
    debugPrint('Connect failed (${event.code}): ${event.message}');
  } else if (event is ParticipantConnectedEvent) {
    debugPrint('Joined: ${event.participant.identity}');
  } else if (event is ParticipantDisconnectedEvent) {
    debugPrint('Left: ${event.identity}');
  } else if (event is TrackSubscribedEvent) {
    // event.publication.trackType == TwilioTrackType.video -> render event.publication.sid
  } else if (event is TrackUnsubscribedEvent) {
    // Remove trackSid from UI
  } else if (event is NetworkQualityChangedEvent) {
    debugPrint('Network quality for ${event.participantSid}: ${event.level}');
  } else if (event is RoomDisconnectedEvent) {
    debugPrint('Disconnected from ${event.roomSid}');
  }
});
```

Key event types include:
- **Room**: `RoomConnectingEvent`, `RoomConnectedEvent`, `RoomConnectFailedEvent`, `RoomReconnectingEvent`, `RoomReconnectedEvent`, `RoomDisconnectedEvent`
- **Participants**: `ParticipantConnectedEvent`, `ParticipantDisconnectedEvent`, `ParticipantReconnectingEvent`, `ParticipantReconnectedEvent`, `DominantSpeakerChangedEvent`
- **Tracks & Media**: `TrackPublishedEvent`, `TrackUnpublishedEvent`, `TrackSubscribedEvent`, `TrackUnsubscribedEvent`, `TrackSubscriptionFailedEvent`, `TrackPublicationFailedEvent`, `TrackEnabledEvent`, `TrackDisabledEvent`, `DataTrackMessageEvent`
- **Network & Errors**: `NetworkQualityChangedEvent`, `TwilioErrorEvent`

### 3. Join or Initiate a Call — `TwilioVideo.connect()` & `TwilioConnectOptions`

Connect to a room using a Twilio Video Access Token and room name. Customize initial track and quality settings via `TwilioConnectOptions`:

```dart
final RoomInfo room = await TwilioVideo.connect(
  token: accessToken,
  roomName: 'my-video-room',
  options: const TwilioConnectOptions(
    enableAudio: true,
    enableVideo: true,
    enableDataTracks: true,
    enableDominantSpeaker: true,
    enableNetworkQuality: true,
  ),
);
```

### 4. Render Local & Remote Video — `TwilioVideoView`

Use `TwilioVideoView` inside your widget tree:

```dart
// Local camera preview (mirrored, filling container)
const TwilioVideoView(
  isLocal: true,
  mirror: true,
  scaleType: 'fill', // 'fill' or 'fit'
);

// Remote participant video track (use publication.sid from TrackSubscribedEvent / ParticipantInfo)
TwilioVideoView(
  trackSid: remoteVideoTrackSid,
  isLocal: false,
  mirror: false,
  scaleType: 'fit',
);
```

### 5. Mute Microphone & Toggle Camera — `setAudioEnabled()` & `setVideoEnabled()`

```dart
// Mute or unmute local microphone
await TwilioVideo.setAudioEnabled(false); // mute
await TwilioVideo.setAudioEnabled(true);  // unmute

// Disable or re-enable local camera track
await TwilioVideo.setVideoEnabled(false); // camera off
await TwilioVideo.setVideoEnabled(true);  // camera on
```

### 6. Leave Call & Release Resources — `disconnect()` & `dispose()`

```dart
// Leave the active room
await TwilioVideo.disconnect();

// Release native camera, audio, and track resources when done
await TwilioVideo.dispose();
```

See [example/lib/main.dart](example/lib/main.dart) for a complete runnable app.
