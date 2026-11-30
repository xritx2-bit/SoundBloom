import 'package:flutter_test/flutter_test.dart';
import 'package:soundbloom_mobile/main.dart';

void main() {
  testWidgets('SoundBloomMobileApp renders all 5 primary navigation tabs',
      (tester) async {
    await tester.pumpWidget(const SoundBloomMobileApp(inMemoryStorage: true));
    expect(find.text('SoundBloom'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Audio Studio'), findsOneWidget);
    expect(find.text('Themes'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    await tester.tap(find.text('Audio Studio'));
    await tester.pumpAndSettle();
    expect(find.text('Audio Studio'), findsWidgets);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Audio & Background Playback'), findsOneWidget);
  });
}
