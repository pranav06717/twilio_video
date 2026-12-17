import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Widget that renders a local or remote Twilio Video Track via native Android/iOS PlatformViews or Web HtmlElementView.
class TwilioVideoView extends StatelessWidget {
  /// The SID of the video track to render.
  final String? trackSid;

  /// Whether this is a local camera/video track.
  final bool isLocal;

  /// Whether to mirror the video rendering (typically true for front camera).
  final bool mirror;

  /// Aspect ratio scaling: 'fit' or 'fill'.
  final String scaleType;

  const TwilioVideoView({
    super.key,
    this.trackSid,
    this.isLocal = false,
    this.mirror = false,
    this.scaleType = 'fill',
  });

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      final String viewType =
          isLocal
              ? 'twilio_video_view_local'
              : 'twilio_video_view_${trackSid ?? "unknown"}';

      Widget elementView = HtmlElementView(viewType: viewType);

      if (mirror) {
        elementView = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()..scaleByDouble(-1.0, 1.0, 1.0, 1.0),
          child: elementView,
        );
      }

      return elementView;
    }

    final Map<String, dynamic> creationParams = {
      'trackSid': trackSid,
      'isLocal': isLocal,
      'mirror': mirror,
      'scaleType': scaleType,
    };

    if (defaultTargetPlatform == TargetPlatform.android) {
      return PlatformViewLink(
        viewType: 'twilio_video/video_view',
        surfaceFactory: (context, controller) {
          return AndroidViewSurface(
            controller: controller as AndroidViewController,
            gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
            hitTestBehavior: PlatformViewHitTestBehavior.opaque,
          );
        },
        onCreatePlatformView: (params) {
          return PlatformViewsService.initExpensiveAndroidView(
              id: params.id,
              viewType: 'twilio_video/video_view',
              layoutDirection: TextDirection.ltr,
              creationParams: creationParams,
              creationParamsCodec: const StandardMessageCodec(),
              onFocus: () {
                params.onFocusChanged(true);
              },
            )
            ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
            ..create();
        },
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS) {
      return UiKitView(
        viewType: 'twilio_video/video_view',
        creationParams: creationParams,
        creationParamsCodec: const StandardMessageCodec(),
      );
    }

    return const Center(
      child: Text('Video view not supported on this platform'),
    );
  }
}
