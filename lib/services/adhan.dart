import 'package:flutter/services.dart';

/// Only bundled recordings can be selected for offline notifications.
/// Source links remain accessible for recordings not bundled in the current build.
class AdhanVoice {
  const AdhanVoice(this.id, this.name, this.artist, this.source);
  final String id, name, artist, source;
  String get rawName => id == 'madinah_fajr' ? id : '${id}_adhan';
  String get mp3 => 'assets/audio/$rawName.mp3';
  String get caf => '${id}_alert.caf';
  static const voices = [
    AdhanVoice('madinah', 'أذان المدينة المنورة', 'عصام بخاري', 'https://www.assabile.com/adhan-call-prayer/madinah'),
    AdhanVoice('makkah', 'أذان مكة المكرمة', 'علي بن أحمد ملا', 'https://ar.assabile.com/adhan-call-prayer/makkah'),
    AdhanVoice('naqshbandi', 'أذان الشيخ سيد النقشبندي', 'سيد النقشبندي', 'https://duaa-mp3.blogspot.com/2019/07/blog-post_25.html'),
    AdhanVoice('rifaat', 'أذان الشيخ محمد رفعت', 'محمد رفعت', 'https://www.ashefaa.com/play-14332.html'),
    AdhanVoice('minshawi', 'أذان الشيخ محمد صديق المنشاوي', 'محمد صديق المنشاوي', 'https://ar.assabile.com/adhan-call-prayer/egypt'),
    AdhanVoice('abdulbasit', 'أذان الشيخ عبد الباسط عبد الصمد', 'عبد الباسط عبد الصمد', 'https://ar.assabile.com/adhan-call-prayer/egypt'),
    AdhanVoice('husary', 'أذان الشيخ محمود خليل الحصري', 'محمود خليل الحصري', 'https://ar.assabile.com/adhan-call-prayer/egypt'),
    AdhanVoice('banna', 'أذان الشيخ محمود علي البنا', 'محمود علي البنا', 'https://ar.assabile.com/adhan-call-prayer/egypt'),
    // Recordings supplied by the app's owner.
    AdhanVoice('athb', 'أذان بصوت عذب', 'صوت عذب', ''),
    AdhanVoice('athb2', 'أذان بصوت عذب (٢)', 'صوت عذب', ''),
  ];
  static const fajr = AdhanVoice('madinah_fajr', 'أذان الفجر من المدينة', 'المدينة المنورة', 'https://doaatv.com/listen/1009/');
  static Set<String> _assets = {};
  static Future<void> init() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    _assets = manifest.listAssets().toSet();
  }
  bool get hasMp3 => _assets.contains(mp3);
  bool get installed => hasMp3 && _assets.contains('assets/audio/$caf');
  static List<AdhanVoice> get installedVoices =>
      voices.where((v) => v.installed).toList();
  static AdhanVoice selected(String id) => voices.firstWhere(
    (v) => v.id == id && v.installed, orElse: () => voices.first,
  );
}
