import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:audio_session/audio_session.dart';
import 'package:path_provider/path_provider.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

enum RecitationType {
  murattal('ترتيل'),
  mujawwad('تجويد'),
  muallim('مصحف معلم');

  const RecitationType(this.label);
  final String label;

  static RecitationType? fromLabel(String value) {
    if (value.contains('المعلم') || value.contains('المعلّم')) {
      return muallim;
    }
    if (value.contains('المجود') || value.contains('المجوّد')) {
      return mujawwad;
    }
    if (value.contains('مرتل') ||
        value.contains('مرتّل') ||
        value.contains('تسجيل عام 1387')) {
      return murattal;
    }
    return null;
  }
}

String normalizeArabic(String value) => value
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640\u06D6-\u06ED]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'\s+'), '');

class Reciter {
  const Reciter(
    this.name,
    this.moshaf,
    this.server,
    this.surahs, {
    this.source = 'MP3 Quran',
  });

  factory Reciter.fromJson(Map<String, dynamic> data) => Reciter(
    data['name'] as String,
    data['moshaf'] as String,
    data['server'] as String,
    List<int>.from(data['surahs'] as List),
    source: data['source'] as String,
  );

  final String name;
  final String moshaf;
  final String server;
  final List<int> surahs;
  final String source;

  RecitationType? get type => RecitationType.fromLabel(moshaf);

  Uri urlFor(int surah) => Uri.parse(
    '${server.endsWith('/') ? server : '$server/'}'
    '${surah.toString().padLeft(3, '0')}.mp3',
  );
}

class QuranAudio {
  // Single player for the entire process, including background controls.
  static final player = AudioPlayer();
  static Uri? _artwork;

  /// Configure media playback (including interruption handling) rather than
  /// phone-call audio. The app logo is local, so notification art needs no web request.
  static Future<void> prepare() async {
    // Force the sole player to be created after JustAudioBackground.init.
    final audioPlayer = player;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (e) {
      debugPrint('Audio session: $e');
    }
    try {
      final directory = await getApplicationSupportDirectory();
      await directory.create(recursive: true);
      final art = File('${directory.path}/noor_media_art.png');
      final data = await rootBundle.load('assets/branding/noor_icon.png');
      await art.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      _artwork = art.uri;
    } catch (e) {
      debugPrint('Media artwork: $e');
    }
    // The player must remain alive while the app is backgrounded; the UI does not dispose it.
    assert(identical(audioPlayer, player));
  }

  static const _featured = [
    'محمود خليل الحصري',
    'محمود علي البنا',
    'محمد صديق المنشاوي',
    'عبدالباسط عبدالصمد',
    'محمد عبادة',
    'أحمد كاسب',
    'أحمد عبد الرازق نصر',
  ];

  static int rank(String name) {
    // الاسم الصحيح من المصدر؛ ترتيب خاص للقراء المطلوبين.
    final index = _featured.indexWhere(
      (n) => normalizeArabic(n) == normalizeArabic(name),
    );
    return index == -1 ? _featured.length : index;
  }

  static Future<List<Reciter>> fetchReciters() async {
    final data = jsonDecode(
      await rootBundle.loadString('assets/data/reciters.json'),
    ) as List;
    final reciters = [
      for (final r in data) Reciter.fromJson(r as Map<String, dynamic>),
    ];
    // لا تُصنَّف التسجيلات غير المعرّفة ضمن الأنواع الثلاثة بالتخمين.
    reciters.removeWhere((r) => r.type == null || r.surahs.isEmpty);
    reciters.sort((a, b) {
      final priority = rank(a.name).compareTo(rank(b.name));
      if (priority != 0) return priority;
      final name = a.name.compareTo(b.name);
      if (name != 0) return name;
      // حفص أولاً ثم الروايات الأخرى.
      final aHafs = a.moshaf.contains('حفص') ? 0 : 1;
      final bHafs = b.moshaf.contains('حفص') ? 0 : 1;
      final hafs = aHafs.compareTo(bHafs);
      return hafs != 0 ? hafs : a.moshaf.compareTo(b.moshaf);
    });
    return reciters;
  }

  static Future<void> play(
    Reciter reciter,
    int surah,
    Map<int, String> names,
  ) async {
    final index = reciter.surahs.indexOf(surah);
    if (index < 0) throw ArgumentError.value(surah);
    await player.setAudioSources([
      for (final id in reciter.surahs)
        AudioSource.uri(
          reciter.urlFor(id),
          tag: MediaItem(
            id: reciter.urlFor(id).toString(),
            title: 'سورة ${names[id] ?? id}',
            album: 'القرآن الكريم • نور',
            artUri: _artwork,
            artist:
                '${reciter.name} · ${reciter.type?.label ?? reciter.moshaf}',
          ),
        ),
    ], initialIndex: index);
    await player.play();
  }
}
