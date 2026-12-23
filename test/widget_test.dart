import 'package:briefline/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('BrieflineApp renders app shell', (tester) async {
    await tester.pumpWidget(const BrieflineApp());
    expect(find.text('Briefline'), findsOneWidget);
  });
}
