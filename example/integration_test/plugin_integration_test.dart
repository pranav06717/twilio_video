import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:twilio_video/twilio_video.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('TwilioVideo requestPermissions integration test', (WidgetTester tester) async {
    final permissionsGranted = await TwilioVideo.requestPermissions();
    // Verify method executes without throwing unhandled exceptions
    expect(permissionsGranted, isA<bool>());
  });
}
