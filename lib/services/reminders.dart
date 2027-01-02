import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'prayer.dart';
import 'adhan.dart';
import 'daily_store.dart';
import 'downloads.dart';
import 'ward.dart';

// Android cancels the current notification in its native action receiver.
@pragma('vm:entry-point')
void reminderActionBackground(NotificationResponse response) {}

class PlannedReminder {
  const PlannedReminder(
    this.id,
    this.title,
    this.body,
    this.at, {
    this.prayer = false,
    this.voice,
    this.sound,
    this.file,
  });
  final int id;
  final String title, body;
  final tz.TZDateTime at;
  final bool prayer;
  final AdhanVoice? voice;

  /// A downloaded recording of [sound].
  final File? file;

  /// Recorded voice: `dhikr_jumuah` or one of
  /// [ReminderPlan.adhkarSounds] and [ReminderPlan.salawatSounds].
  final String? sound;

  Map<String, Object> nativeArgs() => {
    'id': id,
    'at': at.millisecondsSinceEpoch,
    'title': title,
    'body': body,
    // 'default': a prayer without the adhan, silent during a call.
    'raw': voice?.rawName ?? sound ?? 'default',
    if (voice?.file != null) 'file': voice!.file!.path,
    if (file != null) 'file': file!.path,
    'payload': payload(true),
  };

  String payload(bool exact) =>
      'noor5|${at.millisecondsSinceEpoch}|${voice?.id ?? "-"}|$exact|$body'
      '${sound == null ? "" : "|$sound"}';
}

class ReminderPlan {
  static const idStart = 720000;
  static const idEnd = 728000;
  static const testId = 729000;
  // The afternoon and resume reminders of the ward: two more per day.
  static const wardStart = idEnd;
  static const wardEnd = 729000;
  // The iqama after each prayer and the listening ward: eight more per day.
  static const extraStart = 730000;
  static const extraEnd = 734000;

  /// Slots 0 to 4 are the iqama of the prayers, 5 is the listening ward.
  static int extraId(DateTime date, int slot) =>
      extraStart + (idFor(date, 0) - idStart) ~/ 16 * 8 + slot;

  static const iqamaSound = 'dhikr_iqama';

  /// The iqama is downloaded once from the noor-audio repository. Until it
  /// arrives, its reminder has the phone's own notification sound.
  static final iqamaUrl = Uri.parse(
      'https://raw.githubusercontent.com/hozifabadr/noor-audio/main/eqamah-al-salah.mp3');
  static File? get iqamaFile => QuranDownloads.instance.localFile(iqamaUrl);

  static int wardId(DateTime date, int slot) =>
      wardStart + (idFor(date, 0) - idStart) ~/ 16 * 2 + slot;

  static int idFor(DateTime date, int slot) =>
      idStart +
      (DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
              Duration.millisecondsPerDay %
              500) *
          16 +
      slot;

  /// The recordings of the adhkar reminders, which take turns. A new one is
  /// added here, in configure_platforms.dart and in AdhanScheduler.java.
  static const adhkarSounds = ['dhikr_1', 'dhikr_2', 'dhikr_3'];

  /// Turns are morning, evening and sleep: three different voices in a day,
  /// moving one place the next. Rescheduling does not change the result.
  static String dhikrSound(DateTime date, int turn) {
    final day = DateTime.utc(date.year, date.month, date.day)
            .millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return adhkarSounds[(day + turn) % adhkarSounds.length];
  }

  /// The Quran ward has a recording of its own; a reminder that only names
  /// the adhkar of the ward keeps the adhkar voices.
  static String wardSound(String body, DateTime date, int turn) =>
      body.startsWith(quranWardText) ? 'dhikr_ward' : dhikrSound(date, turn);

  /// The recordings of the five daily salawat, which take turns. A new one is
  /// added here, in configure_platforms.dart and in AdhanScheduler.java.
  static const salawatSounds = ['dhikr_salawat', 'dhikr_salawat_2'];

  static String salawatSound(DateTime date, int turn) {
    final day = DateTime.utc(date.year, date.month, date.day)
            .millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return salawatSounds[(day * 5 + turn) % salawatSounds.length];
  }

  static bool owns(int id) =>
      (id >= idStart && id < wardEnd) ||
      (id >= extraStart && id < extraEnd) ||
      (id >= 710000 && id < 711000);

  /// Each prayer has a stable ID based on its calendar date and slot.
  /// Keep prayers first when iOS's 64 pending-notification limit is relevant.
  static List<PlannedReminder> build(
    PrayerPreferences pref,
    DateTime instant, {
    required int days,
    required tz.Location? deviceZone,
    required int limit,
    WardStatus? ward,
  }) {
    final prayers = <PlannedReminder>[];
    final other = <PlannedReminder>[];
    final prayerZone = pref.prayerZone;
    if (pref.prayers && prayerZone != null) {
      final now = tz.TZDateTime.from(instant, prayerZone);
      for (var d = 0; d < days; d++) {
        final day = tz.TZDateTime(prayerZone, now.year, now.month, now.day + d);
        var slot = 0;
        for (final item in pref.times(day).entries) {
          final index = slot;
          final id = idFor(day, slot++);
          // Planned even once the adhan has sounded and the iqama has not.
          final iqama =
              item.value.add(Duration(minutes: pref.iqamaMinutes));
          if (pref.iqama && iqama.isAfter(instant)) {
            other.add(PlannedReminder(
                extraId(day, index),
                'إقامة صلاة ${item.key}',
                'حان وقت إقامة الصلاة',
                iqama,
                sound: iqamaFile == null ? null : iqamaSound,
                file: iqamaFile));
          }
          if (!item.value.isAfter(instant)) continue;
          prayers.add(
            PlannedReminder(
              id,
              'حان وقت صلاة ${item.key}',
              'حي على الصلاة',
              item.value,
              prayer: true,
              voice: pref.adhan
                  ? (item.key == 'الفجر'
                        ? AdhanVoice.fajr
                        : AdhanVoice.selected(pref.adhanVoiceId))
                  : null,
            ),
          );
        }
      }
    }
    if (deviceZone != null) {
      final now = tz.TZDateTime.from(instant, deviceZone);
      for (var d = 0; d < days; d++) {
        final day = tz.TZDateTime(deviceZone, now.year, now.month, now.day + d);
        void add(int slot, int minutes, String title, String body,
            {String? sound}) {
          final time = tz.TZDateTime(
            deviceZone,
            day.year,
            day.month,
            day.day,
            minutes ~/ 60,
            minutes % 60,
          );
          if (time.isAfter(instant)) {
            other.add(PlannedReminder(
                idFor(day, slot), title, body, time, sound: sound));
          }
        }

        if (pref.adhkar) {
          add(
            5,
            pref.morningMinutes,
            'أذكار الصباح',
            'حان وقت ورد أذكار الصباح',
            sound: dhikrSound(day, 0),
          );
          add(
            6,
            pref.eveningMinutes,
            'أذكار المساء',
            'حان وقت ورد أذكار المساء',
            sound: dhikrSound(day, 1),
          );
        }
        if (pref.sleep)
          add(7, pref.sleepMinutes, 'أذكار النوم', 'اختم يومك بذكر الله',
              sound: dhikrSound(day, 2));
        if (pref.friday && day.weekday == DateTime.friday) {
          add(
            8,
            pref.fridayMinutes,
            'تذكير الجمعة',
            'قراءة سورة الكهف والإكثار من الصلاة على النبي ﷺ',
            sound: 'dhikr_jumuah',
          );
        }
        if (pref.daily && ward == null)
          add(
            9,
            pref.dailyMinutes,
            'وردك اليومي',
            'اقرأ آية اليوم وحديث اليوم وأكمل وردك',
            sound: dhikrSound(day, 0),
          );
        if (pref.daily && ward != null) {
          final isToday = day.year == ward.date.year &&
              day.month == ward.date.month &&
              day.day == ward.date.day;
          final morning = isToday ? ward.todayText : ward.fullText;
          if (morning != null) {
            add(9, pref.dailyMinutes, 'وردك اليومي', morning,
                sound: wardSound(morning, day, 0));
          }
          // Again at Asr (4 pm without a location) if it is still unread.
          final first = tz.TZDateTime(deviceZone, day.year, day.month, day.day,
              pref.dailyMinutes ~/ 60, pref.dailyMinutes % 60);
          final chosen = pref.wardAgainMinutes;
          final asr = chosen != null
              ? tz.TZDateTime(deviceZone, day.year, day.month, day.day,
                  chosen ~/ 60, chosen % 60)
              : pref.times(day)['العصر'] ??
                  tz.TZDateTime(deviceZone, day.year, day.month, day.day, 16);
          final afternoon =
              isToday ? ward.afternoonText : ward.afternoonFullText;
          if (afternoon != null &&
              asr.isAfter(instant) &&
              asr.isAfter(first)) {
            other.add(PlannedReminder(
                wardId(day, 0), 'لم تكمل وردك بعد', afternoon, asr,
                sound: wardSound(afternoon, day, 1)));
          }
          final resume = ward.resumeAt;
          if (isToday && ward.resumeText != null && resume != null) {
            final at = tz.TZDateTime.from(resume, deviceZone);
            if (at.isAfter(instant) && at.day == day.day && at.hour < 23) {
              other.add(PlannedReminder(
                  wardId(day, 1), 'أكمل وردك', ward.resumeText!, at,
                  sound: wardSound(ward.resumeText!, day, 1)));
            }
          }
        }
        if (pref.listen) {
          final isToday = ward != null &&
              day.year == ward.date.year &&
              day.month == ward.date.month &&
              day.day == ward.date.day;
          // Nothing to remind about once today's listening is complete.
          final text = ward == null
              ? 'استمع إلى وردك من القرآن'
              : isToday
                  ? ward.listenText
                  : ward.listenFullText;
          final at = tz.TZDateTime(deviceZone, day.year, day.month, day.day,
              pref.listenMinutes ~/ 60, pref.listenMinutes % 60);
          if (text != null && at.isAfter(instant)) {
            other.add(PlannedReminder(
                extraId(day, 5), 'ورد السماع', text, at,
                sound: dhikrSound(day, 1)));
          }
        }
        if (pref.salawatAyah) {
          const title = 'الصلاة على النبي ﷺ';
          const body = 'صلِّ على محمد ﷺ';
          add(11, pref.salawatMorningMinutes, title, body,
              sound: salawatSound(day, 0));
          // After the four prayers; needs the prayer location.
          final times = pref.times(day);
          var slot = 12;
          for (final name in ['الظهر', 'العصر', 'المغرب', 'العشاء']) {
            final turn = slot - 11;
            final id = idFor(day, slot++);
            // A clock time chosen for this one replaces "after the prayer".
            final chosen = pref.salawatTime(turn);
            final time = chosen != null
                ? tz.TZDateTime(deviceZone, day.year, day.month, day.day,
                    chosen ~/ 60, chosen % 60)
                : times[name]
                    ?.add(Duration(minutes: pref.salawatAfterMinutes));
            if (time != null && time.isAfter(instant)) {
              other.add(PlannedReminder(id, title, body, time,
                  sound: salawatSound(day, turn)));
            }
          }
        }
        final tomorrow = DateTime(day.year, day.month, day.day + 1);
        final reason = pref.fastingReason(tomorrow);
        if (reason != null)
          add(
            10,
            pref.fastingMinutes,
            'تذكير بالصيام',
            'غدًا صيام $reason لمن استطاع إن شاء الله',
            sound: dhikrSound(day, 2),
          );
      }
    }
    prayers.sort((a, b) => a.at.compareTo(b.at));
    other.sort((a, b) => a.at.compareTo(b.at));
    return [...prayers, ...other].take(limit).toList();
  }
}

class Reminders extends ChangeNotifier {
  Reminders._();
  static final instance = Reminders._();
  final _plugin = FlutterLocalNotificationsPlugin();
  static const _native = MethodChannel('com.sadaqa.noor/adhan');
  bool _nativeAvailable = false;

  Future<bool> isNativeAdhanPlaying() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _native.invokeMethod<bool>('isPlaying') == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<int, String>> _syncNative(
    List<PlannedReminder> plan, {
    required bool force,
  }) async {
    final rows =
        await _native.invokeListMethod<dynamic>('sync', {
          'plan': plan.map((item) => item.nativeArgs()).toList(),
          'force': force,
        }) ??
        const [];
    return {
      for (final row in rows.cast<Map<dynamic, dynamic>>())
        row['id'] as int: row['payload'] as String,
    };
  }

  bool available = false;
  bool exact = false;
  bool notificationsAllowed = false;
  bool soundAllowed = true;
  String? zoneName;
  String? error;
  DateTime? scheduledUntil;
  PlannedReminder? nextPrayer;
  int pendingPrayers = 0;
  Future<void> _queue = Future.value();
  bool _registeredOnce = false;
  final Set<String> _createdChannels = {};

  static const _salawatMp3 = 'assets/audio/salawat.mp3';
  static const _salawatCaf = 'assets/audio/salawat.caf';

  Future<bool> _hasAsset(String path) async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    return manifest.listAssets().contains(path);
  }

  Future<void> init() async {
    tzdata.initializeTimeZones();
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      // A device timezone lookup failure must not abort plugin initialization.
      await updateZone();
      if (Platform.isIOS) {
        final library = await getLibraryDirectory();
        final dir = Directory('${library.path}/Sounds');
        await dir.create(recursive: true);
        for (final name in [
          if (await _hasAsset(_salawatCaf)) 'salawat.caf',
          for (final sound in ReminderPlan.adhkarSounds) '$sound.caf',
          'dhikr_jumuah.caf',
          'dhikr_ward.caf',
          for (final sound in ReminderPlan.salawatSounds) '$sound.caf',
          'madinah_fajr_alert.caf',
          for (final v in AdhanVoice.installedVoices)
            if (v.bundled) v.caf,
        ]) {
          final data = await rootBundle.load('assets/audio/$name');
          await File('${dir.path}/$name').writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
        }
      }
      final initialized = await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveBackgroundNotificationResponse: reminderActionBackground,
      );
      available = initialized != false;
      await _checkPermissions();
    } catch (e) {
      error = 'تعذر إعداد التنبيهات. تحقق من إعدادات النظام.';
      debugPrint('Notifications init: $e');
    }
  }

  Future<tz.Location?> updateZone() async {
    final phone = await PrayerPreferences.deviceZone();
    // The user's chosen prayer location is a safe fallback if the device
    // cannot provide an IANA ID. Prayer times themselves use that location.
    final zone = phone ?? PrayerPreferences.instance.prayerZone;
    zoneName = zone?.name;
    if (zone != null) tz.setLocalLocation(zone);
    return zone;
  }

  Future<void> _checkPermissions() async {
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()!;
      notificationsAllowed = await android.areNotificationsEnabled() ?? false;
      exact = await android.canScheduleExactNotifications() ?? false;
      soundAllowed = true;
      // The foreground playback channel is intentionally silent. Its
      // notification must remain enabled so the user can always stop playback.
      try {
        final enabled = await _native.invokeMethod<bool>('channelEnabled');
        _nativeAvailable = true;
        if (exact) soundAllowed = enabled == true;
      } on MissingPluginException {
        _nativeAvailable = false;
      } catch (e) {
        debugPrint('Native channel status: $e');
      }
      if (!exact || !_nativeAvailable) {
        try {
          final channels = await android.getNotificationChannels() ?? [];
          final selected = _builtIn(AdhanVoice.selected(
            PrayerPreferences.instance.adhanVoiceId,
          ))!;
          final ids = {
            'noor_adhan_${selected.id}_v3',
            'noor_adhan_${AdhanVoice.fajr.id}_v3',
          };
          soundAllowed = !channels.any(
            (channel) =>
                ids.contains(channel.id) &&
                (!channel.playSound || channel.importance == Importance.none),
          );
        } catch (e) {
          debugPrint('Notification channel status: $e');
        }
      }
    } else if (Platform.isIOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()!;
      final status = await ios.checkPermissions();
      notificationsAllowed = status?.isEnabled ?? false;
      soundAllowed = status?.isSoundEnabled ?? false;
      // iOS does not need Android's exact alarm permission.
      exact = true;
    }
  }

  bool _mediaPermissionAsked = false;
  Future<void> requestMediaPermissionOnce() async {
    if (_mediaPermissionAsked || !Platform.isAndroid || !available) return;
    _mediaPermissionAsked = true;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Media notification permission: $e');
    }
  }

  Future<bool> requestPermissions() async {
    if (!available) return false;
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()!;
      if (await android.areNotificationsEnabled() != true) {
        await android.requestNotificationsPermission();
      }
      if (await android.areNotificationsEnabled() == true &&
          await android.canScheduleExactNotifications() != true) {
        await android.requestExactAlarmsPermission();
      }
    } else if (Platform.isIOS) {
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()!
          .requestPermissions(alert: true, badge: true, sound: true);
    }
    await _checkPermissions();
    notifyListeners();
    return notificationsAllowed;
  }

  Future<void> refresh({bool force = false}) {
    _queue = _queue
        .catchError((Object _) {})
        .then((_) => _rebuild(force: force));
    return _queue;
  }

  /// A notification of the plugin can only sound a recording inside the app:
  /// a downloaded adhan is heard from the native player, and here as Madinah.
  static AdhanVoice? _builtIn(AdhanVoice? voice) =>
      voice == null || voice.bundled ? voice : AdhanVoice.voices.first;

  NotificationDetails _details(PlannedReminder item) {
    final voice = _builtIn(item.voice);
    // The iqama recording is not inside the app, so only the native player
    // can sound it.
    final dhikr = item.sound == ReminderPlan.iqamaSound ? null : item.sound;
    if (dhikr != null) {
      // Android fixes the sound per channel, so each recording has its own.
      return NotificationDetails(
        android: AndroidNotificationDetails(
          'noor_${dhikr}_v1',
          ReminderPlan.salawatSounds.contains(dhikr)
              ? 'الصلاة على النبي (${ReminderPlan.salawatSounds.indexOf(dhikr) + 1})'
              : dhikr == 'dhikr_ward'
              ? 'ورد القرآن'
              : dhikr == 'dhikr_jumuah'
              ? 'تذكير الجمعة'
              : 'التذكيرات (الصوت ${ReminderPlan.adhkarSounds.indexOf(dhikr) + 1})',
          channelDescription: 'الأذكار والورد والجمعة والصيام بالصوت',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(dhikr),
          icon: 'ic_notification',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          sound: '$dhikr.caf',
        ),
      );
    }
    return NotificationDetails(
      android: AndroidNotificationDetails(
        voice != null
            ? 'noor_adhan_${voice.id}_v3'
            : item.prayer
            ? 'noor_prayers'
            : 'noor_reminders',
        voice?.name ?? (item.prayer ? 'الصلاة' : 'تذكيرات نور'),
        channelDescription: voice != null
            ? 'أذان الصلاة بصوت المؤذن المحدد'
            : 'تنبيهات العبادة اليومية',
        importance: Importance.high,
        priority: Priority.high,
        sound: voice == null
            ? null
            : RawResourceAndroidNotificationSound(voice.rawName),
        audioAttributesUsage: voice == null
            ? AudioAttributesUsage.notification
            : AudioAttributesUsage.alarm,
        playSound: true,
        icon: 'ic_notification',
        actions: voice == null
            ? null
            : const [
                AndroidNotificationAction(
                  'stop_adhan',
                  'إيقاف الأذان',
                  cancelNotification: true,
                  showsUserInterface: false,
                ),
              ],
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        sound: voice?.caf,
      ),
    );
  }

  Future<void> _schedule(PlannedReminder item) async {
    final voice = _builtIn(item.voice);
    if (Platform.isAndroid &&
        voice != null &&
        !_createdChannels.contains(voice.id)) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()!;
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          'noor_adhan_${voice.id}_v3',
          voice.name,
          description: 'أذان الصلاة بصوت المؤذن المحدد',
          importance: Importance.high,
          playSound: true,
          sound: RawResourceAndroidNotificationSound(voice.rawName),
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
      );
      _createdChannels.add(voice.id);
    }
    await _plugin.zonedSchedule(
      item.id,
      item.title,
      item.body,
      item.at,
      _details(item),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: item.payload(exact),
    );
  }

  Future<void> testAdhan() async {
    if (!available) throw StateError('خدمة التنبيهات غير متاحة.');
    if (!await requestPermissions()) {
      throw StateError('امنح إذن الإشعارات من إعدادات الهاتف.');
    }
    if (!exact && Platform.isAndroid) {
      throw StateError(
        'امنح إذن المنبهات والتذكيرات الدقيقة أولًا ثم اضغط اختبار الأذان.',
      );
    }
    if (!soundAllowed)
      throw StateError('فعّل أصوات الإشعارات للتطبيق من إعدادات الهاتف.');
    final voice = AdhanVoice.selected(PrayerPreferences.instance.adhanVoiceId);
    if (!voice.installed) throw StateError('ملف صوت الأذان غير موجود.');
    final at = tz.TZDateTime.now(tz.UTC).add(const Duration(seconds: 15));
    await _plugin.cancel(ReminderPlan.testId);
    final item = PlannedReminder(
      ReminderPlan.testId,
      'اختبار أذان نور',
      'تنبيه تجريبي وليس موعد صلاة',
      at,
      prayer: true,
      voice: voice,
    );
    if (Platform.isAndroid) {
      if (!_nativeAvailable) {
        throw StateError(
          'مشغل الأذان غير متاح. تأكد من تثبيت إصدار نور الجديد.',
        );
      }
      final ok = await _native.invokeMethod<bool>('test', item.nativeArgs());
      if (ok != true) throw StateError('لم يُسجل اختبار الأذان الكامل.');
      return;
    }
    await _schedule(item);
    final pending = await _plugin.pendingNotificationRequests();
    if (!pending.any(
      (p) => p.id == item.id && p.payload == item.payload(exact),
    )) {
      throw StateError('لم يؤكد النظام تسجيل تنبيه الاختبار.');
    }
  }

  bool _fetchingIqama = false;

  /// Fetches the iqama recording when it is wanted and not on the phone yet,
  /// then writes the reminders again with it.
  Future<void> _fetchIqama() async {
    if (_fetchingIqama || ReminderPlan.iqamaFile != null) return;
    _fetchingIqama = true;
    try {
      await QuranDownloads.instance.download(ReminderPlan.iqamaUrl);
    } catch (e) {
      debugPrint('Iqama recording: $e'); // Tried again at the next refresh.
    } finally {
      _fetchingIqama = false;
    }
    if (ReminderPlan.iqamaFile != null) await refresh();
  }

  Future<void> _rebuild({bool force = false}) async {
    if (!available) return;
    final pref = PrayerPreferences.instance;
    if (pref.enabled && pref.prayers && pref.iqama) unawaited(_fetchIqama());
    try {
      final zone = await updateZone();
      final oldExact = exact;
      await _checkPermissions();
      final mustRegister = force || !_registeredOnce || oldExact != exact;
      const salawatId = 729001;
      final existing = await _plugin.pendingNotificationRequests();
      // Kept apart: a failure here must not stop the other reminders.
      try {
        // On Android the native player gives the recording a stop button and
        // the media volume, like the adhan.
        var nativeSalawat = false;
        if (Platform.isAndroid && _nativeAvailable) {
          final wanted = pref.enabled && pref.salawat && notificationsAllowed;
          // The adhan times: the reminder is quiet for half an hour after.
          final quiet = <int>[];
          final place = pref.prayerZone;
          if (wanted && place != null) {
            final now = tz.TZDateTime.now(place);
            for (var d = -1; d < 60; d++) {
              final day =
                  tz.TZDateTime(place, now.year, now.month, now.day + d);
              quiet.addAll(
                  pref.times(day).values.map((t) => t.millisecondsSinceEpoch));
            }
          }
          nativeSalawat = await _native.invokeMethod<bool>('salawat', {
                'minutes': wanted && exact ? pref.salawatMinutes : 0,
                'quiet': quiet,
              }) ==
              true;
        }
        if (pref.enabled &&
            pref.salawat &&
            notificationsAllowed &&
            !nativeSalawat) {
          // The recording is optional: without it the system sound is used.
          final voice = await _hasAsset(
            Platform.isIOS ? _salawatCaf : _salawatMp3,
          );
          // A new payload and channel replace the reminder scheduled by older
          // versions; Android cannot change the sound of an existing channel.
          final minutes = pref.salawatMinutes;
          final marker =
              '${voice ? 'salawat_voice_v1' : 'salawat_default_v1'}_${minutes}_$exact';
          if (!existing.any((r) => r.id == salawatId && r.payload == marker)) {
            await _plugin.cancel(salawatId);
            await _plugin.periodicallyShowWithDuration(
              salawatId, 'الصلاة على النبي ﷺ', 'صلِّ على محمد ﷺ',
              Duration(minutes: minutes),
              NotificationDetails(
                android: AndroidNotificationDetails(
                  voice ? 'noor_salawat_voice_v1' : 'noor_salawat_v1',
                  voice ? 'الصلاة على النبي (بالصوت)' : 'الصلاة على النبي',
                  importance: Importance.high,
                  playSound: true,
                  sound: voice
                      ? const RawResourceAndroidNotificationSound('salawat')
                      : null,
                ),
                iOS: DarwinNotificationDetails(
                  presentAlert: true,
                  presentSound: true,
                  sound: voice ? 'salawat.caf' : null,
                ),
              ),
              androidScheduleMode: exact
                  ? AndroidScheduleMode.exactAllowWhileIdle
                  : AndroidScheduleMode.inexactAllowWhileIdle,
              payload: marker,
            );
          }
        } else if (existing.any((r) => r.id == salawatId)) {
          await _plugin.cancel(salawatId);
        }
      } catch (e) {
        debugPrint('Salawat reminder: $e');
      }
      final before = await _plugin.pendingNotificationRequests();
      final old = {for (final item in before) item.id: item.payload};
      final plan = pref.enabled && notificationsAllowed
          ? ReminderPlan.build(
              pref,
              DateTime.now(),
              days: Platform.isIOS ? 6 : 14,
              deviceZone: zone,
              limit: Platform.isIOS ? 59 : 340,
              ward: DailyStore.instance.ready
                  ? DailyStore.instance.status()
                  : null,
            )
          : <PlannedReminder>[];
      // On Android, migrate exact voice alarms to the native player. Keep
      // ordinary reminders and all iOS alarms on the existing plugin.
      final nativePlan = Platform.isAndroid && exact && _nativeAvailable
          ? plan
              .where((r) =>
                  // The iqama too before its recording has arrived, so that
                  // it stays silent while a recording is made.
                  r.sound != null || r.prayer || r.id >= ReminderPlan.extraStart)
              .toList()
          : <PlannedReminder>[];
      final nativeRegistered = Platform.isAndroid && _nativeAvailable
          ? await _syncNative(nativePlan, force: mustRegister)
          : <int, String>{};
      final pluginPlan = plan
          .where((r) => nativeRegistered[r.id] != r.payload(exact))
          .toList();
      final ids = pluginPlan.map((r) => r.id).toSet();
      // Remove old notification-sound alarms migrated to the native player
      // to avoid duplicate adhan. Keep all other valid alarms unchanged.
      for (final item in before) {
        if (ReminderPlan.owns(item.id) && !ids.contains(item.id)) {
          await _plugin.cancel(item.id);
        }
      }
      int failed = 0;
      for (final item in pluginPlan) {
        if (!item.at.isAfter(DateTime.now())) continue;
        if (!mustRegister && old[item.id] == item.payload(exact)) continue;
        try {
          await _schedule(item);
        } catch (e) {
          // Permission may have changed while scheduling. Keep other alerts.
          failed++;
          debugPrint('Reminder ${item.id}: $e');
        }
      }
      final scheduled = await _plugin.pendingNotificationRequests();
      final payloads = {
        for (final p in scheduled) p.id: p.payload,
        ...nativeRegistered,
      };
      final confirmed = plan
          .where(
            (item) =>
                item.at.isAfter(DateTime.now()) &&
                payloads[item.id] == item.payload(exact),
          )
          .toList();
      final confirmedPrayers = confirmed.where((item) => item.prayer).toList()
        ..sort((a, b) => a.at.compareTo(b.at));
      _registeredOnce = failed == 0;
      pendingPrayers = confirmedPrayers.length;
      nextPrayer = confirmedPrayers.isEmpty ? null : confirmedPrayers.first;
      final byDate = confirmed.toList()..sort((a, b) => a.at.compareTo(b.at));
      scheduledUntil = byDate.isEmpty ? null : byDate.last.at;
      if (!pref.enabled) {
        error = null;
      } else if (!notificationsAllowed) {
        error = 'الإشعارات مرفوضة في إعدادات الهاتف.';
      } else if (pref.prayers && pref.place == null) {
        error = 'حدّد موقعك أولًا لجدولة الصلوات.';
      } else if (pref.prayers && pendingPrayers == 0) {
        error = 'لم يؤكد النظام جدولة أي صلاة. أعد تحديد الموقع وجدد الجدولة.';
      } else if (failed > 0 ||
          confirmed.length <
              plan.where((item) => item.at.isAfter(DateTime.now())).length) {
        error = 'بعض التنبيهات لم تُجدول. أعد الجدولة بعد مراجعة الأذونات.';
      } else if (zone == null) {
        error = 'تعذر معرفة المنطقة الزمنية للهاتف؛ اضبطها تلقائيًا.';
      } else if (pref.prayers && pref.adhan && !soundAllowed) {
        error =
            'تنبيهات الصلاة مجدولة لكن قناة الأذان أو صوت الإشعارات غير متاح.';
      } else if (Platform.isAndroid &&
          pref.prayers &&
          pref.adhan &&
          (!exact ||
              !_nativeAvailable ||
              nativePlan.any(
                (r) => r.prayer && nativeRegistered[r.id] != r.payload(true),
              ))) {
        error = 'بعض الأذان يعمل بالتنبيه العادي؛ فعّل المنبهات الدقيقة وجدّد الجدولة لتشغيل الأذان الكامل وزر الإيقاف.';
      } else {
        error = null;
      }
    } catch (e) {
      _registeredOnce = false;
      nextPrayer = null;
      pendingPrayers = 0;
      scheduledUntil = null;
      error = 'لم تكتمل جدولة التنبيهات. راجع أذونات الهاتف والموقع ثم أعد الجدولة.';
      debugPrint('Reminder scheduling: $e');
    }
    notifyListeners();
  }
}
