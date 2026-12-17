import 'dart:async';
import 'dart:developer' as developer;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

import 'src/events/events.dart';
import 'src/models/models.dart';
import 'twilio_video_platform_interface.dart';

/// A complete Web implementation of [TwilioVideoPlatform] using Twilio Video JS SDK 2.35.0.
class TwilioVideoWeb extends TwilioVideoPlatform {
  final StreamController<TwilioEvent> _eventController =
      StreamController<TwilioEvent>.broadcast();

  JSObject? _currentRoom;
  JSObject? _localAudioTrack;
  JSObject? _localVideoTrack;
  JSObject? _localDataTrack;

  final Map<String, web.HTMLVideoElement> _videoElements = {};
  final Set<String> _registeredViewTypes = {};

  bool _isFrontFacing = true;

  TwilioVideoWeb();

  static void registerWith(Registrar registrar) {
    TwilioVideoPlatform.instance = TwilioVideoWeb();
  }

  @override
  Stream<TwilioEvent> get events => _eventController.stream;

  @override
  Future<bool> requestPermissions() async {
    try {
      final mediaDevices = web.window.navigator.mediaDevices;
      final constraints = web.MediaStreamConstraints(
        audio: true.toJS,
        video: true.toJS,
      );
      final stream = await mediaDevices.getUserMedia(constraints).toDart;
      // Stop the temporary tracks after obtaining user permission
      final tracks = stream.getTracks().toDart;
      for (final t in tracks) {
        t.stop();
      }
      return true;
    } catch (e) {
      developer.log('TwilioVideoWeb: Permission request error: $e');
      return false;
    }
  }

  Future<void> _ensureSdkLoaded() async {
    if (globalContext.hasProperty('Twilio'.toJS).toDart) {
      return;
    }

    final completer = Completer<void>();
    final script =
        web.document.createElement('script') as web.HTMLScriptElement;
    script.src =
        'https://media.twiliocdn.com/sdk/js/video/releases/2.35.0/twilio-video.min.js';
    script.async = true;

    script.onload =
        (web.Event event) {
          completer.complete();
        }.toJS;

    script.onerror =
        (web.Event event) {
          completer.completeError('Failed to load Twilio Video JS SDK');
        }.toJS;

    web.document.head?.appendChild(script);
    await completer.future;
  }

  @override
  Future<RoomInfo> connect({
    required String token,
    required String roomName,
    TwilioConnectOptions? options,
  }) async {
    await _ensureSdkLoaded();

    final twilio = globalContext.getProperty('Twilio'.toJS) as JSObject?;
    final video = twilio?.getProperty('Video'.toJS) as JSObject?;

    if (video == null) {
      throw Exception('Twilio Video JS SDK is not available');
    }

    _eventController.add(RoomConnectingEvent(roomName: roomName));

    final enableAudio = options?.enableAudio ?? true;
    final enableVideo = options?.enableVideo ?? true;
    final enableData = options?.enableDataTracks ?? true;

    final connectOptions = JSObject();
    connectOptions.setProperty('name'.toJS, roomName.toJS);
    connectOptions.setProperty(
      'dominantSpeaker'.toJS,
      (options?.enableDominantSpeaker ?? true).toJS,
    );
    connectOptions.setProperty(
      'networkQuality'.toJS,
      (options?.enableNetworkQuality ?? true).toJS,
    );

    final tracksList = <JSObject>[];

    // Create Local Audio Track
    if (enableAudio) {
      try {
        final createAudioPromise =
            video.callMethod('createLocalAudioTrack'.toJS) as JSPromise;
        final audioTrack = await createAudioPromise.toDart as JSObject?;
        if (audioTrack != null) {
          _localAudioTrack = audioTrack;
          tracksList.add(audioTrack);
        }
      } catch (e) {
        developer.log('TwilioVideoWeb: Failed creating local audio track: $e');
      }
    }

    // Create Local Video Track
    if (enableVideo) {
      try {
        final createVideoPromise =
            video.callMethod('createLocalVideoTrack'.toJS) as JSPromise;
        final videoTrack = await createVideoPromise.toDart as JSObject?;
        if (videoTrack != null) {
          _localVideoTrack = videoTrack;
          tracksList.add(videoTrack);
          _setupVideoView('local', videoTrack);
        }
      } catch (e) {
        developer.log('TwilioVideoWeb: Failed creating local video track: $e');
      }
    }

    // Create Local Data Track
    if (enableData) {
      try {
        final localDataTrackClass =
            video.getProperty('LocalDataTrack'.toJS) as JSFunction?;
        if (localDataTrackClass != null) {
          final dataTrack =
              video.callMethod('LocalDataTrack'.toJS) as JSObject?;
          if (dataTrack != null) {
            _localDataTrack = dataTrack;
            tracksList.add(dataTrack);
          }
        }
      } catch (e) {
        developer.log('TwilioVideoWeb: Failed creating local data track: $e');
      }
    }

    if (tracksList.isNotEmpty) {
      connectOptions.setProperty('tracks'.toJS, tracksList.toJS);
    }

    try {
      final connectPromise =
          video.callMethod('connect'.toJS, token.toJS, connectOptions)
              as JSPromise;
      final room = await connectPromise.toDart as JSObject;
      _currentRoom = room;

      _attachRoomListeners(room);

      final roomInfo = _serializeRoom(room);
      _eventController.add(RoomConnectedEvent(roomInfo: roomInfo));
      return roomInfo;
    } catch (e) {
      _eventController.add(
        RoomConnectFailedEvent(code: -1, message: e.toString()),
      );
      rethrow;
    }
  }

  void _setupVideoView(String trackSid, JSObject videoTrack) {
    final viewType = 'twilio_video_view_$trackSid';

    web.HTMLVideoElement videoEl;
    if (_videoElements.containsKey(trackSid)) {
      videoEl = _videoElements[trackSid]!;
    } else {
      videoEl = web.document.createElement('video') as web.HTMLVideoElement;
      videoEl.autoplay = true;
      videoEl.playsInline = true;
      videoEl.style.width = '100%';
      videoEl.style.height = '100%';
      videoEl.style.objectFit = 'cover';
      if (trackSid == 'local') {
        videoEl.muted = true;
      }
      _videoElements[trackSid] = videoEl;
    }

    try {
      videoTrack.callMethod('attach'.toJS, videoEl);
    } catch (e) {
      developer.log(
        'TwilioVideoWeb: Error attaching track to video element: $e',
      );
    }

    if (!_registeredViewTypes.contains(viewType)) {
      _registeredViewTypes.add(viewType);
      ui_web.platformViewRegistry.registerViewFactory(
        viewType,
        (int viewId) => videoEl,
      );
    }
  }

  void _attachRoomListeners(JSObject room) {
    // Reconnecting
    room.callMethod(
      'on'.toJS,
      'reconnecting'.toJS,
      ((JSAny? error) {
        final sid = (room.getProperty('sid'.toJS) as JSString?)?.toDart ?? '';
        _eventController.add(RoomReconnectingEvent(roomSid: sid));
      }).toJS,
    );

    // Reconnected
    room.callMethod(
      'on'.toJS,
      'reconnected'.toJS,
      (() {
        _eventController.add(
          RoomReconnectedEvent(roomInfo: _serializeRoom(room)),
        );
      }).toJS,
    );

    // Disconnected
    room.callMethod(
      'on'.toJS,
      'disconnected'.toJS,
      ((JSObject? r, JSAny? error) {
        final sid = (room.getProperty('sid'.toJS) as JSString?)?.toDart ?? '';
        _cleanUpMedia();
        _eventController.add(RoomDisconnectedEvent(roomSid: sid));
      }).toJS,
    );

    // Dominant speaker changed
    room.callMethod(
      'on'.toJS,
      'dominantSpeakerChanged'.toJS,
      ((JSObject? participant) {
        final sid = (participant?.getProperty('sid'.toJS) as JSString?)?.toDart;
        _eventController.add(DominantSpeakerChangedEvent(participantSid: sid));
      }).toJS,
    );

    // Participant connected
    room.callMethod(
      'on'.toJS,
      'participantConnected'.toJS,
      ((JSObject participant) {
        _attachParticipantListeners(participant);
        _eventController.add(
          ParticipantConnectedEvent(
            participant: _serializeParticipant(participant, isLocal: false),
          ),
        );
      }).toJS,
    );

    // Participant disconnected
    room.callMethod(
      'on'.toJS,
      'participantDisconnected'.toJS,
      ((JSObject participant) {
        final sid =
            (participant.getProperty('sid'.toJS) as JSString?)?.toDart ?? '';
        final identity =
            (participant.getProperty('identity'.toJS) as JSString?)?.toDart ??
            '';
        _eventController.add(
          ParticipantDisconnectedEvent(participantSid: sid, identity: identity),
        );
      }).toJS,
    );

    // Register existing remote participants
    final participantsMap = room.getProperty('participants'.toJS) as JSObject?;
    if (participantsMap != null) {
      participantsMap.callMethod(
        'forEach'.toJS,
        ((JSObject participant) {
          _attachParticipantListeners(participant);
        }).toJS,
      );
    }
  }

  void _attachParticipantListeners(JSObject participant) {
    final partSid =
        (participant.getProperty('sid'.toJS) as JSString?)?.toDart ?? '';

    // Track Published
    participant.callMethod(
      'on'.toJS,
      'trackPublished'.toJS,
      ((JSObject publication) {
        final pubSid =
            (publication.getProperty('trackSid'.toJS) as JSString?)?.toDart ??
            '';
        final pubName =
            (publication.getProperty('trackName'.toJS) as JSString?)?.toDart ??
            '';
        final kind =
            (publication.getProperty('kind'.toJS) as JSString?)?.toDart ??
            'video';
        final isSub =
            (publication.getProperty('isSubscribed'.toJS) as JSBoolean?)
                ?.toDart ??
            false;

        _eventController.add(
          TrackPublishedEvent(
            participantSid: partSid,
            publication: TrackPublication(
              sid: pubSid,
              name: pubName,
              trackType: _parseTrackType(kind),
              isSubscribed: isSub,
            ),
          ),
        );
      }).toJS,
    );

    // Track Subscribed
    participant.callMethod(
      'on'.toJS,
      'trackSubscribed'.toJS,
      ((JSObject track, JSObject publication) {
        final pubSid =
            (publication.getProperty('trackSid'.toJS) as JSString?)?.toDart ??
            '';
        final pubName =
            (publication.getProperty('trackName'.toJS) as JSString?)?.toDart ??
            '';
        final kind =
            (track.getProperty('kind'.toJS) as JSString?)?.toDart ?? 'video';

        if (kind == 'video') {
          _setupVideoView(pubSid, track);
        } else if (kind == 'audio') {
          try {
            track.callMethod('attach'.toJS);
          } catch (e) {
            developer.log(
              'TwilioVideoWeb: Error attaching remote audio track: $e',
            );
          }
        } else if (kind == 'data') {
          track.callMethod(
            'on'.toJS,
            'message'.toJS,
            ((JSString data) {
              _eventController.add(
                DataTrackMessageEvent(
                  participantSid: partSid,
                  trackSid: pubSid,
                  message: data.toDart,
                ),
              );
            }).toJS,
          );
        }

        _eventController.add(
          TrackSubscribedEvent(
            participantSid: partSid,
            publication: TrackPublication(
              sid: pubSid,
              name: pubName,
              trackType: _parseTrackType(kind),
              isSubscribed: true,
            ),
          ),
        );
      }).toJS,
    );

    // Track Unsubscribed
    participant.callMethod(
      'on'.toJS,
      'trackUnsubscribed'.toJS,
      ((JSObject track, JSObject publication) {
        final pubSid =
            (publication.getProperty('trackSid'.toJS) as JSString?)?.toDart ??
            '';
        final kind =
            (track.getProperty('kind'.toJS) as JSString?)?.toDart ?? 'video';

        try {
          track.callMethod('detach'.toJS);
        } catch (e) {
          developer.log('TwilioVideoWeb: Error detaching track: $e');
        }

        _eventController.add(
          TrackUnsubscribedEvent(
            participantSid: partSid,
            trackSid: pubSid,
            trackType: kind,
          ),
        );
      }).toJS,
    );

    // Track Disabled / Enabled
    participant.callMethod(
      'on'.toJS,
      'trackDisabled'.toJS,
      ((JSObject publication) {
        final pubSid =
            (publication.getProperty('trackSid'.toJS) as JSString?)?.toDart ??
            '';
        _eventController.add(
          TrackDisabledEvent(participantSid: partSid, trackSid: pubSid),
        );
      }).toJS,
    );

    participant.callMethod(
      'on'.toJS,
      'trackEnabled'.toJS,
      ((JSObject publication) {
        final pubSid =
            (publication.getProperty('trackSid'.toJS) as JSString?)?.toDart ??
            '';
        _eventController.add(
          TrackEnabledEvent(participantSid: partSid, trackSid: pubSid),
        );
      }).toJS,
    );

    // Network quality
    participant.callMethod(
      'on'.toJS,
      'networkQualityLevelChanged'.toJS,
      ((JSNumber level) {
        _eventController.add(
          NetworkQualityChangedEvent(
            participantSid: partSid,
            level: NetworkQualityLevel.fromInt(level.toDartInt),
          ),
        );
      }).toJS,
    );

    // Check existing subscribed tracks
    final tracksMap = participant.getProperty('tracks'.toJS) as JSObject?;
    if (tracksMap != null) {
      tracksMap.callMethod(
        'forEach'.toJS,
        ((JSObject pub) {
          final track = pub.getProperty('track'.toJS) as JSObject?;
          final isSub =
              (pub.getProperty('isSubscribed'.toJS) as JSBoolean?)?.toDart ??
              false;
          if (isSub && track != null) {
            final pubSid =
                (pub.getProperty('trackSid'.toJS) as JSString?)?.toDart ?? '';
            final kind =
                (track.getProperty('kind'.toJS) as JSString?)?.toDart ??
                'video';
            if (kind == 'video') {
              _setupVideoView(pubSid, track);
            }
          }
        }).toJS,
      );
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      _currentRoom?.callMethod('disconnect'.toJS);
      _currentRoom = null;
      _cleanUpMedia();
    } catch (e) {
      developer.log('TwilioVideoWeb: Error disconnecting room: $e');
    }
  }

  @override
  Future<void> setAudioEnabled(bool enabled) async {
    if (_localAudioTrack != null) {
      final methodName = enabled ? 'enable' : 'disable';
      _localAudioTrack!.callMethod(methodName.toJS);
    }
  }

  @override
  Future<void> setVideoEnabled(bool enabled) async {
    if (_localVideoTrack != null) {
      final methodName = enabled ? 'enable' : 'disable';
      _localVideoTrack!.callMethod(methodName.toJS);
    }
  }

  @override
  Future<bool> switchCamera() async {
    if (_localVideoTrack == null) return false;
    _isFrontFacing = !_isFrontFacing;

    try {
      final constraints = JSObject();
      constraints.setProperty(
        'facingMode'.toJS,
        (_isFrontFacing ? 'user' : 'environment').toJS,
      );
      _localVideoTrack!.callMethod('restart'.toJS, constraints);

      _eventController.add(CameraSwitchedEvent(isFrontCamera: _isFrontFacing));
      return true;
    } catch (e) {
      developer.log('TwilioVideoWeb: Failed switching camera: $e');
      return false;
    }
  }

  @override
  Future<void> publishData(String message) async {
    if (_localDataTrack != null) {
      _localDataTrack!.callMethod('send'.toJS, message.toJS);
    }
  }

  @override
  Future<void> dispose() async {
    await disconnect();
  }

  void _cleanUpMedia() {
    try {
      _localAudioTrack?.callMethod('stop'.toJS);
      _localVideoTrack?.callMethod('stop'.toJS);
      _localAudioTrack = null;
      _localVideoTrack = null;
      _localDataTrack = null;

      for (final el in _videoElements.values) {
        el.srcObject = null;
        el.remove();
      }
      _videoElements.clear();
    } catch (e) {
      developer.log('TwilioVideoWeb: Error during cleanup: $e');
    }
  }

  RoomInfo _serializeRoom(JSObject room) {
    final sid = (room.getProperty('sid'.toJS) as JSString?)?.toDart ?? '';
    final name = (room.getProperty('name'.toJS) as JSString?)?.toDart ?? '';
    final stateStr =
        (room.getProperty('state'.toJS) as JSString?)?.toDart ?? 'connected';

    final localPart = room.getProperty('localParticipant'.toJS) as JSObject?;
    final localInfo =
        localPart != null
            ? _serializeParticipant(localPart, isLocal: true)
            : const ParticipantInfo(sid: '', identity: '', isLocal: true);

    final remoteList = <ParticipantInfo>[];
    final participantsMap = room.getProperty('participants'.toJS) as JSObject?;
    if (participantsMap != null) {
      participantsMap.callMethod(
        'forEach'.toJS,
        ((JSObject p) {
          remoteList.add(_serializeParticipant(p, isLocal: false));
        }).toJS,
      );
    }

    final dominant = room.getProperty('dominantSpeaker'.toJS) as JSObject?;
    final dominantSid =
        (dominant?.getProperty('sid'.toJS) as JSString?)?.toDart;

    TwilioRoomState parseState(String s) {
      switch (s.toLowerCase()) {
        case 'connected':
          return TwilioRoomState.connected;
        case 'reconnecting':
          return TwilioRoomState.reconnecting;
        case 'disconnected':
          return TwilioRoomState.disconnected;
        default:
          return TwilioRoomState.connecting;
      }
    }

    return RoomInfo(
      sid: sid,
      name: name,
      state: parseState(stateStr),
      localParticipant: localInfo,
      remoteParticipants: remoteList,
      dominantSpeakerSid: dominantSid,
    );
  }

  ParticipantInfo _serializeParticipant(
    JSObject participant, {
    required bool isLocal,
  }) {
    final sid =
        (participant.getProperty('sid'.toJS) as JSString?)?.toDart ?? '';
    final identity =
        (participant.getProperty('identity'.toJS) as JSString?)?.toDart ?? '';
    final qualityNum =
        participant.getProperty('networkQualityLevel'.toJS) as JSNumber?;
    final quality =
        qualityNum != null
            ? NetworkQualityLevel.fromInt(qualityNum.toDartInt)
            : NetworkQualityLevel.unknown;

    final audioPubs = <TrackPublication>[];
    final videoPubs = <TrackPublication>[];
    final dataPubs = <TrackPublication>[];

    final tracksMap = participant.getProperty('tracks'.toJS) as JSObject?;
    if (tracksMap != null) {
      tracksMap.callMethod(
        'forEach'.toJS,
        ((JSObject pub) {
          final trackSid =
              (pub.getProperty('trackSid'.toJS) as JSString?)?.toDart ?? '';
          final trackName =
              (pub.getProperty('trackName'.toJS) as JSString?)?.toDart ?? '';
          final kind =
              (pub.getProperty('kind'.toJS) as JSString?)?.toDart ?? '';
          final isSub =
              (pub.getProperty('isSubscribed'.toJS) as JSBoolean?)?.toDart ??
              isLocal;
          final isEnabled =
              (pub.getProperty('isTrackEnabled'.toJS) as JSBoolean?)?.toDart ??
              true;

          final publication = TrackPublication(
            sid: trackSid,
            name: trackName,
            trackType: _parseTrackType(kind),
            isSubscribed: isSub,
            isEnabled: isEnabled,
          );

          if (kind == 'audio') {
            audioPubs.add(publication);
          } else if (kind == 'video') {
            videoPubs.add(publication);
          } else if (kind == 'data') {
            dataPubs.add(publication);
          }
        }).toJS,
      );
    }

    return ParticipantInfo(
      sid: sid,
      identity: identity,
      isLocal: isLocal,
      networkQualityLevel: quality,
      audioTracks: audioPubs,
      videoTracks: videoPubs,
      dataTracks: dataPubs,
    );
  }

  TwilioTrackType _parseTrackType(String kind) {
    switch (kind.toLowerCase()) {
      case 'audio':
        return TwilioTrackType.audio;
      case 'data':
        return TwilioTrackType.data;
      default:
        return TwilioTrackType.video;
    }
  }
}
