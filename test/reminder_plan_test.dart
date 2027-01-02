import 'package:flutter_test/flutter_test.dart';
import 'package:noor/services/adhan.dart';
import 'package:noor/services/prayer.dart';
import 'package:noor/services/reminders.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tzdata.initializeTimeZones();
    await PrayerPreferences.instance.init();
    await AdhanVoice.init();
  });

  test('تحديد المنطقة الزمنية لا يعتمد على نجاح قراءة اسم منطقة الهاتف داخل مصر', () {
    expect(PrayerPreferences.zoneForFix(31.0409, 31.3785, null), 'Africa/Cairo');
    expect(PrayerPreferences.zoneForFix(30.0444, 31.2357, 'GMT+02:00'), 'Africa/Cairo');
    expect(PrayerPreferences.zoneForFix(51.5, -0.12, 'Europe/London'), 'Europe/London');
    expect(PrayerPreferences.zoneForFix(51.5, -0.12, null), isNull);
  });

  test('جدولة جميع الصلوات القادمة بأوقات صحيحة وأصوات محلية ومعرفات ثابتة', () async {
    final p = PrayerPreferences.instance;
    await p.setPlace(PrayerPlace.cities[0]);
    await p.setAdhanVoice('madinah');
    final zone = tz.getLocation('Africa/Cairo');
    final now = tz.TZDateTime(zone, 2026, 12, 22, 0, 0);
    final plan = ReminderPlan.build(p, now, days: 6, deviceZone: zone, limit: 60);
    final prayers = plan.where((e) => e.prayer).toList();
    expect(prayers.length, 30);
    expect(plan.length, lessThanOrEqualTo(60));
    expect(plan.map((e) => e.id).toSet().length, plan.length);
    expect(plan.every((e) => e.at.isAfter(now)), isTrue);
    final first = prayers.first;
    expect(first.title, contains('الفجر'));
    expect(first.voice?.id, 'madinah_fajr');
    expect(first.at, p.times(now)['الفجر']);
    expect(prayers[1].voice?.id, 'madinah');
    expect(prayers.every((e) => e.voice!.installed), isTrue);

    final later = ReminderPlan.build(p, now.add(const Duration(hours: 1)),
        days: 6, deviceZone: zone, limit: 60);
    expect(later.first.id, first.id);
    expect(later.first.payload(true), first.payload(true));
    expect(ReminderPlan.owns(ReminderPlan.testId), isFalse);
  });

  test('أصوات الأذكار تتناوب بين الصباح والمساء والنوم', () {
    final turns = [
      for (var d = 25; d <= 26; d++)
        for (var turn = 0; turn < 3; turn++)
          ReminderPlan.dhikrSound(DateTime(2026, 12, d), turn),
    ];
    for (var i = 1; i < turns.length; i++) {
      expect(turns[i], isNot(turns[i - 1]));
    }
  });

  test('الأذان يظل قابلًا للجدولة عند تعذر منطقة الهاتف ولا تُعاد مواعيد ماضية', () async {
    final p = PrayerPreferences.instance;
    await p.setPlace(PrayerPlace.cities[0]);
    await p.setBool('reminderIqama', false);
    final zone = tz.getLocation('Africa/Cairo');
    final now = tz.TZDateTime(zone, 2026, 12, 22, 18);
    final plan = ReminderPlan.build(p, now, days: 2, deviceZone: null, limit: 60);
    expect(plan, isNotEmpty);
    expect(plan.every((e) => e.prayer && e.at.isAfter(now)), isTrue);
    expect(plan.every((e) => e.voice != null), isTrue);
    await p.setBool('reminderAdhan', false);
    final muted = ReminderPlan.build(p, now, days: 2, deviceZone: null, limit: 60);
    expect(muted.every((e) => e.voice == null), isTrue);
  });

  test('آية الصلاة على النبي خمس مرات في اليوم عند تفعيلها فقط', () async {
    final p = PrayerPreferences.instance;
    await p.setPlace(PrayerPlace.cities[0]);
    final zone = tz.getLocation('Africa/Cairo');
    final now = tz.TZDateTime(zone, 2026, 12, 22);
    int count() => ReminderPlan.build(p, now, days: 1, deviceZone: zone, limit: 60)
        .where((e) => ReminderPlan.salawatSounds.contains(e.sound))
        .length;
    expect(count(), 5);
    await p.setBool('reminderSalawatAyah', false);
    expect(count(), 0);
  });

  test('الإقامة بعد كل أذان بالمدة التي اختارها المستخدم', () async {
    final p = PrayerPreferences.instance;
    await p.setPlace(PrayerPlace.cities[0]);
    final zone = tz.getLocation('Africa/Cairo');
    final now = tz.TZDateTime(zone, 2026, 12, 22);
    await p.setInt('iqamaMinutes', 45);
    final plan =
        ReminderPlan.build(p, now, days: 1, deviceZone: zone, limit: 60);
    final iqama = plan.where((e) => e.title.startsWith('إقامة')).toList();
    expect(iqama.length, 5);
    expect(iqama.first.at,
        p.times(now)['الفجر']!.add(const Duration(minutes: 30)));
    expect(iqama.every((e) => ReminderPlan.owns(e.id)), isTrue);
    expect(plan.map((e) => e.id).toSet().length, plan.length);
  });
}
