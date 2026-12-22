import 'package:flutter_test/flutter_test.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:noor/data/mushaf.dart';
import 'package:noor/data/repository.dart';
import 'package:noor/screens/daily.dart';
import 'package:noor/screens/tafsir.dart';
import 'package:noor/services/audio.dart';
import 'package:noor/services/daily_store.dart';
import 'package:noor/services/prayer.dart';
import 'package:noor/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('مصحف المدينة والفهارس والتفسير كاملون', () async {
    final m = await MushafIndex.data;
    final quran = await Repository.quran;
    final tafsir = await TafsirRepository.data;
    expect(m.pages.length, 604);
    expect(m.juz.length, 30);
    expect(m.pageFor(1, 1), 1);
    expect(m.pageFor(2, 6), 3);
    expect(m.pageFor(2, 255), 42);
    expect(m.pageFor(114, 6), 604);
    expect(m.pageForJuz(30), 582);
    expect(tafsir.length, 114);
    for (var i = 0; i < quran.length; i++) {
      expect(tafsir[i].length, quran[i].verses.length);
      expect(tafsir[i].every((v) => v.text.trim().isNotEmpty), isTrue);
    }
    final actual = <(int, int)>[];
    for (var page = 1; page <= MushafIndex.pageCount; page++) {
      final sections = m.sectionsForPage(quran, page);
      expect(sections, isNotEmpty);
      for (final section in sections) {
        expect(section.last, greaterThanOrEqualTo(section.first));
        for (var verse = section.first; verse <= section.last; verse++) {
          actual.add((section.surah.id, verse));
          expect(m.pageFor(section.surah.id, verse), page);
        }
      }
    }
    expect(actual, [
      for (final surah in quran)
        for (var verse = 1; verse <= surah.verses.length; verse++)
          (surah.id, verse),
    ]);

  });

  test('القراء المطلوبون وتصنيف التسجيلات', () async {
    final list = await QuranAudio.fetchReciters();
    for (final name in [
      'الحصري',
      'البنا',
      'المنشاوي',
      'عبد الباسط',
      'محمد عبادة',
      'أحمد كاسب',
      'أحمد عبد الرازق نصر',
    ]) {
      expect(
        list.any(
          (r) => normalizeArabic(r.name).contains(normalizeArabic(name)),
        ),
        isTrue,
      );
    }
    for (final type in RecitationType.values) {
      expect(list.any((r) => r.type == type), isTrue);
    }
    expect(
      list.any(
        (r) => r.name.contains('الحصري') && r.type == RecitationType.muallim,
      ),
      isTrue,
    );
    expect(
      list.any(
        (r) => r.name.contains('المنشاوي') && r.type == RecitationType.muallim,
      ),
      isTrue,
    );
    expect(
      list.every((r) => r.surahs.every((s) => s >= 1 && s <= 114)),
      isTrue,
    );
  });

  test('حفظ الصفحة والورد والتسبيح وخطة الختمة', () async {
    SharedPreferences.setMockInitialValues({});
    await Settings.init();
    await DailyStore.instance.init();
    await Settings.saveMushafPage(42);
    expect(Settings.lastMushafPage, 42);
    await Settings.saveMushafBookmark(99);
    expect(Settings.mushafBookmark, 99);
    await DailyStore.instance.setGoal(10);
    await DailyStore.instance.markPage(41);
    await DailyStore.instance.markPage(41);
    expect(DailyStore.instance.pages.length, 1);
    await DailyStore.instance.startKhatma(30);
    expect(DailyStore.instance.goal, 21);
    await DailyStore.instance.markPage(1);
    expect(DailyStore.instance.khatmaPages, 1);
    await DailyStore.instance.setDhikr(true, true);
    expect(DailyStore.instance.morning, isTrue);
    await DailyStore.instance.countTasbeeh();
    expect(DailyStore.instance.tasbeeh, 1);
  });

  test('الموقع والقبلة وأوقات الصلاة وأيام منع صوم التطوع', () async {
    SharedPreferences.setMockInitialValues({});
    tzdata.initializeTimeZones();
    final prefs = PrayerPreferences.instance;
    await prefs.init();
    await prefs.setPlace(PrayerPlace.cities[1]);
    final times = prefs.times(DateTime(2026, 12, 22));
    expect(times.length, 5);
    expect(times['الفجر']!.hour, inInclusiveRange(4, 6));
    expect(times['الظهر']!.hour, inInclusiveRange(11, 13));
    expect(times['العشاء']!.isAfter(times['المغرب']!), isTrue);
    expect(QiblaScreen.bearing(30.0444, 31.2357), inInclusiveRange(130, 140));
    final h = HijriCalendar();
    expect(prefs.fastingReason(h.hijriToGregorian(1448, 10, 1)), isNull);
    expect(prefs.fastingReason(h.hijriToGregorian(1448, 12, 13)), isNull);
    expect(
      prefs.fastingReason(h.hijriToGregorian(1448, 12, 14)),
      contains('الأيام البيض'),
    );
  });

  test('المشايخ المطلوبون موجودون دون تكرار', () async {
    final sheikhs = await Repository.sheikhs;
    final names = sheikhs.map((s) => s.name).toSet();
    expect(
        names,
        containsAll([
          'أمجد سمير',
          'سمير مصطفى',
          'أحمد العربي',
          'أحمد عبد المنعم',
          'أحمد عامر',
          'محمد الغليظ',
          'أحمد جلال',
          'علاء حامد',
        ]));
    expect(names.length, sheikhs.length);
  });
}
