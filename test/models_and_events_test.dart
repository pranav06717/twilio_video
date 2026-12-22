import 'package:flutter_test/flutter_test.dart';
import 'package:twilio_video/twilio_video.dart';

void main() {
  group('Twilio Video Models', () {
    test('TrackPublication serialization/deserialization', () {
      final map = {
        'sid': 'MT12345',
        'name': 'camera',
        'trackType': 'video',
        'isSubscribed': true,
        'isEnabled': true,
      };

      final pub = TrackPublication.fromMap(map);
      expect(pub.sid, 'MT12345');
      expect(pub.name, 'camera');
      expect(pub.trackType, TwilioTrackType.video);
      expect(pub.isSubscribed, true);
      expect(pub.isEnabled, true);

      final outMap = pub.toMap();
      expect(outMap['sid'], 'MT12345');
      expect(outMap['trackType'], 'video');
    });

    test('ParticipantInfo serialization/deserialization', () {
      final map = {
        'sid': 'PA123',
        'identity': 'alice',
        'isLocal': false,
        'networkQualityLevel': 4,
        'audioTracks': [
          {
            'sid': 'MT_audio_1',
            'name': 'microphone',
            'trackType': 'audio',
            'isSubscribed': true,
            'isEnabled': true,
          },
        ],
        'videoTracks': [
          {
            'sid': 'MT_video_1',
            'name': 'camera',
            'trackType': 'video',
            'isSubscribed': true,
            'isEnabled': true,
          },
        ],
        'dataTracks': [],
      };

      final participant = ParticipantInfo.fromMap(map);
      expect(participant.sid, 'PA123');
      expect(participant.identity, 'alice');
      expect(participant.isLocal, false);
      expect(participant.networkQualityLevel, NetworkQualityLevel.four);
      expect(participant.audioTracks.length, 1);
      expect(participant.videoTracks.length, 1);
      expect(participant.dataTracks.length, 0);
    });

    test('RoomInfo parsing', () {
      final map = {
        'sid': 'RM123',
        'name': 'test-room',
        'state': 'connected',
        'localParticipant': {
          'sid': 'PA_local',
          'identity': 'bob',
          'isLocal': true,
          'networkQualityLevel': 5,
          'audioTracks': [],
          'videoTracks': [],
          'dataTracks': [],
        },
        'remoteParticipants': [
          {
            'sid': 'PA_remote',
            'identity': 'alice',
            'isLocal': false,
            'networkQualityLevel': 4,
            'audioTracks': [],
            'videoTracks': [],
            'dataTracks': [],
          },
        ],
        'dominantSpeakerSid': 'PA_remote',
      };

      final room = RoomInfo.fromMap(map);
      expect(room.sid, 'RM123');
      expect(room.name, 'test-room');
      expect(room.state, TwilioRoomState.connected);
      expect(room.localParticipant.identity, 'bob');
      expect(room.remoteParticipants.length, 1);
      expect(room.dominantSpeakerSid, 'PA_remote');
    });
  });

  group('Twilio Video Events', () {
    test('Room events parsing', () {
      final connectedEvent = TwilioEvent.fromMap({
        'event': 'roomConnected',
        'data': {
          'sid': 'RM123',
          'name': 'room1',
          'state': 'connected',
          'localParticipant': {
            'sid': 'PA_loc',
            'identity': 'user1',
            'isLocal': true,
            'audioTracks': [],
            'videoTracks': [],
            'dataTracks': [],
          },
          'remoteParticipants': [],
        },
      });

      expect(connectedEvent, isA<RoomConnectedEvent>());
      final roomEv = connectedEvent as RoomConnectedEvent;
      expect(roomEv.roomInfo.name, 'room1');

      final connectFailedEvent = TwilioEvent.fromMap({
        'event': 'roomConnectFailed',
        'data': {'code': 20101, 'message': 'Invalid Access Token'},
      });
      expect(connectFailedEvent, isA<RoomConnectFailedEvent>());
      final failEv = connectFailedEvent as RoomConnectFailedEvent;
      expect(failEv.code, 20101);
      expect(failEv.message, 'Invalid Access Token');
    });

    test('Participant and Track events parsing', () {
      final partConn = TwilioEvent.fromMap({
        'event': 'participantConnected',
        'data': {
          'sid': 'PA_456',
          'identity': 'charlie',
          'isLocal': false,
          'audioTracks': [],
          'videoTracks': [],
          'dataTracks': [],
        },
      });
      expect(partConn, isA<ParticipantConnectedEvent>());

      final trackSub = TwilioEvent.fromMap({
        'event': 'trackSubscribed',
        'data': {
          'participantSid': 'PA_456',
          'sid': 'MT_999',
          'name': 'camera',
          'trackType': 'video',
          'isSubscribed': true,
          'isEnabled': true,
        },
      });
      expect(trackSub, isA<TrackSubscribedEvent>());
      final subEv = trackSub as TrackSubscribedEvent;
      expect(subEv.participantSid, 'PA_456');
      expect(subEv.publication.sid, 'MT_999');
      expect(subEv.publication.trackType, TwilioTrackType.video);
    });

    test('Data track message event parsing', () {
      final dataEv = TwilioEvent.fromMap({
        'event': 'dataTrackMessage',
        'data': {
          'participantSid': 'PA_456',
          'trackSid': 'MT_data',
          'message': 'Hello from Twilio!',
        },
      });
      expect(dataEv, isA<DataTrackMessageEvent>());
      final msgEv = dataEv as DataTrackMessageEvent;
      expect(msgEv.message, 'Hello from Twilio!');
      expect(msgEv.participantSid, 'PA_456');
    });

    test('Track publication failed event parsing', () {
      final pubFailEv = TwilioEvent.fromMap({
        'event': 'trackPublicationFailed',
        'data': {
          'participantSid': 'PA_loc',
          'trackName': 'camera',
          'trackType': 'video',
          'code': 53405,
          'message': 'Publish failed',
        },
      });
      expect(pubFailEv, isA<TrackPublicationFailedEvent>());
      final ev = pubFailEv as TrackPublicationFailedEvent;
      expect(ev.participantSid, 'PA_loc');
      expect(ev.trackName, 'camera');
      expect(ev.trackType, 'video');
      expect(ev.code, 53405);
      expect(ev.message, 'Publish failed');
    });
  });
}
