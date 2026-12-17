import 'dart:async';
import 'package:flutter/material.dart';
import 'package:twilio_video/twilio_video.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TwilioVideoExampleApp());
}

class TwilioVideoExampleApp extends StatelessWidget {
  const TwilioVideoExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: TwilioVideoExampleScreen(),
    );
  }
}

class TwilioVideoExampleScreen extends StatefulWidget {
  const TwilioVideoExampleScreen({super.key});

  @override
  State<TwilioVideoExampleScreen> createState() =>
      _TwilioVideoExampleScreenState();
}

class _TwilioVideoExampleScreenState extends State<TwilioVideoExampleScreen> {
  final TextEditingController _tokenController = TextEditingController();
  final TextEditingController _roomNameController =
      TextEditingController(text: 'flutter-demo-room');
  final TextEditingController _messageController = TextEditingController();

  StreamSubscription<TwilioEvent>? _eventSubscription;

  TwilioRoomState _roomState = TwilioRoomState.disconnected;
  RoomInfo? _currentRoom;
  final List<ParticipantInfo> _remoteParticipants = [];
  final List<String> _logs = [];

  bool _isAudioEnabled = true;
  bool _isVideoEnabled = true;
  bool _isFrontCamera = true;

  @override
  void initState() {
    super.initState();
    _subscribeToEvents();
  }

  void _subscribeToEvents() {
    _eventSubscription = TwilioVideo.events.listen((event) {
      _addLog('Event: ${event.runtimeType}');

      if (event is RoomConnectingEvent) {
        setState(() => _roomState = TwilioRoomState.connecting);
      } else if (event is RoomConnectedEvent) {
        setState(() {
          _roomState = TwilioRoomState.connected;
          _currentRoom = event.roomInfo;
          _remoteParticipants.clear();
          _remoteParticipants.addAll(event.roomInfo.remoteParticipants);
        });
        _addLog('Connected to room: ${event.roomInfo.name}');
      } else if (event is RoomConnectFailedEvent) {
        setState(() => _roomState = TwilioRoomState.failed);
        _addLog('Connect failed: [${event.code}] ${event.message}');
      } else if (event is RoomReconnectingEvent) {
        setState(() => _roomState = TwilioRoomState.reconnecting);
        _addLog('Room reconnecting...');
      } else if (event is RoomReconnectedEvent) {
        setState(() {
          _roomState = TwilioRoomState.connected;
          _currentRoom = event.roomInfo;
        });
        _addLog('Room reconnected!');
      } else if (event is RoomDisconnectedEvent) {
        setState(() {
          _roomState = TwilioRoomState.disconnected;
          _currentRoom = null;
          _remoteParticipants.clear();
        });
        _addLog('Room disconnected');
      } else if (event is ParticipantConnectedEvent) {
        setState(() {
          _remoteParticipants
              .removeWhere((p) => p.sid == event.participant.sid);
          _remoteParticipants.add(event.participant);
        });
        _addLog('Participant joined: ${event.participant.identity}');
      } else if (event is ParticipantDisconnectedEvent) {
        setState(() {
          _remoteParticipants.removeWhere((p) => p.sid == event.participantSid);
        });
        _addLog('Participant left: ${event.identity}');
      } else if (event is TrackSubscribedEvent) {
        _addLog(
            'Track subscribed: ${event.publication.name} (${event.publication.trackType.name})');
        _updateParticipantTrack(event.participantSid, event.publication, true);
      } else if (event is TrackUnsubscribedEvent) {
        _addLog('Track unsubscribed: ${event.trackSid}');
        _removeParticipantTrack(event.participantSid, event.trackSid);
      } else if (event is DataTrackMessageEvent) {
        _addLog('Data from ${event.participantSid}: ${event.message}');
      } else if (event is CameraSwitchedEvent) {
        setState(() => _isFrontCamera = event.isFrontCamera);
        _addLog('Camera switched. Front camera: ${event.isFrontCamera}');
      }
    });
  }

  void _updateParticipantTrack(
      String participantSid, TrackPublication pub, bool subscribed) {
    setState(() {
      final index =
          _remoteParticipants.indexWhere((p) => p.sid == participantSid);
      if (index != -1) {
        final current = _remoteParticipants[index];
        final updatedVideos = List<TrackPublication>.from(current.videoTracks);
        if (pub.trackType == TwilioTrackType.video) {
          updatedVideos.removeWhere((t) => t.sid == pub.sid);
          updatedVideos.add(pub);
        }
        _remoteParticipants[index] = ParticipantInfo(
          sid: current.sid,
          identity: current.identity,
          isLocal: current.isLocal,
          networkQualityLevel: current.networkQualityLevel,
          audioTracks: current.audioTracks,
          videoTracks: updatedVideos,
          dataTracks: current.dataTracks,
        );
      }
    });
  }

  void _removeParticipantTrack(String participantSid, String trackSid) {
    setState(() {
      final index =
          _remoteParticipants.indexWhere((p) => p.sid == participantSid);
      if (index != -1) {
        final current = _remoteParticipants[index];
        final updatedVideos =
            current.videoTracks.where((t) => t.sid != trackSid).toList();
        _remoteParticipants[index] = ParticipantInfo(
          sid: current.sid,
          identity: current.identity,
          isLocal: current.isLocal,
          networkQualityLevel: current.networkQualityLevel,
          audioTracks: current.audioTracks,
          videoTracks: updatedVideos,
          dataTracks: current.dataTracks,
        );
      }
    });
  }

  void _addLog(String msg) {
    setState(() {
      _logs.insert(
          0, '${DateTime.now().toIso8601String().substring(11, 19)} - $msg');
      if (_logs.length > 50) _logs.removeLast();
    });
  }

  Future<void> _connect() async {
    final token = _tokenController.text.trim();
    final roomName = _roomNameController.text.trim();

    if (token.isEmpty || roomName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter Token and Room Name')),
      );
      return;
    }

    final granted = await TwilioVideo.requestPermissions();
    if (!granted) {
      _addLog('Permissions denied');
      return;
    }

    try {
      _addLog('Connecting to $roomName...');
      await TwilioVideo.connect(
        token: token,
        roomName: roomName,
        options: const TwilioConnectOptions(
          enableAudio: true,
          enableVideo: true,
          enableDataTracks: true,
          enableDominantSpeaker: true,
          enableNetworkQuality: true,
        ),
      );
    } catch (e) {
      _addLog('Connect error: $e');
    }
  }

  Future<void> _disconnect() async {
    await TwilioVideo.disconnect();
    _addLog('Disconnect requested');
  }

  Future<void> _toggleAudio() async {
    final next = !_isAudioEnabled;
    await TwilioVideo.setAudioEnabled(next);
    setState(() => _isAudioEnabled = next);
    _addLog('Audio ${next ? "Enabled" : "Muted"}');
  }

  Future<void> _toggleVideo() async {
    final next = !_isVideoEnabled;
    await TwilioVideo.setVideoEnabled(next);
    setState(() => _isVideoEnabled = next);
    _addLog('Video ${next ? "Enabled" : "Disabled"}');
  }

  Future<void> _switchCamera() async {
    final success = await TwilioVideo.switchCamera();
    _addLog('Switch camera: $success');
  }

  Future<void> _sendDataMessage() async {
    final msg = _messageController.text.trim();
    if (msg.isEmpty) return;
    await TwilioVideo.publishData(msg);
    _addLog('Sent message: $msg');
    _messageController.clear();
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    _tokenController.dispose();
    _roomNameController.dispose();
    _messageController.dispose();
    TwilioVideo.dispose();
    super.dispose();
  }

  Color _getStatusColor() {
    switch (_roomState) {
      case TwilioRoomState.connected:
        return Colors.green;
      case TwilioRoomState.connecting:
      case TwilioRoomState.reconnecting:
      case TwilioRoomState.reconnected:
        return Colors.orange;
      case TwilioRoomState.failed:
        return Colors.red;
      case TwilioRoomState.disconnected:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = _roomState == TwilioRoomState.connected;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Twilio Video Demo'),
        backgroundColor: Colors.indigo,
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _getStatusColor().withAlpha(50),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _getStatusColor()),
            ),
            child: Text(
              _roomState.name.toUpperCase(),
              style: TextStyle(
                  color: _getStatusColor(),
                  fontWeight: FontWeight.bold,
                  fontSize: 12),
            ),
          )
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_currentRoom != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Active Room: ${_currentRoom!.name} (${_currentRoom!.sid})',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, color: Colors.indigo),
                  ),
                ),

              // Connection input card
              Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      TextField(
                        controller: _tokenController,
                        decoration: const InputDecoration(
                          labelText: 'Twilio Access Token',
                          hintText: 'Paste JWT Token',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _roomNameController,
                        decoration: const InputDecoration(
                          labelText: 'Room Name',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: isConnected ? null : _connect,
                              icon: const Icon(Icons.call),
                              label: const Text('Connect'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: !isConnected ? null : _disconnect,
                              icon: const Icon(Icons.call_end),
                              label: const Text('Disconnect'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Media Controls Bar
              if (isConnected) ...[
                Card(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          icon:
                              Icon(_isAudioEnabled ? Icons.mic : Icons.mic_off),
                          color: _isAudioEnabled ? Colors.blue : Colors.red,
                          onPressed: _toggleAudio,
                          tooltip: 'Mute / Unmute',
                        ),
                        IconButton(
                          icon: Icon(_isVideoEnabled
                              ? Icons.videocam
                              : Icons.videocam_off),
                          color: _isVideoEnabled ? Colors.blue : Colors.red,
                          onPressed: _toggleVideo,
                          tooltip: 'Video On / Off',
                        ),
                        IconButton(
                          icon: Icon(_isFrontCamera
                              ? Icons.camera_front
                              : Icons.camera_rear),
                          color: Colors.blue,
                          onPressed: _switchCamera,
                          tooltip: 'Switch Camera',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Data Track Chat
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            decoration: const InputDecoration(
                              hintText: 'Send real-time data message...',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.send, color: Colors.indigo),
                          onPressed: _sendDataMessage,
                        )
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // Video Displays Section
              const Text('Video Feeds',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),

              // Local Camera View
              Container(
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(8),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    if (_isVideoEnabled)
                      const TwilioVideoView(
                        isLocal: true,
                        mirror: true,
                        scaleType: 'fill',
                      )
                    else
                      const Center(
                        child: Text(
                          'Local Camera Off',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        color: Colors.black54,
                        child: const Text('You (Local)',
                            style:
                                TextStyle(color: Colors.white, fontSize: 12)),
                      ),
                    )
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Remote Participants Video Grid
              if (_remoteParticipants.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('No remote participants connected'),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 1.2,
                  ),
                  itemCount: _remoteParticipants.length,
                  itemBuilder: (context, index) {
                    final participant = _remoteParticipants[index];
                    final videoTrack = participant.videoTracks.firstWhere(
                      (t) => t.isSubscribed,
                      orElse: () => const TrackPublication(
                        sid: '',
                        name: '',
                        trackType: TwilioTrackType.video,
                        isSubscribed: false,
                      ),
                    );

                    return Container(
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          if (videoTrack.isSubscribed &&
                              videoTrack.sid.isNotEmpty)
                            TwilioVideoView(
                              trackSid: videoTrack.sid,
                              mirror: false,
                              scaleType: 'fill',
                            )
                          else
                            Center(
                              child: Text(
                                '${participant.identity}\n(No Video)',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12),
                              ),
                            ),
                          Positioned(
                            bottom: 4,
                            left: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              color: Colors.black54,
                              child: Text(
                                participant.identity,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 11),
                              ),
                            ),
                          )
                        ],
                      ),
                    );
                  },
                ),

              const SizedBox(height: 16),
              // Event Logs Section
              const Text('Event Logs',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              Container(
                height: 150,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ListView.builder(
                  itemCount: _logs.length,
                  itemBuilder: (context, idx) {
                    return Text(
                      _logs[idx],
                      style: const TextStyle(
                          color: Colors.lightGreenAccent,
                          fontSize: 11,
                          fontFamily: 'monospace'),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
