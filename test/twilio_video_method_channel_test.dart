import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twilio_video/src/models/models.dart';
import 'package:twilio_video/twilio_video_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platform = MethodChannelTwilioVideo();
  const channel = MethodChannel('twilio_video/methods');

  final List<MethodCall> log = <MethodCall>[];

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          log.add(methodCall);
          switch (methodCall.method) {
            case 'requestPermissions':
              return true;
            case 'connect':
              return {
                'sid': 'RM123',
                'name': methodCall.arguments['roomName'],
                'state': 'connecting',
                'localParticipant': {
                  'sid': 'PA_loc',
                  'identity': 'user1',
                  'isLocal': true,
                  'audioTracks': [],
                  'videoTracks': [],
                  'dataTracks': [],
                },
                'remoteParticipants': [],
              };
            case 'disconnect':
            case 'setAudioEnabled':
            case 'setVideoEnabled':
            case 'dispose':
              return null;
            case 'publishData':
              return true;
            case 'switchCamera':
              return true;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    log.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('requestPermissions invokes native method', () async {
    final res = await platform.requestPermissions();
    expect(res, true);
    expect(log.last.method, 'requestPermissions');
  });

  test('connect invokes native method with parameters', () async {
    final room = await platform.connect(
      token: 'jwt_token',
      roomName: 'daily_standup',
    );
    expect(room.name, 'daily_standup');
    expect(room.state, TwilioRoomState.connecting);
    expect(log.last.method, 'connect');
    expect(log.last.arguments['token'], 'jwt_token');
    expect(log.last.arguments['roomName'], 'daily_standup');
  });

  test('setAudioEnabled and setVideoEnabled', () async {
    await platform.setAudioEnabled(false);
    expect(log.last.method, 'setAudioEnabled');
    expect(log.last.arguments['enabled'], false);

    await platform.setVideoEnabled(true);
    expect(log.last.method, 'setVideoEnabled');
    expect(log.last.arguments['enabled'], true);
  });

  test('switchCamera', () async {
    final res = await platform.switchCamera();
    expect(res, true);
    expect(log.last.method, 'switchCamera');
  });

  test('publishData succeeds when native returns true', () async {
    await platform.publishData('hello');
    expect(log.last.method, 'publishData');
    expect(log.last.arguments['message'], 'hello');
  });

  test('publishData throws PlatformException when native returns false', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
          log.add(methodCall);
          return false;
        });

    expect(
      () => platform.publishData('hello'),
      throwsA(
        isA<PlatformException>().having(
          (e) => e.code,
          'code',
          'PUBLISH_DATA_FAILED',
        ),
      ),
    );
  });
}
