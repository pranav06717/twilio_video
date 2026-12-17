import 'package:flutter_test/flutter_test.dart';
import 'package:twilio_video/twilio_video.dart';
import 'package:twilio_video/twilio_video_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockTwilioVideoPlatform
    with MockPlatformInterfaceMixin
    implements TwilioVideoPlatform {
  @override
  Stream<TwilioEvent> get events => const Stream.empty();

  @override
  Future<bool> requestPermissions() => Future.value(true);

  @override
  Future<RoomInfo> connect({
    required String token,
    required String roomName,
    TwilioConnectOptions? options,
  }) {
    return Future.value(
      RoomInfo(
        sid: 'RM_mock',
        name: roomName,
        state: TwilioRoomState.connected,
        localParticipant: const ParticipantInfo(
          sid: 'PA_local',
          identity: 'test_user',
          isLocal: true,
        ),
        remoteParticipants: const [],
      ),
    );
  }

  @override
  Future<void> disconnect() => Future.value();

  @override
  Future<void> setAudioEnabled(bool enabled) => Future.value();

  @override
  Future<void> setVideoEnabled(bool enabled) => Future.value();

  @override
  Future<bool> switchCamera() => Future.value(true);

  @override
  Future<void> publishData(String message) => Future.value();

  @override
  Future<void> dispose() => Future.value();
}

void main() {
  final TwilioVideoPlatform initialPlatform = TwilioVideoPlatform.instance;

  test('$MethodChannelTwilioVideo is the default instance', () {
    expect(initialPlatform, isInstanceOf<MethodChannelTwilioVideo>());
  });

  test('TwilioVideo facade connects and returns RoomInfo', () async {
    final fakePlatform = MockTwilioVideoPlatform();
    TwilioVideoPlatform.instance = fakePlatform;

    final room = await TwilioVideo.connect(
      token: 'fake_token',
      roomName: 'test_room',
    );

    expect(room.name, 'test_room');
    expect(room.state, TwilioRoomState.connected);
    expect(room.localParticipant.identity, 'test_user');
  });
}
