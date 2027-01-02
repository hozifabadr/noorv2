import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class PrayerPlace {
  const PrayerPlace(this.name, this.lat, this.lon, this.zone);
  final String name;
  final double lat;
  final double lon;
  final String zone;

  static const cities = [
    PrayerPlace('المنصورة', 31.0409, 31.3785, 'Africa/Cairo'),
    PrayerPlace('القاهرة', 30.0444, 31.2357, 'Africa/Cairo'),
    PrayerPlace('الإسكندرية', 31.2001, 29.9187, 'Africa/Cairo'),
    PrayerPlace('بورسعيد', 31.2653, 32.3019, 'Africa/Cairo'),
    PrayerPlace('الزقازيق', 30.5877, 31.502, 'Africa/Cairo'),
    PrayerPlace('طنطا', 30.7865, 31.0004, 'Africa/Cairo'),
    PrayerPlace('أسيوط', 27.1809, 31.1837, 'Africa/Cairo'),
    PrayerPlace('أسوان', 24.0889, 32.8998, 'Africa/Cairo'),
    PrayerPlace('مكة المكرمة', 21.3891, 39.8579, 'Asia/Riyadh'),
    PrayerPlace('المدينة المنورة', 24.4686, 39.6142, 'Asia/Riyadh'),
    PrayerPlace('الرياض', 24.7136, 46.6753, 'Asia/Riyadh'),
    PrayerPlace('جدة', 21.4858, 39.1925, 'Asia/Riyadh'),
    PrayerPlace('دبي', 25.2048, 55.2708, 'Asia/Dubai'),
    PrayerPlace('الكويت', 29.3759, 47.9774, 'Asia/Kuwait'),
    PrayerPlace('الدوحة', 25.2854, 51.5310, 'Asia/Qatar'),
  ];
}

class PrayerPreferences extends ChangeNotifier {
  PrayerPreferences._();
  static final instance = PrayerPreferences._();
  late SharedPreferences _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  PrayerPlace? get place {
    final name = _prefs.getString('prayerPlace');
    final lat = _prefs.getDouble('prayerLat');
    final lon = _prefs.getDouble('prayerLon');
    final zone = _prefs.getString('prayerZone');
    if (name == null || lat == null || lon == null || zone == null) return null;
    return PrayerPlace(name, lat, lon, zone);
  }

  Future<void> setPlace(PrayerPlace p) async {
    await _prefs.setString('prayerPlace', p.name);
    await _prefs.setDouble('prayerLat', p.lat);
    await _prefs.setDouble('prayerLon', p.lon);
    await _prefs.setString('prayerZone', p.zone);
    notifyListeners();
  }

  /// GPS permission is independent of the notification/timezone plugin.
  /// A broken timezone lookup must not prevent obtaining the position.
  static tz.Location? namedZone(String? name) {
    if (name == null || name.trim().isEmpty) return null;
    final aliases = {'Egypt': 'Africa/Cairo', 'Etc/UTC': 'UTC', 'GMT': 'UTC'};
    try { return tz.getLocation(aliases[name.trim()] ?? name.trim()); }
    catch (_) { return null; }
  }

  static Future<tz.Location?> deviceZone() async {
    try {
      final name = await FlutterTimezone.getLocalTimezone()
          .timeout(const Duration(seconds: 5));
      return namedZone(name);
    } catch (_) {
      return null;
    }
  }

  // Conservative regional fallback, based only on a fix supplied by the phone.
  // Avoid guessing a timezone from longitude or a single fixed UTC offset.
  static String? zoneForFix(double lat, double lon, String? phoneZone) {
    final phone = namedZone(phoneZone);
    // Central Egyptian territory (away from international border areas).
    if (lat >= 22.2 && lat <= 31.6 && lon >= 25.4 && lon <= 34.4 &&
        !(lat > 30.7 && lon > 33.7)) {
      return 'Africa/Cairo';
    }
    return phone?.name;
  }

  static bool usableFix(Position p) =>
      p.latitude.isFinite && p.longitude.isFinite &&
      p.latitude.abs() <= 90 && p.longitude.abs() <= 180 &&
      p.accuracy.isFinite && p.accuracy >= 0 && p.accuracy <= 10000;

  Future<void> locate([String? zone]) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('فعّل GPS من إعدادات الموقع ثم حاول مرة أخرى.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw StateError('إذن الموقع مرفوض نهائيًا. افتح أذونات التطبيق واسمح بالموقع أثناء الاستخدام.');
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw StateError('اسمح للموقع أثناء استخدام التطبيق ثم اضغط تحديد تلقائي مرة أخرى.');
    }

    Position? fix;
    bool cached = false;
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 18),
        ),
      );
      if (usableFix(p)) fix = p;
    } catch (e) { debugPrint('Location provider: $e'); }

    // Some Android phones don't have a working Google fused provider.
    if (fix == null && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final p = await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            forceLocationManager: true,
            timeLimit: const Duration(seconds: 25),
          ),
        );
        if (usableFix(p)) fix = p;
      } catch (e) { debugPrint('Android GPS fallback: $e'); }
    }
    if (fix == null) {
      try {
        final p = await Geolocator.getLastKnownPosition()
            .timeout(const Duration(seconds: 5));
        if (p != null && usableFix(p) && p.accuracy <= 5000 &&
            DateTime.now().difference(p.timestamp).abs() <= const Duration(minutes: 15)) {
          fix = p;
          cached = true;
        }
      } catch (e) { debugPrint('Recent GPS fix: $e'); }
    }
    if (fix == null) {
      throw StateError('لم تصل إشارة موقع موثوقة. جرّب بجوار نافذة أو في مكان مفتوح، أو اختر مدينتك.');
    }

    final phone = await deviceZone();
    final validZone = zoneForFix(fix.latitude, fix.longitude, phone?.name ?? zone);
    if (validZone == null) {
      throw StateError('تم تحديد الإحداثيات، لكن المنطقة الزمنية غير معروفة. اضبط وقت الهاتف تلقائيًا أو اختر مدينتك.');
    }
    final old = place;
    if (old == null || old.zone != validZone) {
      await _prefs.setInt('prayerMethod', validZone == 'Africa/Cairo' ? 0 :
          validZone == 'Asia/Riyadh' ? 1 : 2);
    }
    await setPlace(PrayerPlace(cached ? 'الموقع الحالي (آخر إشارة حديثة)' : 'الموقع الحالي',
        fix.latitude, fix.longitude, validZone));
  }

  bool get enabled => _prefs.getBool('remindersEnabled') ?? true;
  bool get prayers => _prefs.getBool('reminderPrayers') ?? true;
  String get adhanVoiceId => _prefs.getString('adhanVoiceId') ?? 'madinah';
  Future<void> setAdhanVoice(String id) async {
    await _prefs.setString('adhanVoiceId', id);
    notifyListeners();
  }
  bool get adhan => _prefs.getBool('reminderAdhan') ?? true;
  bool get salawat => _prefs.getBool('reminderSalawat') ?? true;
  /// The recorded verse, five times a day. Separate from the interval reminder.
  bool get salawatAyah => _prefs.getBool('reminderSalawatAyah') ?? true;
  int get salawatMorningMinutes =>
      _prefs.getInt('salawatMorningMinutes') ?? 10 * 60;
  /// A clock time for one of the four later reminders, numbered 1 to 4;
  /// null means after its prayer.
  int? salawatTime(int turn) => _prefs.getInt('salawatTime$turn');
  Future<void> clearSalawatTime(int turn) async {
    await _prefs.remove('salawatTime$turn');
    notifyListeners();
  }

  static const maxSalawatAfter = 120;
  int get salawatAfterMinutes => (_prefs.getInt('salawatAfterMinutes') ?? 25)
      .clamp(1, maxSalawatAfter)
      .toInt();

  /// The iqama recording, some minutes after each adhan.
  bool get iqama => _prefs.getBool('reminderIqama') ?? true;
  static const maxIqamaMinutes = 30;
  int get iqamaMinutes => (_prefs.getInt('iqamaMinutes') ?? 5)
      .clamp(1, maxIqamaMinutes)
      .toInt();

  int get fridayMinutes => _prefs.getInt('fridayMinutes') ?? 9 * 60;

  /// The second reminder of an unread ward; null means at Asr.
  int? get wardAgainMinutes => _prefs.getInt('wardAgainMinutes');
  Future<void> clearWardAgain() async {
    await _prefs.remove('wardAgainMinutes');
    notifyListeners();
  }

  /// The reminder of the listening ward.
  bool get listen => _prefs.getBool('reminderListen') ?? true;
  int get listenMinutes => _prefs.getInt('listenMinutes') ?? 21 * 60;

  /// Whether the notification permission was asked for on the first start.
  bool get askedPermissions => _prefs.getBool('askedPermissions') ?? false;
  static const minSalawatMinutes = 5;
  static const maxSalawatMinutes = 24 * 60;
  int get salawatMinutes => (_prefs.getInt('salawatMinutes') ?? 60)
      .clamp(minSalawatMinutes, maxSalawatMinutes)
      .toInt();
  bool get adhkar => _prefs.getBool('reminderAdhkar') ?? true;
  bool get monThu => _prefs.getBool('reminderMonThu') ?? true;
  bool get whiteDays => _prefs.getBool('reminderWhiteDays') ?? true;
  bool get sleep => _prefs.getBool('reminderSleep') ?? true;
  bool get friday => _prefs.getBool('reminderFriday') ?? true;
  int get sleepMinutes => _prefs.getInt('sleepMinutes') ?? 22 * 60;
  bool get daily => _prefs.getBool('reminderDaily') ?? true;
  int get morningMinutes => _prefs.getInt('morningMinutes') ?? 7 * 60;
  int get eveningMinutes => _prefs.getInt('eveningMinutes') ?? 17 * 60;
  int get fastingMinutes => _prefs.getInt('fastingMinutes') ?? 20 * 60;
  int get dailyMinutes => _prefs.getInt('dailyMinutes') ?? 9 * 60;
  int get method => (_prefs.getInt('prayerMethod') ?? 0).clamp(0, 2).toInt();
  int get hijriAdjustment =>
      (_prefs.getInt('hijriAdjustment') ?? 0).clamp(-2, 2).toInt();

  Future<void> setBool(String key, bool value) async {
    await _prefs.setBool(key, value);
    notifyListeners();
  }

  Future<void> setInt(String key, int value) async {
    await _prefs.setInt(key, value);
    notifyListeners();
  }

  CalculationParameters get params => switch (method) {
    1 => CalculationMethodParameters.ummAlQura(),
    2 => CalculationMethodParameters.muslimWorldLeague(),
    _ => CalculationMethodParameters.egyptian(),
  };

  tz.Location? get prayerZone {
    final p = place;
    if (p == null) return null;
    try {
      return tz.getLocation(p.zone);
    } catch (_) {
      return null;
    }
  }

  Map<String, tz.TZDateTime> times(DateTime date) {
    final p = place;
    final zone = prayerZone;
    if (p == null || zone == null) return {};
    final result = PrayerTimes(
      date: DateTime.utc(date.year, date.month, date.day),
      coordinates: Coordinates(p.lat, p.lon),
      calculationParameters: params,
    );
    return {
      'الفجر': tz.TZDateTime.from(result.fajr, zone),
      'الظهر': tz.TZDateTime.from(result.dhuhr, zone),
      'العصر': tz.TZDateTime.from(result.asr, zone),
      'المغرب': tz.TZDateTime.from(result.maghrib, zone),
      'العشاء': tz.TZDateTime.from(result.isha, zone),
    };
  }

  HijriCalendar hijri(DateTime date) => HijriCalendar.fromDate(
    DateTime(date.year, date.month, date.day + hijriAdjustment),
  );

  String? fastingReason(DateTime date) {
    final h = hijri(date);
    // لا يُرسل تذكير بصيام التطوع في رمضان أو يومي العيد وأيام التشريق.
    if (h.hMonth == 9 ||
        (h.hMonth == 10 && h.hDay == 1) ||
        (h.hMonth == 12 && h.hDay >= 10 && h.hDay <= 13)) {
      return null;
    }
    final reasons = <String>[];
    if (whiteDays && h.hDay >= 13 && h.hDay <= 15) {
      reasons.add('الأيام البيض');
    }
    if (monThu && date.weekday == DateTime.monday) reasons.add('الاثنين');
    if (monThu && date.weekday == DateTime.thursday) reasons.add('الخميس');
    return reasons.isEmpty ? null : reasons.join(' و');
  }
}
