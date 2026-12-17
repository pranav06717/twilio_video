/// Room state representing the native connection lifecycle.
enum TwilioRoomState {
  connecting,
  connected,
  reconnecting,
  reconnected,
  disconnected,
  failed,
}

/// Network quality rating from 0 to 5 or unknown.
enum NetworkQualityLevel {
  unknown,
  zero,
  one,
  two,
  three,
  four,
  five;

  static NetworkQualityLevel fromInt(int value) {
    switch (value) {
      case 0:
        return NetworkQualityLevel.zero;
      case 1:
        return NetworkQualityLevel.one;
      case 2:
        return NetworkQualityLevel.two;
      case 3:
        return NetworkQualityLevel.three;
      case 4:
        return NetworkQualityLevel.four;
      case 5:
        return NetworkQualityLevel.five;
      default:
        return NetworkQualityLevel.unknown;
    }
  }
}

/// Track type indicator.
enum TwilioTrackType { audio, video, data }

/// Track publication model.
class TrackPublication {
  final String sid;
  final String name;
  final TwilioTrackType trackType;
  final bool isSubscribed;
  final bool isEnabled;

  const TrackPublication({
    required this.sid,
    required this.name,
    required this.trackType,
    required this.isSubscribed,
    this.isEnabled = true,
  });

  factory TrackPublication.fromMap(Map<dynamic, dynamic> map) {
    TwilioTrackType parseTrackType(String? type) {
      switch (type?.toLowerCase()) {
        case 'audio':
          return TwilioTrackType.audio;
        case 'video':
          return TwilioTrackType.video;
        case 'data':
          return TwilioTrackType.data;
        default:
          return TwilioTrackType.video;
      }
    }

    return TrackPublication(
      sid: map['sid'] as String? ?? '',
      name: map['name'] as String? ?? '',
      trackType: parseTrackType(map['trackType'] as String?),
      isSubscribed: map['isSubscribed'] as bool? ?? false,
      isEnabled: map['isEnabled'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'sid': sid,
      'name': name,
      'trackType': trackType.name,
      'isSubscribed': isSubscribed,
      'isEnabled': isEnabled,
    };
  }
}

/// Participant information model.
class ParticipantInfo {
  final String sid;
  final String identity;
  final bool isLocal;
  final NetworkQualityLevel networkQualityLevel;
  final List<TrackPublication> audioTracks;
  final List<TrackPublication> videoTracks;
  final List<TrackPublication> dataTracks;

  const ParticipantInfo({
    required this.sid,
    required this.identity,
    this.isLocal = false,
    this.networkQualityLevel = NetworkQualityLevel.unknown,
    this.audioTracks = const [],
    this.videoTracks = const [],
    this.dataTracks = const [],
  });

  factory ParticipantInfo.fromMap(Map<dynamic, dynamic> map) {
    List<TrackPublication> parsePublications(dynamic list) {
      if (list is List) {
        return list
            .map(
              (item) => TrackPublication.fromMap(item as Map<dynamic, dynamic>),
            )
            .toList();
      }
      return [];
    }

    return ParticipantInfo(
      sid: map['sid'] as String? ?? '',
      identity: map['identity'] as String? ?? '',
      isLocal: map['isLocal'] as bool? ?? false,
      networkQualityLevel:
          map['networkQualityLevel'] != null
              ? NetworkQualityLevel.fromInt(map['networkQualityLevel'] as int)
              : NetworkQualityLevel.unknown,
      audioTracks: parsePublications(map['audioTracks']),
      videoTracks: parsePublications(map['videoTracks']),
      dataTracks: parsePublications(map['dataTracks']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'sid': sid,
      'identity': identity,
      'isLocal': isLocal,
      'networkQualityLevel': networkQualityLevel.index,
      'audioTracks': audioTracks.map((e) => e.toMap()).toList(),
      'videoTracks': videoTracks.map((e) => e.toMap()).toList(),
      'dataTracks': dataTracks.map((e) => e.toMap()).toList(),
    };
  }
}

/// Summary of an active room.
class RoomInfo {
  final String sid;
  final String name;
  final TwilioRoomState state;
  final ParticipantInfo localParticipant;
  final List<ParticipantInfo> remoteParticipants;
  final String? dominantSpeakerSid;

  const RoomInfo({
    required this.sid,
    required this.name,
    required this.state,
    required this.localParticipant,
    this.remoteParticipants = const [],
    this.dominantSpeakerSid,
  });

  factory RoomInfo.fromMap(Map<dynamic, dynamic> map) {
    TwilioRoomState parseState(String? s) {
      switch (s?.toLowerCase()) {
        case 'connecting':
          return TwilioRoomState.connecting;
        case 'connected':
          return TwilioRoomState.connected;
        case 'reconnecting':
          return TwilioRoomState.reconnecting;
        case 'reconnected':
          return TwilioRoomState.reconnected;
        case 'disconnected':
          return TwilioRoomState.disconnected;
        default:
          return TwilioRoomState.failed;
      }
    }

    final localPartMap =
        map['localParticipant'] as Map<dynamic, dynamic>? ?? {};
    final remoteList =
        (map['remoteParticipants'] as List?)
            ?.map((e) => ParticipantInfo.fromMap(e as Map<dynamic, dynamic>))
            .toList() ??
        [];

    return RoomInfo(
      sid: map['sid'] as String? ?? '',
      name: map['name'] as String? ?? '',
      state: parseState(map['state'] as String?),
      localParticipant: ParticipantInfo.fromMap(localPartMap),
      remoteParticipants: remoteList,
      dominantSpeakerSid: map['dominantSpeakerSid'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'sid': sid,
      'name': name,
      'state': state.name,
      'localParticipant': localParticipant.toMap(),
      'remoteParticipants': remoteParticipants.map((e) => e.toMap()).toList(),
      'dominantSpeakerSid': dominantSpeakerSid,
    };
  }
}

/// Room connection options.
class TwilioConnectOptions {
  final bool enableAudio;
  final bool enableVideo;
  final bool enableDataTracks;
  final bool enableDominantSpeaker;
  final bool enableNetworkQuality;
  final String? audioCodecs;
  final String? videoCodecs;

  const TwilioConnectOptions({
    this.enableAudio = true,
    this.enableVideo = true,
    this.enableDataTracks = true,
    this.enableDominantSpeaker = true,
    this.enableNetworkQuality = true,
    this.audioCodecs,
    this.videoCodecs,
  });

  Map<String, dynamic> toMap() {
    return {
      'enableAudio': enableAudio,
      'enableVideo': enableVideo,
      'enableDataTracks': enableDataTracks,
      'enableDominantSpeaker': enableDominantSpeaker,
      'enableNetworkQuality': enableNetworkQuality,
      if (audioCodecs != null) 'audioCodecs': audioCodecs,
      if (videoCodecs != null) 'videoCodecs': videoCodecs,
    };
  }
}
