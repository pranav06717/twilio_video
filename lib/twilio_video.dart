import 'src/events/events.dart';
import 'src/models/models.dart';
import 'twilio_video_platform_interface.dart';

export 'src/events/events.dart';
export 'src/models/models.dart';
export 'src/widgets/twilio_video_view.dart';
export 'twilio_video_platform_interface.dart';

/// Top-level singleton helper for interacting with Twilio Video.
class TwilioVideo {
  TwilioVideo._();

  static TwilioVideoPlatform get _platform => TwilioVideoPlatform.instance;

  /// Broadcast stream of all Twilio Video events.
  static Stream<TwilioEvent> get events => _platform.events;

  /// Request runtime camera and microphone permissions.
  static Future<bool> requestPermissions() => _platform.requestPermissions();

  /// Connect to a Twilio Video room.
  static Future<RoomInfo> connect({
    required String token,
    required String roomName,
    TwilioConnectOptions? options,
  }) {
    return _platform.connect(
      token: token,
      roomName: roomName,
      options: options,
    );
  }

  /// Disconnect from the current active room.
  static Future<void> disconnect() => _platform.disconnect();

  /// Enable or disable local microphone audio.
  static Future<void> setAudioEnabled(bool enabled) =>
      _platform.setAudioEnabled(enabled);

  /// Enable or disable local camera video.
  static Future<void> setVideoEnabled(bool enabled) =>
      _platform.setVideoEnabled(enabled);

  /// Switch between front and rear cameras.
  static Future<bool> switchCamera() => _platform.switchCamera();

  /// Broadcast a data message string to all participants in the room.
  static Future<void> publishData(String message) =>
      _platform.publishData(message);

  /// Dispose native resources.
  static Future<void> dispose() => _platform.dispose();
}
