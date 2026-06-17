import 'package:flutter_test/flutter_test.dart';
import 'package:reel_app/app.dart';

void main() {
  testWidgets('shows splash screen', (tester) async {
    await tester.pumpWidget(const ReelApp());
    expect(find.text('ReelFlow'), findsOneWidget);
  });
}
