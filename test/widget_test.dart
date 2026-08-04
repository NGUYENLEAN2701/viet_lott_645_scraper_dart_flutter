import 'package:flutter_test/flutter_test.dart';
import 'package:viet_lott_645_scraper/main.dart';

void main() {
  testWidgets('App title smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const VietlottScraperApp());

    // Verify that the title text is rendered.
    expect(find.text('Vietlott Mega 6/45 Data Tool'), findsOneWidget);
  });
}
