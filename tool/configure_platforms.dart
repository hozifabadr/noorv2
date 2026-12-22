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
  ]) {
    if (!s.contains('android.permission.$permission"')) {
      s = s.replaceFirst(
        '<application',
        '<uses-permission android:name="android.permission.$permission"/>\n    <application',
      );
    }
  }
  s = s.replaceFirst(
    'android:name=".MainActivity"',
    'android:name="com.ryanheise.audioservice.AudioServiceActivity"',
  );
  s = s.replaceFirst('android:label="noor"', 'android:label="نور"');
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
      <receiver android:name="com.ryanheise.audioservice.MediaButtonReceiver"
            android:exported="true" tools:ignore="Instantiatable">
        <intent-filter>
          <action android:name="android.intent.action.MEDIA_BUTTON"/>
        </intent-filter>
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
      tag = tag.replaceFirst(RegExp(r'android:stopWithTask="[^"]*"'), 'android:stopWithTask="false"');
    }
    if (!tag.contains('android:foregroundServiceType=')) {
      tag = tag.replaceFirst('>', ' android:foregroundServiceType="mediaPlayback">');
    } else {
      tag = tag.replaceFirst(RegExp(r'android:foregroundServiceType="[^"]*"'), 'android:foregroundServiceType="mediaPlayback"');
    }
    return tag;
  });
  if (!s.contains('ScheduledNotificationReceiver')) {
    s = s.replaceFirst('</application>', '''
      <receiver android:exported="false"
        android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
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
  file.writeAsStringSync(s);

  final resources = Directory('android/app/src/main/res/raw')
    ..createSync(recursive: true);
  File('assets/audio/madinah_adhan.mp3')
      .copySync('${resources.path}/madinah_adhan.mp3');
  File('assets/audio/madinah_fajr.mp3')
      .copySync('${resources.path}/madinah_fajr.mp3');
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
    tools:keep="@drawable/ic_notification,@raw/madinah_adhan,@raw/madinah_fajr" />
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
    final backgroundModes = RegExp(r'<key>UIBackgroundModes</key>\s*<array>([\s\S]*?)</array>');
    s = s.replaceFirstMapped(backgroundModes, (match) {
      final content = match[1]!;
      if (content.contains('<string>audio</string>')) return match[0]!;
      return match[0]!.replaceFirst('</array>', '\t<string>audio</string>\n\t</array>');
    });
  }
  if (!s.contains('NSLocationWhenInUseUsageDescription')) {
    add(
      '\t<key>NSLocationWhenInUseUsageDescription</key>\n\t<string>لحساب أوقات الصلاة واتجاه القبلة على جهازك.</string>\n',
    );
  }
  s = s.replaceFirst('<string>Noor</string>', '<string>نور</string>');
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
