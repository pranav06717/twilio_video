import '../models/models.dart';

/// Base class for all Twilio Video events.
abstract class TwilioEvent {
  const TwilioEvent();

  factory TwilioEvent.fromMap(Map<dynamic, dynamic> map) {
    final eventType = map['event'] as String? ?? '';
    final data = (map['data'] as Map<dynamic, dynamic>?) ?? {};

    switch (eventType) {
      case 'roomConnecting':
        return RoomConnectingEvent(roomName: data['roomName'] as String? ?? '');
      case 'roomConnected':
        return RoomConnectedEvent(roomInfo: RoomInfo.fromMap(data));
      case 'roomConnectFailed':
        return RoomConnectFailedEvent(
          code: data['code'] as int? ?? -1,
          message: data['message'] as String? ?? 'Connection failed',
        );
      case 'roomReconnecting':
        return RoomReconnectingEvent(
          roomSid: data['roomSid'] as String? ?? '',
          code: data['code'] as int?,
          message: data['message'] as String?,
        );
      case 'roomReconnected':
        return RoomReconnectedEvent(roomInfo: RoomInfo.fromMap(data));
      case 'roomDisconnected':
        return RoomDisconnectedEvent(
          roomSid: data['roomSid'] as String? ?? '',
          code: data['code'] as int?,
          message: data['message'] as String?,
        );

      case 'participantConnected':
        return ParticipantConnectedEvent(
          participant: ParticipantInfo.fromMap(data),
        );
      case 'participantDisconnected':
        return ParticipantDisconnectedEvent(
          participantSid: data['participantSid'] as String? ?? '',
          identity: data['identity'] as String? ?? '',
        );
      case 'participantReconnecting':
        return ParticipantReconnectingEvent(
          participantSid: data['participantSid'] as String? ?? '',
        );
      case 'participantReconnected':
        return ParticipantReconnectedEvent(
          participantSid: data['participantSid'] as String? ?? '',
        );

      case 'trackPublished':
        return TrackPublishedEvent(
          participantSid: data['participantSid'] as String? ?? '',
          publication: TrackPublication.fromMap(data),
        );
      case 'trackUnpublished':
        return TrackUnpublishedEvent(
          participantSid: data['participantSid'] as String? ?? '',
          trackSid: data['trackSid'] as String? ?? '',
          trackType: data['trackType'] as String? ?? '',
        );
      case 'trackSubscribed':
        return TrackSubscribedEvent(
          participantSid: data['participantSid'] as String? ?? '',
          publication: TrackPublication.fromMap(data),
        );
      case 'trackUnsubscribed':
        return TrackUnsubscribedEvent(
          participantSid: data['participantSid'] as String? ?? '',
          trackSid: data['trackSid'] as String? ?? '',
          trackType: data['trackType'] as String? ?? '',
        );
      case 'trackSubscriptionFailed':
        return TrackSubscriptionFailedEvent(
          participantSid: data['participantSid'] as String? ?? '',
          trackSid: data['trackSid'] as String? ?? '',
          code: data['code'] as int? ?? -1,
          message: data['message'] as String? ?? '',
        );
      case 'trackPublicationFailed':
        return TrackPublicationFailedEvent(
          participantSid: data['participantSid'] as String? ?? '',
          trackName: data['trackName'] as String? ?? '',
          trackType: data['trackType'] as String? ?? '',
          code: data['code'] as int? ?? -1,
          message: data['message'] as String? ?? '',
        );

      case 'trackEnabled':
        return TrackEnabledEvent(
          participantSid: data['participantSid'] as String? ?? '',
          trackSid: data['trackSid'] as String? ?? '',
        );
      case 'trackDisabled':
        return TrackDisabledEvent(
          participantSid: data['participantSid'] as String? ?? '',
          trackSid: data['trackSid'] as String? ?? '',
        );

      case 'dataTrackMessage':
        return DataTrackMessageEvent(
          participantSid: data['participantSid'] as String? ?? '',
          message: data['message'] as String? ?? '',
          trackSid: data['trackSid'] as String? ?? '',
        );

      case 'dominantSpeakerChanged':
        return DominantSpeakerChangedEvent(
          participantSid: data['participantSid'] as String?,
        );

      case 'networkQualityChanged':
        return NetworkQualityChangedEvent(
          participantSid: data['participantSid'] as String? ?? '',
          level: NetworkQualityLevel.fromInt(data['level'] as int? ?? 0),
        );

      case 'cameraSwitched':
        return CameraSwitchedEvent(
          isFrontCamera: data['isFrontCamera'] as bool? ?? true,
        );

      case 'error':
        return TwilioErrorEvent(
          code: data['code'] as int? ?? -1,
          message: data['message'] as String? ?? 'Unknown error',
          platformCode: data['platformCode']?.toString(),
        );

      default:
        return UnknownTwilioEvent(eventType: eventType, data: data);
    }
  }
}

class RoomConnectingEvent extends TwilioEvent {
  final String roomName;
  const RoomConnectingEvent({required this.roomName});
}

class RoomConnectedEvent extends TwilioEvent {
  final RoomInfo roomInfo;
  const RoomConnectedEvent({required this.roomInfo});
}

class RoomConnectFailedEvent extends TwilioEvent {
  final int code;
  final String message;
  const RoomConnectFailedEvent({required this.code, required this.message});
}

class RoomReconnectingEvent extends TwilioEvent {
  final String roomSid;
  final int? code;
  final String? message;
  const RoomReconnectingEvent({required this.roomSid, this.code, this.message});
}

class RoomReconnectedEvent extends TwilioEvent {
  final RoomInfo roomInfo;
  const RoomReconnectedEvent({required this.roomInfo});
}

class RoomDisconnectedEvent extends TwilioEvent {
  final String roomSid;
  final int? code;
  final String? message;
  const RoomDisconnectedEvent({required this.roomSid, this.code, this.message});
}

class ParticipantConnectedEvent extends TwilioEvent {
  final ParticipantInfo participant;
  const ParticipantConnectedEvent({required this.participant});
}

class ParticipantDisconnectedEvent extends TwilioEvent {
  final String participantSid;
  final String identity;
  const ParticipantDisconnectedEvent({
    required this.participantSid,
    required this.identity,
  });
}

class ParticipantReconnectingEvent extends TwilioEvent {
  final String participantSid;
  const ParticipantReconnectingEvent({required this.participantSid});
}

class ParticipantReconnectedEvent extends TwilioEvent {
  final String participantSid;
  const ParticipantReconnectedEvent({required this.participantSid});
}

class TrackPublishedEvent extends TwilioEvent {
  final String participantSid;
  final TrackPublication publication;
  const TrackPublishedEvent({
    required this.participantSid,
    required this.publication,
  });
}

class TrackUnpublishedEvent extends TwilioEvent {
  final String participantSid;
  final String trackSid;
  final String trackType;
  const TrackUnpublishedEvent({
    required this.participantSid,
    required this.trackSid,
    required this.trackType,
  });
}

class TrackSubscribedEvent extends TwilioEvent {
  final String participantSid;
  final TrackPublication publication;
  const TrackSubscribedEvent({
    required this.participantSid,
    required this.publication,
  });
}

class TrackUnsubscribedEvent extends TwilioEvent {
  final String participantSid;
  final String trackSid;
  final String trackType;
  const TrackUnsubscribedEvent({
    required this.participantSid,
    required this.trackSid,
    required this.trackType,
  });
}

class TrackSubscriptionFailedEvent extends TwilioEvent {
  final String participantSid;
  final String trackSid;
  final int code;
  final String message;
  const TrackSubscriptionFailedEvent({
    required this.participantSid,
    required this.trackSid,
    required this.code,
    required this.message,
  });
}

class TrackPublicationFailedEvent extends TwilioEvent {
  final String participantSid;
  final String trackName;
  final String trackType;
  final int code;
  final String message;
  const TrackPublicationFailedEvent({
    required this.participantSid,
    required this.trackName,
    required this.trackType,
    required this.code,
    required this.message,
  });
}

class TrackEnabledEvent extends TwilioEvent {
  final String participantSid;
  final String trackSid;
  const TrackEnabledEvent({
    required this.participantSid,
    required this.trackSid,
  });
}

class TrackDisabledEvent extends TwilioEvent {
  final String participantSid;
  final String trackSid;
  const TrackDisabledEvent({
    required this.participantSid,
    required this.trackSid,
  });
}

class DataTrackMessageEvent extends TwilioEvent {
  final String participantSid;
  final String message;
  final String trackSid;
  const DataTrackMessageEvent({
    required this.participantSid,
    required this.message,
    required this.trackSid,
  });
}

class DominantSpeakerChangedEvent extends TwilioEvent {
  final String? participantSid;
  const DominantSpeakerChangedEvent({this.participantSid});
}

class NetworkQualityChangedEvent extends TwilioEvent {
  final String participantSid;
  final NetworkQualityLevel level;
  const NetworkQualityChangedEvent({
    required this.participantSid,
    required this.level,
  });
}

class CameraSwitchedEvent extends TwilioEvent {
  final bool isFrontCamera;
  const CameraSwitchedEvent({required this.isFrontCamera});
}

class TwilioErrorEvent extends TwilioEvent {
  final int code;
  final String message;
  final String? platformCode;
  const TwilioErrorEvent({
    required this.code,
    required this.message,
    this.platformCode,
  });
}

class UnknownTwilioEvent extends TwilioEvent {
  final String eventType;
  final Map<dynamic, dynamic> data;
  const UnknownTwilioEvent({required this.eventType, required this.data});
}
