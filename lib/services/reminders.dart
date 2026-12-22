import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'prayer.dart';
import 'adhan.dart';

class Reminders extends ChangeNotifier {
  Reminders._();
  static final instance = Reminders._();
  final _plugin = FlutterLocalNotificationsPlugin();
  bool available = false;
  bool exact = false;
  String? zoneName;
  String? error;
  DateTime? scheduledUntil;
  Future<void> _queue = Future.value();

  Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      await updateZone();
      if (!Platform.isAndroid && !Platform.isIOS) return;
      if (Platform.isIOS) {
        final library = await getLibraryDirectory();
        final dir = Directory('${library.path}/Sounds');
        await dir.create(recursive: true);
        for (final name in [
          'madinah_fajr_alert.caf',
          ...AdhanVoice.installedVoices.map((v) => v.caf),
        ]) {
          final data = await rootBundle.load('assets/audio/$name');
          await File('${dir.path}/$name').writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
        }
      }
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      available = true;
    } catch (e) {
      error = 'تعذر إعداد التنبيهات. تحقق من إعدادات النظام.';
      debugPrint('Notifications init: $e');
    }
  }

  Future<void> updateZone() async {
    final name = await FlutterTimezone.getLocalTimezone();
    final zone = tz.getLocation(name);
    tz.setLocalLocation(zone);
    zoneName = name;
  }

  bool _mediaPermissionAsked = false;
  Future<void> requestMediaPermissionOnce() async {
    if (_mediaPermissionAsked || !Platform.isAndroid || !available) return;
    _mediaPermissionAsked = true;
    try {
      await _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Media notification permission: $e');
    }
  }

  Future<bool> requestPermissions() async {
    if (!available) return false;
    bool allowed = true;
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()!;
      allowed = await android.requestNotificationsPermission() ?? true;
      if (allowed) {
        await android.requestExactAlarmsPermission();
        exact = await android.canScheduleExactNotifications() ?? false;
      }
    } else if (Platform.isIOS) {
      allowed =
          await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()!
              .requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    notifyListeners();
    return allowed;
  }

  Future<void> refresh() {
    // Serialize requests when settings are changed or the app is resumed.
    _queue = _queue.catchError((Object _) {}).then((_) => _rebuild());
    return _queue;
  }

  static const _idStart = 710000;
  static const _idEnd = 711000;

  Future<void> _rebuild() async {
    if (!available) return;
    final pref = PrayerPreferences.instance;
    try {
      await updateZone();
      final pending = await _plugin.pendingNotificationRequests();
      for (final notification in pending) {
        if (notification.id >= _idStart && notification.id < _idEnd) {
          await _plugin.cancel(notification.id);
        }
      }
      scheduledUntil = null;
      if (!pref.enabled) {
        error = null;
        notifyListeners();
        return;
      }
      if (Platform.isAndroid) {
        exact =
            await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()!
                .canScheduleExactNotifications() ??
            false;
      }
      var id = _idStart;
      final days = Platform.isIOS ? 6 : 30;
      final now = tz.TZDateTime.now(tz.local);
      final prayerZone = pref.prayerZone;
      final pNow = prayerZone == null ? null : tz.TZDateTime.now(prayerZone);

      Future<void> schedule(
        String title,
        String body,
        tz.TZDateTime date, {
        bool prayer = false,
        bool fajr = false,
      }) async {
        if (Platform.isIOS && id - _idStart >= 60) return;
        if (!date.isAfter(tz.TZDateTime.now(date.location))) return;
        final sound = prayer && pref.adhan;
        final voice = fajr ? AdhanVoice.fajr : AdhanVoice.selected(pref.adhanVoiceId);
        final details = NotificationDetails(
          android: AndroidNotificationDetails(
            sound
                ? 'noor_adhan_${voice.id}_v2'
                : prayer
                ? 'noor_prayers'
                : 'noor_reminders',
            sound
                ? voice.name
                : prayer
                ? 'الصلاة'
                : 'تذكيرات نور',
            channelDescription: sound
                ? 'تنبيه وقت الصلاة بصوت الأذان'
                : 'تنبيهات العبادة اليومية',
            importance: Importance.high,
            priority: Priority.high,
            sound: sound
                ? RawResourceAndroidNotificationSound(
                    voice.rawName,
                  )
                : null,
            playSound: true,
            icon: 'ic_notification',
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
            sound: sound
                ? voice.caf
                : null,
          ),
        );
        await _plugin.zonedSchedule(
          id++,
          title,
          body,
          date,
          details,
          androidScheduleMode: exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          payload: prayer ? 'prayer' : 'daily',
        );
      }

      for (int day = 0; day < days; day++) {
        final localDate = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + day,
        );
        tz.TZDateTime at(int minutes) => tz.TZDateTime(
          tz.local,
          localDate.year,
          localDate.month,
          localDate.day,
          minutes ~/ 60,
          minutes % 60,
        );
        if (pref.prayers && pNow != null && prayerZone != null) {
          final date = tz.TZDateTime(
            prayerZone,
            pNow.year,
            pNow.month,
            pNow.day + day,
          );
          // Prayers are astronomical calculations, not the phone's UTC offset.
          final times = pref.times(date);
          for (final item in times.entries) {
            await schedule(
              'حان وقت صلاة ${item.key}',
              'حي على الصلاة',
              item.value,
              prayer: true,
              fajr: item.key == 'الفجر',
            );
          }
        }
        if (pref.adhkar) {
          await schedule(
            'أذكار الصباح',
            'حان وقت ورد أذكار الصباح',
            at(pref.morningMinutes),
          );
          await schedule(
            'أذكار المساء',
            'حان وقت ورد أذكار المساء',
            at(pref.eveningMinutes),
          );
        }
        if (pref.sleep) {
          await schedule('أذكار النوم', 'اختم يومك بذكر الله', at(pref.sleepMinutes));
        }
        if (pref.friday && localDate.weekday == DateTime.friday) {
          await schedule('تذكير الجمعة', 'قراءة سورة الكهف والإكثار من الصلاة على النبي ﷺ', at(9 * 60));
        }
        if (pref.daily) {
          await schedule(
            'وردك اليومي',
            'اقرأ آية اليوم وحديث اليوم وأكمل وردك',
            at(pref.dailyMinutes),
          );
        }
        final tomorrow = DateTime(
          localDate.year,
          localDate.month,
          localDate.day + 1,
        );
        final reason = pref.fastingReason(tomorrow);
        if (reason != null) {
          await schedule(
            'تذكير بالصيام',
            'غدًا صيام $reason لمن استطاع إن شاء الله',
            at(pref.fastingMinutes),
          );
        }
      }
      scheduledUntil = DateTime(now.year, now.month, now.day + days - 1);
      error = null;
    } catch (e) {
      error = 'لم تكتمل جدولة التنبيهات. راجع أذونات الهاتف والموقع ثم أعد الجدولة.';
      debugPrint('Reminder scheduling: $e');
    }
    notifyListeners();
  }
}
