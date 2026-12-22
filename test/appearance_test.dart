import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noor/screens/appearance.dart';
import 'package:noor/services/settings.dart';
import 'package:noor/theme/noor_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('يحفظ المظهر وإضاءة المصحف بين جلسات التطبيق', () async {
    SharedPreferences.setMockInitialValues({});
    await Settings.init();
    expect(Settings.themeMode.value, ThemeMode.system);
    expect(Settings.nightMushaf.value, isTrue);

    await Settings.setThemeMode(ThemeMode.dark);
    await Settings.setNightMushaf(false);
    await Settings.init();

    expect(Settings.themeMode.value, ThemeMode.dark);
    expect(Settings.nightMushaf.value, isFalse);

    await Settings.setThemeMode(ThemeMode.light);
    await Settings.init();
    expect(Settings.themeMode.value, ThemeMode.light);
    await Settings.setThemeMode(ThemeMode.system);
  });

  testWidgets('اختيار المظهر يغيّر الألوان دون إعادة فتح التطبيق', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Settings.init();
    final light = NoorTheme.build(Brightness.light);
    final dark = NoorTheme.build(Brightness.dark);
    await tester.pumpWidget(ValueListenableBuilder<ThemeMode>(
      valueListenable: Settings.themeMode,
      builder: (_, mode, __) => MaterialApp(
        theme: light,
        darkTheme: dark,
        themeMode: mode,
        home: const Scaffold(body: AppearanceSettings()),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey(ThemeMode.dark)));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.text('المظهر'))).brightness, Brightness.dark);
    expect(Settings.themeMode.value, ThemeMode.dark);
    await tester.tap(find.byKey(const ValueKey(ThemeMode.light)));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.text('المظهر'))).brightness, Brightness.light);
    expect(Settings.themeMode.value, ThemeMode.light);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
