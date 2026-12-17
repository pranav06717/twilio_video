import 'package:flutter_test/flutter_test.dart';
import 'package:twilio_video_example/main.dart';

void main() {
  testWidgets('Verify Twilio Video Example Screen loads',
      (WidgetTester tester) async {
    await tester.pumpWidget(const TwilioVideoExampleApp());
    expect(find.text('Twilio Video Demo'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
  });
}
