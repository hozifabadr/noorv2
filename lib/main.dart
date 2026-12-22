import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'screens/splash.dart';
import 'theme/noor_theme.dart';
import 'services/settings.dart';
import 'services/audio.dart';
import 'services/daily_store.dart';
import 'services/prayer.dart';
import 'services/reminders.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.sadaqa.noor.audio',
    androidNotificationChannelName: 'تلاوة القرآن',
    androidNotificationChannelDescription: 'التحكم في التلاوة أثناء استخدام الهاتف أو قفل الشاشة',
    androidNotificationIcon: 'drawable/ic_notification',
    androidNotificationOngoing: true,
    androidStopForegroundOnPause: false,
    notificationColor: NoorTheme.seed,
    artDownscaleWidth: 256,
    artDownscaleHeight: 256,
  );
  await QuranAudio.prepare();
  await Settings.init();
  await DailyStore.instance.init();
  await PrayerPreferences.instance.init();
  await Reminders.instance.init();
  if (PrayerPreferences.instance.enabled) Reminders.instance.refresh();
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
        title: 'نور',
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
