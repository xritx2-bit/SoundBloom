import 'package:flutter_test/flutter_test.dart';
import 'package:soundbloom_mobile/main.dart';

void main() {
  testWidgets('SoundBloomMobileApp renders all 5 primary navigation tabs with Soft Light default',
      (tester) async {
    await tester.pumpWidget(const SoundBloomMobileApp(inMemoryStorage: true));
    expect(find.text('SoundBloom'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Equalizer'), findsOneWidget);
    expect(find.text('Themes'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.text('Equalizer'));
    await tester.pumpAndSettle();
    expect(find.text('Equalizer'), findsWidgets);
    expect(find.text('Flat'), findsOneWidget);

    await tester.tap(find.text('Themes'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Theme Studio'), findsWidgets);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Soft Light'), findsOneWidget);
    expect(find.text('AMOLED'), findsOneWidget);
  });
}
