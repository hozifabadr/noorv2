import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:noor/data/hadith_library.dart';
import 'package:noor/data/prayer_guide.dart';
import 'package:noor/data/repository.dart';
import 'package:noor/screens/ayah_actions.dart';
import 'package:noor/screens/prayer_guide.dart';
import 'package:noor/services/ayah_reciters.dart';
import 'package:noor/services/settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('يحفظ القارئ المفضل وصوت البداية', () async {
    SharedPreferences.setMockInitialValues({});
    await Settings.init();
    expect(Settings.favoriteAyahReciter.value.id, AyahReciter.defaultId);
    expect(Settings.startupDuaSound.value, isTrue);
    await Settings.setFavoriteAyahReciter(AyahReciter.byId('minshawy'));
    await Settings.setStartupDuaSound(false);
    await Settings.init();
    expect(Settings.favoriteAyahReciter.value.id, 'minshawy');
    expect(Settings.startupDuaSound.value, isFalse);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('favoriteAyahReciter', 'unknown');
    await Settings.init();
    expect(Settings.favoriteAyahReciter.value.id, AyahReciter.defaultId);
  });

  test('روابط كل الآيات تطابق أرقام السور والآيات', () async {
    final surahs = await Repository.quran;
    expect(AyahReciter.all.length, 9);
    for (final reciter in AyahReciter.all) {
      final urls = [
        for (final surah in surahs)
          for (var ayah = 1; ayah <= surah.verses.length; ayah++)
            reciter.urlFor(surah.id, ayah).toString(),
      ];
      expect(urls.toSet().length, 6236);
      expect(urls.first, endsWith('/001001.mp3'));
      expect(urls.last, endsWith('/114006.mp3'));
    }
    expect(AyahReciter.all.first.urlFor(2, 255).path, endsWith('/002255.mp3'));
  });

  testWidgets('الضغط على آية يفتح التفسير أو السماع', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Settings.init();
    final surah = Surah.fromJson({
      'id': 1,
      'name': 'الفاتحة',
      'type': 'meccan',
      'verses': ['بسم الله الرحمن الرحيم'],
    });
    AyahAction? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selected = await showAyahActions(context, surah, 1);
              },
              child: const Text('آية'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('آية'));
    await tester.pumpAndSettle();
    expect(find.text('عرض التفسير'), findsOneWidget);
    expect(find.text('سماع الآية'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ayah-action-listen')));
    await tester.pumpAndSettle();
    expect(selected, AyahAction.listen);
  });

  test('دليل الصلاة والسنن الرواتب وأعداد الفرائض', () {
    expect(PrayerGuide.pillars.length, 14);
    expect(PrayerGuide.conditions.length, 9);
    expect(PrayerGuide.obligations.length, 8);
    expect(PrayerGuide.prayers.map((p) => p.obligatory), [2, 4, 4, 3, 4]);
    expect(
      PrayerGuide.prayers.fold<int>(0, (n, p) => n + p.before + p.after),
      10,
    );
    expect(PrayerGuide.prayers.every((p) => p.hadiths.isNotEmpty), isTrue);
    expect(PrayerGuide.virtues.every((h) => h.source.isNotEmpty), isTrue);
  });

  testWidgets('تنقل دليل الصلاة إلى الصلوات الخمس', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PrayerGuideScreen()));
    await tester.tap(find.text('الصلوات الخمس'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('صلاة الفجر'));
    await tester.pumpAndSettle();
    expect(find.text('الراتبة قبل'), findsOneWidget);
  });

  test('الصحيحان: كل السجلات والأبواب والبحث', () async {
    for (final collection in HadithCollection.values) {
      final library = await HadithLibrary.load(collection);
      expect(library.records.length, collection.count);
      expect(library.records.map((h) => h.id).toSet().length, collection.count);
      expect(
        library.books.length,
        collection == HadithCollection.bukhari ? 97 : 56,
      );
      expect(library.records.every((h) => h.text.trim().isNotEmpty), isTrue);
      expect(library.search('الصلاة'), isNotEmpty);
      expect(library.search('٦٥٦'), isNotEmpty);
    }
    final bukhari = await HadithLibrary.load(HadithCollection.bukhari);
    expect(
      bukhari
          .search('إنما الأعمال بالنيات')
          .any((h) => h.numbers.contains('1')),
      isTrue,
    );
    expect(bukhari.search('١').first.numbers, contains('1'));
    expect(
      (await rootBundle.load('assets/audio/startup_dua.mp3')).lengthInBytes,
      greaterThan(30000),
    );
    expect(normalizeHadithSearch('الأَعْمَالُ ١٢٣'), 'الاعمال 123');
  });
}
