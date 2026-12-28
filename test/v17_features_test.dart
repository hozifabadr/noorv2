import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noor/data/prayer_guide.dart';
import 'package:noor/data/repository.dart';
import 'package:noor/screens/adhkar.dart';
import 'package:noor/screens/ayah_actions.dart';
import 'package:noor/screens/tafsir.dart';
import 'package:noor/services/audio.dart';
import 'package:noor/services/adhan.dart';
import 'package:noor/services/ayah_reciters.dart';
import 'package:noor/services/reminders.dart';
import 'package:noor/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sample = Surah.fromJson({
    'id': 1,
    'name': 'الفاتحة',
    'type': 'meccan',
    'verses': [
      'بسم الله الرحمن الرحيم',
      'الحمد لله رب العالمين',
      'الرحمن الرحيم',
    ],
  });

  test('نطاق الآيات شامل ومرتب ولا يتجاوز حدود السورة', () {
    expect(QuranAudio.ayahRange(sample, 2, 3), [2, 3]);
    expect(QuranAudio.ayahRange(sample, 1, 1), [1]);
    expect(() => QuranAudio.ayahRange(sample, 0, 1), throwsArgumentError);
    expect(() => QuranAudio.ayahRange(sample, 3, 2), throwsArgumentError);
    expect(() => QuranAudio.ayahRange(sample, 1, 4), throwsArgumentError);
  });

  testWidgets('نطاق السماع يبدأ بالآية المختارة والقارئ المفضل', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await Settings.init();
    await Settings.setFavoriteAyahReciter(AyahReciter.byId('minshawy'));
    AyahPlaybackSelection? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showAyahPlaybackSelection(context, sample, 2);
              },
              child: const Text('سماع'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('سماع'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<int>>(
            find.byKey(const ValueKey('ayah-range-from')),
          )
          .value,
      2,
    );
    expect(
      tester
          .widget<DropdownButton<int>>(
            find.byKey(const ValueKey('ayah-range-to')),
          )
          .value,
      2,
    );
    expect(
      tester
          .widget<DropdownButton<AyahReciter>>(
            find.byKey(const ValueKey('ayah-range-reciter')),
          )
          .value!
          .id,
      'minshawy',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('ayah-range-play')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ayah-range-play')));
    await tester.pumpAndSettle();
    expect(result?.from, 2);
    expect(result?.to, 2);
    expect(result?.reciter.id, 'minshawy');
    expect(result?.saveFavorite, isFalse);
  });

  test('بحث الأذكار يتجاهل التشكيل وبعض أشكال الحروف', () {
    expect(
      matchesDhikr('سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', 'سبحان الله'),
      isTrue,
    );
    expect(matchesDhikr('أذكار الصباح', 'اذكار صباح'), isTrue);
    expect(matchesDhikr('الحمد لله', 'المساء'), isFalse);
  });

  test('تفسير الطبري يطابق فهرس الآيات كله', () async {
    final quran = await Repository.quran;
    var count = 0;
    for (final surah in quran) {
      final entries = await TabariRepository.surah(surah.id);
      expect(entries.length, surah.verses.length);
      for (var i = 0; i < entries.length; i++) {
        if (entries[i].trim().isNotEmpty) continue;
        expect(
          TabariRepository.groupedEntries.containsKey((surah.id, i + 1)),
          isTrue,
        );
        expect(
          (await TabariRepository.verse(surah.id, i + 1)).length,
          greaterThan(100),
        );
      }
      count += entries.length;
    }
    expect(count, 6236);
  });

  test('الصلوات الخاصة الثلاث تتضمن وصفًا ودعاءً ومراجع', () {
    expect(SpecialPrayers.all.map((p) => p.title), [
      'صلاة الاستسقاء',
      'صلاة الجنازة',
      'صلاة الاستخارة',
    ]);
    expect(
      SpecialPrayers.all.every(
        (p) =>
            p.steps.length >= 4 && p.duas.isNotEmpty && p.references.isNotEmpty,
      ),
      isTrue,
    );
  });

  test('بيانات الأذان الأصلي تتضمن المعرف والوقت والتسجيل والصلاة', () {
    final date = tz.TZDateTime.utc(2026, 12, 23, 12);
    final item = PlannedReminder(
      720000,
      'صلاة الظهر',
      'حي على الصلاة',
      date,
      prayer: true,
      voice: AdhanVoice.voices.first,
    );
    final args = item.nativeArgs();
    expect(args['id'], 720000);
    expect(args['at'], date.millisecondsSinceEpoch);
    expect(args['raw'], 'madinah_adhan');
    expect(args['payload'], item.payload(true));

    final dhikr = PlannedReminder(720005, 'أذكار الصباح', 'ورد الصباح', date,
        sound: 'dhikr_1');
    expect(dhikr.nativeArgs()['raw'], 'dhikr_1');
  });
}
