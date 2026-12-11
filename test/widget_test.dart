import 'package:flutter_test/flutter_test.dart';
import 'package:running_app/main.dart';

void main() {
  testWidgets('RunningInfoApp renders 3 top-level menus', (WidgetTester tester) async {
    await tester.pumpWidget(const RunningInfoApp());
    expect(find.text('달리GO'), findsOneWidget);
    expect(find.text('나의 달리기'), findsOneWidget);
    expect(find.text('계산기'), findsWidgets);
    expect(find.text('대회정보'), findsOneWidget);
  });
}
