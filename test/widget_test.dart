import 'package:flutter_test/flutter_test.dart';
import 'package:running_app/main.dart';

void main() {
  testWidgets('RunningInfoApp renders main shell', (WidgetTester tester) async {
    await tester.pumpWidget(const RunningInfoApp());
    expect(find.text('러닝정보'), findsOneWidget);
    expect(find.text('페이스 계산기'), findsOneWidget);
  });
}
