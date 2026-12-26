// Run after flutter create, before flutter run.
// Idempotent setup of audio, notification, location and launcher resources.
import 'dart:io';

void main() {
  _android();
  _ios();
}

void _android() {
  final file = File('android/app/src/main/AndroidManifest.xml');
  if (!file.existsSync()) {
    print('لا يوجد مجلد android. نفذ flutter create أولاً.');
    return;
  }
  var s = file.readAsStringSync();
  if (!s.contains('xmlns:tools=')) {
    s = s.replaceFirst(
      '<manifest ',
      '<manifest xmlns:tools="http://schemas.android.com/tools" ',
    );
  }
  for (final permission in [
    'INTERNET',
    'WAKE_LOCK',
    'FOREGROUND_SERVICE',
    'FOREGROUND_SERVICE_MEDIA_PLAYBACK',
    'POST_NOTIFICATIONS',
    'VIBRATE',
    'RECEIVE_BOOT_COMPLETED',
    'SCHEDULE_EXACT_ALARM',
    'ACCESS_COARSE_LOCATION',
    'ACCESS_FINE_LOCATION',
    'RECORD_AUDIO',
  ]) {
    if (!s.contains('android.permission.$permission"')) {
      s = s.replaceFirst(
        '<application',
        '<uses-permission android:name="android.permission.$permission"/>\n    <application',
      );
    }
  }
  // Recitation practice: Android 11+ hides speech services unless asked for.
  if (!s.contains('android.speech.RecognitionService')) {
    s = s.replaceFirst(
      '<application',
      '<uses-feature android:name="android.hardware.microphone" android:required="false"/>\n'
          '    <queries><intent><action android:name="android.speech.RecognitionService"/></intent></queries>\n'
          '    <application',
    );
  }
  const noorActivity = 'com.sadaqa.noor.nativeadhan.NoorActivity';
  for (final name in [
    '.MainActivity',
    'com.ryanheise.audioservice.AudioServiceActivity',
  ]) {
    s = s.replaceFirst('android:name="$name"', 'android:name="$noorActivity"');
  }
  const nativePackage = 'com.sadaqa.noor.nativeadhan';
  if (!s.contains('$nativePackage.AdhanPlaybackService"')) {
    s = s.replaceFirst('</application>', '''
      <service android:name="$nativePackage.AdhanPlaybackService"
        android:exported="false" android:stopWithTask="false"
        android:foregroundServiceType="mediaPlayback"/>
      <receiver android:name="$nativePackage.AdhanAlarmReceiver" android:exported="false"/>
      <receiver android:name="$nativePackage.AdhanStopReceiver" android:exported="false"/>
      <receiver android:name="$nativePackage.AdhanRestoreReceiver" android:exported="false">
        <intent-filter>
          <action android:name="android.intent.action.BOOT_COMPLETED"/>
          <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
          <action android:name="android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED"/>
        </intent-filter>
      </receiver>
    </application>''');
  }
  final nativeTarget = Directory(
    'android/app/src/main/java/com/sadaqa/noor/nativeadhan',
  )..createSync(recursive: true);
  for (final name in [
    'NoorActivity',
    'AdhanScheduler',
    'AdhanAlarmReceiver',
    'AdhanStopReceiver',
    'AdhanRestoreReceiver',
    'AdhanPlaybackService',
    'SpeechBridge',
  ]) {
    File('tool/android_adhan/$name.java')
        .copySync('${nativeTarget.path}/$name.java');
  }
  s = s.replaceFirstMapped(
    RegExp(r'(<application\b[^>]*android:label=")[^"]*"'),
    (m) => '${m[1]}نُور"',
  );
  if (!s.contains('com.ryanheise.audioservice.AudioService"')) {
    s = s.replaceFirst('</application>', '''
      <service android:name="com.ryanheise.audioservice.AudioService"
            android:foregroundServiceType="mediaPlayback"
            android:stopWithTask="false"
            android:exported="true" tools:ignore="Instantiatable">
        <intent-filter>
          <action android:name="android.media.browse.MediaBrowserService"/>
        </intent-filter>
      </service>
    </application>''');
  }
  if (!s.contains('com.ryanheise.audioservice.MediaButtonReceiver"')) {
    s = s.replaceFirst('</application>', '''
      <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
          android:exported="true" tools:ignore="Instantiatable">
        <intent-filter><action android:name="android.intent.action.MEDIA_BUTTON"/></intent-filter>
      </receiver>
    </application>''');
  }
  final serviceTag = RegExp(
    r'<service\b[^>]*android:name="com\.ryanheise\.audioservice\.AudioService"[^>]*>',
  );
  s = s.replaceFirstMapped(serviceTag, (match) {
    var tag = match[0]!;
    if (!tag.contains('android:stopWithTask=')) {
      tag = tag.replaceFirst('>', ' android:stopWithTask="false">');
    } else {
      tag = tag.replaceFirst(
        RegExp(r'android:stopWithTask="[^"]*"'),
        'android:stopWithTask="false"',
      );
    }
    if (!tag.contains('android:foregroundServiceType=')) {
      tag = tag.replaceFirst(
        '>',
        ' android:foregroundServiceType="mediaPlayback">',
      );
    } else {
      tag = tag.replaceFirst(
        RegExp(r'android:foregroundServiceType="[^"]*"'),
        'android:foregroundServiceType="mediaPlayback"',
      );
    }
    if (!tag.contains('android:exported=')) {
      tag = tag.replaceFirst('>', ' android:exported="true">');
    } else {
      tag = tag.replaceFirst(
        RegExp(r'android:exported="[^"]*"'),
        'android:exported="true"',
      );
    }
    return tag;
  });
  if (!s.contains(
    'com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"',
  )) {
    s = s.replaceFirst('</application>', '''
      <receiver android:exported="false"
        android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
    </application>''');
  }
  if (!s.contains(
    'com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver"',
  )) {
    s = s.replaceFirst('</application>', '''
      <receiver android:exported="false"
        android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
        <intent-filter>
          <action android:name="android.intent.action.BOOT_COMPLETED"/>
          <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
          <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
          <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
        </intent-filter>
      </receiver>
    </application>''');
  }
  if (!s.contains(
    'com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver"',
  )) {
    s = s.replaceFirst('</application>', """
      <receiver android:exported="false"
        android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver"/>
    </application>""");
  }
  // Fail early in CI rather than silently packaging an app without media controls.
  for (final required in [
    noorActivity,
    '$nativePackage.AdhanPlaybackService',
    '$nativePackage.AdhanAlarmReceiver',
    '$nativePackage.AdhanStopReceiver',
    '$nativePackage.AdhanRestoreReceiver',
    'com.ryanheise.audioservice.AudioService"',
    'com.ryanheise.audioservice.MediaButtonReceiver',
    'android.media.browse.MediaBrowserService',
    'android.intent.action.MEDIA_BUTTON',
    'android:foregroundServiceType="mediaPlayback"',
    'android.permission.ACCESS_COARSE_LOCATION"',
    'android.permission.ACCESS_FINE_LOCATION"',
    'android.permission.SCHEDULE_EXACT_ALARM"',
    'android.permission.RECEIVE_BOOT_COMPLETED"',
    'android.permission.RECORD_AUDIO"',
    'android.speech.RecognitionService',
    'com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"',
    'com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver"',
    'com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver"',
  ]) {
    if (!s.contains(required))
      throw StateError('Android media configuration missing: $required');
  }
  file.writeAsStringSync(s);

  final resources = Directory('android/app/src/main/res/raw')
    ..createSync(recursive: true);
  File('assets/audio/madinah_adhan.mp3')
      .copySync('${resources.path}/madinah_adhan.mp3');
  File('assets/audio/madinah_fajr.mp3')
      .copySync('${resources.path}/madinah_fajr.mp3');
  final rawNames = <String>['madinah_adhan', 'madinah_fajr'];
  for (final id in [
    'makkah',
    'naqshbandi',
    'rifaat',
    'minshawi',
    'banna',
    'abdulbasit',
    'husary',
  ]) {
    final mp3 = File('assets/audio/${id}_adhan.mp3');
    final caf = File('assets/audio/${id}_alert.caf');
    if (mp3.existsSync() && caf.existsSync()) {
      mp3.copySync('${resources.path}/${id}_adhan.mp3');
      rawNames.add('${id}_adhan');
    } else {
      throw StateError('Missing offline adhan assets for $id');
    }
  }
  // Optional recorded voice for the salawat reminder.
  final salawat = File('assets/audio/salawat.mp3');
  if (salawat.existsSync()) {
    salawat.copySync('${resources.path}/salawat.mp3');
    rawNames.add('salawat');
  }
  // Recorded voices of the adhkar reminders.
  for (final name in ['dhikr_1', 'dhikr_2', 'dhikr_jumuah', 'dhikr_salawat']) {
    File('assets/audio/$name.mp3').copySync('${resources.path}/$name.mp3');
    rawNames.add(name);
  }
  final drawable = Directory('android/app/src/main/res/drawable')
    ..createSync(recursive: true);
  File('${drawable.path}/ic_notification.xml').writeAsStringSync('''
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp"
    android:viewportWidth="24" android:viewportHeight="24">
  <path android:fillColor="#FFFFFFFF"
    android:pathData="M3,18V10C3,6 7,3 12,1C17,3 21,6 21,10V18H19V10C19,7 16,5 12,3C8,5 5,7 5,10V18ZM7,11Q10,10 12,13Q14,10 17,11V19Q14,18 12,21Q10,18 7,19Z"/>
</vector>
''');
  // Keep the icon and notification sound when building release with R8.
  File('${resources.path}/noor_keep.xml').writeAsStringSync('''
<resources xmlns:tools="http://schemas.android.com/tools"
    tools:keep="@drawable/ic_notification,@drawable/audio_service_*,${rawNames.map((name) => '@raw/$name').join(',')}" />
''');

  final kts = File('android/app/build.gradle.kts');
  final groovy = File('android/app/build.gradle');
  if (kts.existsSync()) {
    var b = kts.readAsStringSync();
    if (!b.contains('isCoreLibraryDesugaringEnabled')) {
      b = b.replaceFirst(
        'compileOptions {',
        'compileOptions {\n        isCoreLibraryDesugaringEnabled = true',
      );
    }
    if (!b.contains('desugar_jdk_libs')) {
      b += '\n\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n';
    }
    kts.writeAsStringSync(b);
  } else if (groovy.existsSync()) {
    var b = groovy.readAsStringSync();
    if (!b.contains('coreLibraryDesugaringEnabled')) {
      b = b.replaceFirst(
        'compileOptions {',
        'compileOptions {\n        coreLibraryDesugaringEnabled true',
      );
    }
    if (!b.contains('desugar_jdk_libs')) {
      b += "\n\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n";
    }
    groovy.writeAsStringSync(b);
  }
  print('تم ضبط Android: الصوت والتنبيهات والموقع.');
}

void _ios() {
  final file = File('ios/Runner/Info.plist');
  if (!file.existsSync()) {
    print('لا يوجد مجلد ios');
    return;
  }
  var s = file.readAsStringSync();
  void add(String entry) {
    final end = s.lastIndexOf('</dict>');
    if (end >= 0) s = s.substring(0, end) + entry + s.substring(end);
  }

  if (!s.contains('UIBackgroundModes')) {
    add(
      '\t<key>UIBackgroundModes</key>\n\t<array>\n\t\t<string>audio</string>\n\t</array>\n',
    );
  } else {
    final backgroundModes = RegExp(
      r'<key>UIBackgroundModes</key>\s*<array>([\s\S]*?)</array>',
    );
    s = s.replaceFirstMapped(backgroundModes, (match) {
      final content = match[1]!;
      if (content.contains('<string>audio</string>')) return match[0]!;
      return match[0]!.replaceFirst(
        '</array>',
        '\t<string>audio</string>\n\t</array>',
      );
    });
  }
  if (!s.contains('NSLocationWhenInUseUsageDescription')) {
    add(
      '\t<key>NSLocationWhenInUseUsageDescription</key>\n\t<string>لحساب أوقات الصلاة واتجاه القبلة على جهازك.</string>\n',
    );
  }
  final displayName = RegExp(
    r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)',
  );
  if (displayName.hasMatch(s)) {
    s = s.replaceFirstMapped(displayName, (m) => '${m[1]}نُور${m[2]}');
  } else {
    add('\t<key>CFBundleDisplayName</key>\n\t<string>نُور</string>\n');
  }
  file.writeAsStringSync(s);

  final swift = File('ios/Runner/AppDelegate.swift');
  if (swift.existsSync()) {
    var delegate = swift.readAsStringSync();
    if (!delegate.contains('import UserNotifications')) {
      delegate = 'import UserNotifications\n$delegate';
    }
    if (!delegate.contains('UNUserNotificationCenter.current().delegate')) {
      // Support the generated AppDelegate templates before/after UIScene.
      final anchor = RegExp(
        r'(didFinishLaunchingWithOptions launchOptions: \[UIApplication.LaunchOptionsKey: Any\]\?\s*\) -> Bool \{)',
      );
      if (anchor.hasMatch(delegate)) {
        delegate = delegate.replaceFirstMapped(
          anchor,
          (m) =>
              '${m[0]}\n    UNUserNotificationCenter.current().delegate = self',
        );
      }
    }
    swift.writeAsStringSync(delegate);
  }
  print('تم ضبط iOS: الصوت والموقع.');
}
