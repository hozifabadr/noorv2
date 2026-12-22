import 'package:adhan_dart/adhan_dart.dart';
import 'package:flutter/foundation.dart';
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

  Future<void> locate(String zone) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('فعّل خدمة الموقع على الهاتف');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError('لم يتم منح إذن الموقع. يمكنك اختيار المدينة يدويًا.');
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 25),
      ),
    );
    await setPlace(
      PrayerPlace('الموقع الحالي', pos.latitude, pos.longitude, zone),
    );
  }

  bool get enabled => _prefs.getBool('remindersEnabled') ?? false;
  bool get prayers => _prefs.getBool('reminderPrayers') ?? true;
  String get adhanVoiceId => _prefs.getString('adhanVoiceId') ?? 'madinah';
  Future<void> setAdhanVoice(String id) async {
    await _prefs.setString('adhanVoiceId', id);
    notifyListeners();
  }
  bool get adhan => _prefs.getBool('reminderAdhan') ?? true;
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
      date: DateTime(date.year, date.month, date.day),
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
