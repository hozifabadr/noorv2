import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:audio_service/audio_service.dart';

import 'screens/splash.dart';
import 'theme/noor_theme.dart';
import 'services/settings.dart';
import 'services/audio.dart';
import 'services/adhan.dart';
import 'services/downloads.dart';
import 'services/daily_store.dart';
import 'services/prayer.dart';
import 'services/reminders.dart';
import 'services/session.dart';
import 'services/listening.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  QuranAudio.handler = await AudioService.init<NoorAudioHandler>(
    builder: () => NoorAudioHandler(QuranAudio.player),
    config: AudioServiceConfig(
      androidNotificationChannelId: 'com.sadaqa.noor.audio.playback',
      androidNotificationChannelName: 'مشغل نور للقرآن',
      androidNotificationChannelDescription: 'التحكم في التلاوة من شاشة القفل والإشعارات',
      androidNotificationIcon: 'drawable/ic_notification',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
      notificationColor: NoorTheme.seed,
      artDownscaleWidth: 256,
      artDownscaleHeight: 256,
    ),
  );
  await QuranAudio.prepare();
  await Settings.init();
  await DailyStore.instance.init();
  await PrayerPreferences.instance.init();
  await AdhanVoice.init();
  await QuranDownloads.instance.init();
  await PlaybackSession.instance.init();
  await Reminders.instance.init();
  if (PrayerPreferences.instance.enabled) Reminders.instance.refresh();
  unawaited(AdhanVoice.restore(PrayerPreferences.instance.adhanVoiceId)
      .then((arrived) {
    if (arrived && PrayerPreferences.instance.enabled) {
      Reminders.instance.refresh();
    }
  }));
  // Rewrite the ward reminders with what is left, shortly after reading.
  Timer? wardTimer;
  DailyStore.instance.wardChanged.addListener(() {
    wardTimer?.cancel();
    wardTimer = Timer(const Duration(seconds: 2), () {
      if (PrayerPreferences.instance.enabled) Reminders.instance.refresh();
    });
  });
  ListeningTracker.start();
  runApp(const NoorApp());
}

class NoorApp extends StatelessWidget {
  const NoorApp({super.key});

  static final _light = NoorTheme.build(Brightness.light);
  static final _dark = NoorTheme.build(Brightness.dark);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: Settings.themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'نُور',
        debugShowCheckedModeBanner: false,
        theme: _light,
        darkTheme: _dark,
        themeMode: mode,
        themeAnimationDuration: const Duration(milliseconds: 220),
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const NoorSplash(),
      ),
    );
  }
}
