import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'src/events/events.dart';
import 'src/models/models.dart';
import 'twilio_video_platform_interface.dart';

/// An implementation of [TwilioVideoPlatform] that uses method channels and event channels.
class MethodChannelTwilioVideo extends TwilioVideoPlatform {
  @visibleForTesting
  final methodChannel = const MethodChannel('twilio_video/methods');

  @visibleForTesting
  final eventChannel = const EventChannel('twilio_video/events');

  Stream<TwilioEvent>? _eventStream;

  @override
  Stream<TwilioEvent> get events {
    _eventStream ??= eventChannel.receiveBroadcastStream().map((dynamic event) {
      if (event is Map) {
        return TwilioEvent.fromMap(event);
      }
      return UnknownTwilioEvent(eventType: 'raw', data: {'raw': event});
    });
    return _eventStream!;
  }

  @override
  Future<bool> requestPermissions() async {
    final result = await methodChannel.invokeMethod<bool>('requestPermissions');
    return result ?? false;
  }

  @override
  Future<RoomInfo> connect({
    required String token,
    required String roomName,
    TwilioConnectOptions? options,
  }) async {
    final result = await methodChannel
        .invokeMethod<Map<dynamic, dynamic>>('connect', {
          'token': token,
          'roomName': roomName,
          'options': options?.toMap() ?? const TwilioConnectOptions().toMap(),
        });
    if (result == null) {
      throw PlatformException(
        code: 'CONNECT_FAILED',
        message: 'Native connect returned null',
      );
    }
    return RoomInfo.fromMap(result);
  }

  @override
  Future<void> disconnect() async {
    await methodChannel.invokeMethod<void>('disconnect');
  }

  @override
  Future<void> setAudioEnabled(bool enabled) async {
    await methodChannel.invokeMethod<void>('setAudioEnabled', {
      'enabled': enabled,
    });
  }

  @override
  Future<void> setVideoEnabled(bool enabled) async {
    await methodChannel.invokeMethod<void>('setVideoEnabled', {
      'enabled': enabled,
    });
  }

  @override
  Future<bool> switchCamera() async {
    final result = await methodChannel.invokeMethod<bool>('switchCamera');
    return result ?? false;
  }

  @override
  Future<void> publishData(String message) async {
    final success = await methodChannel.invokeMethod<bool>('publishData', {
      'message': message,
    });
    if (success != true) {
      throw PlatformException(
        code: 'PUBLISH_DATA_FAILED',
        message: 'Failed to publish data: local data track is not available',
      );
    }
  }

  @override
  Future<void> dispose() async {
    await methodChannel.invokeMethod<void>('dispose');
  }
}
