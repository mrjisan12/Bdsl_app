import 'package:bdsl/app/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('BdSL Connect launches splash screen', (tester) async {
    await tester.pumpWidget(const BdslConnectApp());

    expect(find.text('BdSL Connect'), findsOneWidget);
    expect(find.text('Breaking Communication Barriers'), findsOneWidget);
  });
}
