import 'dart:io';

import 'package:flutter/services.dart';

import 'downloads.dart';

/// The Madinah recordings come with the app. The others are downloaded once
/// from the public noor-audio repository and then work without a network.
class AdhanVoice {
  const AdhanVoice(this.id, this.name, this.artist, this.source);
  final String id, name, artist, source;
  String get rawName => id == 'madinah_fajr' ? id : '${id}_adhan';
  String get mp3 => 'assets/audio/$rawName.mp3';
  String get caf => '${id}_alert.caf';
  bool get bundled => id == 'madinah' || id == 'madinah_fajr';
  Uri get url => Uri.parse(
      'https://raw.githubusercontent.com/hozifabadr/noor-audio/main/$rawName.mp3');

  /// The downloaded recording, or null.
  File? get file => bundled ? null : QuranDownloads.instance.localFile(url);
  static const voices = [
    AdhanVoice('madinah', 'أذان المدينة المنورة', 'عصام بخاري', 'https://www.assabile.com/adhan-call-prayer/madinah'),
    AdhanVoice('naqshbandi', 'أذان الشيخ سيد النقشبندي', 'سيد النقشبندي', 'https://duaa-mp3.blogspot.com/2019/07/blog-post_25.html'),
    AdhanVoice('abdulbasit', 'أذان الشيخ عبد الباسط عبد الصمد', 'عبد الباسط عبد الصمد', 'https://ar.assabile.com/adhan-call-prayer/egypt'),
    // Recordings supplied by the app's owner.
    AdhanVoice('athb', 'أذان بصوت عذب', 'صوت عذب', ''),
    AdhanVoice('athb2', 'أذان بصوت عذب (٢)', 'صوت عذب', ''),
    AdhanVoice('khattab', 'أذان الشيخ إبراهيم خطاب', 'الشيخ إبراهيم خطاب', ''),
  ];
  static const fajr = AdhanVoice('madinah_fajr', 'أذان الفجر من المدينة', 'المدينة المنورة', 'https://doaatv.com/listen/1009/');
  static Set<String> _assets = {};
  static Future<void> init() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    _assets = manifest.listAssets().toSet();
  }
  /// Ready to be used by a notification without a network.
  bool get installed => bundled
      ? _assets.contains(mp3) && _assets.contains('assets/audio/$caf')
      : file != null;

  Future<void> download() => QuranDownloads.instance.download(url);

  /// A voice chosen earlier may not be on the phone, after an update or a
  /// new install. Fetches it; true when it has just arrived.
  static Future<bool> restore(String id) async {
    for (final voice in voices) {
      if (voice.id != id || voice.installed) continue;
      try {
        await voice.download();
      } catch (_) {
        return false; // No network: the Madinah adhan is used meanwhile.
      }
      return voice.installed;
    }
    return false;
  }
  static List<AdhanVoice> get installedVoices =>
      voices.where((v) => v.installed).toList();
  static AdhanVoice selected(String id) => voices.firstWhere(
    (v) => v.id == id && v.installed, orElse: () => voices.first,
  );
}
