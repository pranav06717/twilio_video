import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'src/events/events.dart';
import 'src/models/models.dart';
import 'twilio_video_method_channel.dart';

abstract class TwilioVideoPlatform extends PlatformInterface {
  TwilioVideoPlatform() : super(token: _token);

  static final Object _token = Object();

  static TwilioVideoPlatform _instance = MethodChannelTwilioVideo();

  static TwilioVideoPlatform get instance => _instance;

  static set instance(TwilioVideoPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Broadcast stream of all Twilio Video events from the native platform.
  Stream<TwilioEvent> get events {
    throw UnimplementedError('events has not been implemented.');
  }

  /// Request runtime permissions and initialize camera/audio subsystem if required.
  Future<bool> requestPermissions() {
    throw UnimplementedError('requestPermissions() has not been implemented.');
  }

  /// Connect to a Twilio Video Room.
  Future<RoomInfo> connect({
    required String token,
    required String roomName,
    TwilioConnectOptions? options,
  }) {
    throw UnimplementedError('connect() has not been implemented.');
  }

  /// Disconnect from the currently active room.
  Future<void> disconnect() {
    throw UnimplementedError('disconnect() has not been implemented.');
  }

  /// Enable or disable local audio publishing (mute/unmute).
  Future<void> setAudioEnabled(bool enabled) {
    throw UnimplementedError('setAudioEnabled() has not been implemented.');
  }

  /// Enable or disable local video publishing.
  Future<void> setVideoEnabled(bool enabled) {
    throw UnimplementedError('setVideoEnabled() has not been implemented.');
  }

  /// Switch between front and back camera.
  Future<bool> switchCamera() {
    throw UnimplementedError('switchCamera() has not been implemented.');
  }

  /// Send a string message over the local data track to all room participants.
  Future<void> publishData(String message) {
    throw UnimplementedError('publishData() has not been implemented.');
  }

  /// Release native resources.
  Future<void> dispose() {
    throw UnimplementedError('dispose() has not been implemented.');
  }
}
