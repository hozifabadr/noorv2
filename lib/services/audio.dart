import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:audio_session/audio_session.dart';
import 'package:path_provider/path_provider.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';

import 'reminders.dart';
import 'downloads.dart';
import 'ayah_reciters.dart';
import '../data/repository.dart';
import '../data/mushaf.dart';
import '../data/rub.dart';
import 'playlists.dart';
import 'session.dart';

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
  static late final NoorAudioHandler handler;
  static Future<void> stop() => handler.stop();
  static Uri? _artwork;
  static Uri? get artwork => _artwork;

  /// Configure media playback (including interruption handling) rather than
  /// phone-call audio. The app logo is local, so notification art needs no web request.
  static Future<void> prepare() async {
    // Force the sole player to be created during AudioService.init.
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
      await art.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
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

  /// Play only the selected inclusive range, in order, on the shared player.
  static Future<void> playAyah(AyahReciter reciter, Surah surah, int ayah) =>
      playAyahRange(reciter, surah, ayah, ayah);

  static List<int> ayahRange(Surah surah, int from, int to) {
    if (from < 1 || to < from || to > surah.verses.length) {
      throw ArgumentError('Invalid ayah range: $from-$to');
    }
    return List.generate(to - from + 1, (i) => from + i);
  }

  static Future<void> playAyahRange(
    AyahReciter reciter,
    Surah surah,
    int from,
    int to, {
    int repeat = 1, int groupRepeat = 1, double speed = 1.0, int waitSeconds = 0,
  }) async {
    final ayat = ayahRange(surah, from, to);
    await Reminders.instance.requestMediaPermissionOnce();
    final sources = <AudioSource>[];
    final downloads = QuranDownloads.instance;
    await downloads.init();
    for (var group = 0; group < (groupRepeat == 0 ? 1 : groupRepeat); group++) {
    for (final ayah in ayat) {
    for (var r = 0; r < repeat; r++) {
      final uri = reciter.urlFor(surah.id, ayah);
      final item = MediaItem(
        id: uri.toString(),
        title: 'سورة ${surah.name} · الآية $ayah',
        album: 'القرآن الكريم · الآيات $from–$to',
        artist: reciter.label,
        artUri: _artwork,
        extras: {'surah': surah.id, 'ayah': ayah, 'reciter': reciter.id},
      );
      final local = downloads.localFile(uri);
      sources.add(local == null ? AudioSource.uri(uri, tag: item) : AudioSource.file(local.path, tag: item));
      if (waitSeconds > 0) {
        sources.add(AudioSource.asset('assets/audio/repeat_silence_$waitSeconds.wav', tag: item));
      }
    }
    }
    }
    await player.setSpeed(speed);
    await player.setLoopMode(groupRepeat == 0 ? LoopMode.all : LoopMode.off);
    await player.setShuffleModeEnabled(false);
    await player.setAudioSources(sources, initialIndex: 0);
    await handler.play();
  }

  /// Every ayah from the start of juz [from] to the end of juz [to].
  static List<(Surah, int)> juzAyat(
      MushafIndex index, List<Surah> quran, int from, int to) {
    if (from < 1 || to < from || to > 30) {
      throw ArgumentError('Invalid juz range: $from-$to');
    }
    int key(int surah, int ayah) => surah * 1000 + ayah;
    final start = key(index.juz[from - 1].$1, index.juz[from - 1].$2);
    // The next juz starts where this range ends.
    final end =
        to == 30 ? key(115, 1) : key(index.juz[to].$1, index.juz[to].$2);
    return [
      for (final surah in quran)
        for (var ayah = 1; ayah <= surah.verses.length; ayah++)
          if (key(surah.id, ayah) >= start && key(surah.id, ayah) < end)
            (surah, ayah),
    ];
  }

  /// [count] quarters of a hizb, starting at quarter [first] (1..240).
  static List<(Surah, int)> rubAyat(List<Surah> quran, int first, int count) {
    if (first < 1 || count < 1 || first + count - 1 > rubStarts.length) {
      throw ArgumentError('Invalid quarter range: $first+$count');
    }
    final all = [
      for (final surah in quran)
        for (var ayah = 1; ayah <= surah.verses.length; ayah++) (surah, ayah),
    ];
    final next = first - 1 + count;
    return all.sublist(rubStarts[first - 1] - 1,
        next < rubStarts.length ? rubStarts[next] - 1 : all.length);
  }

  /// Plays whole ajza ayah by ayah, so they start and stop on their borders.
  static Future<void> playJuz(AyahReciter reciter, int from, int to) async {
    final ayat =
        juzAyat(await MushafIndex.data, await Repository.quran, from, to);
    await _playRange(
        reciter, ayat, from == to ? 'الجزء $from' : 'الأجزاء $from–$to');
  }

  static Future<void> playRub(AyahReciter reciter, int first, int count) async {
    final ayat = rubAyat(await Repository.quran, first, count);
    await _playRange(reciter, ayat,
        count == 1 ? 'ربع من الجزء ${(first - 1) ~/ 8 + 1}' : '$count أرباع');
  }

  static Future<void> _playRange(
      AyahReciter reciter, List<(Surah, int)> ayat, String album) async {
    await Reminders.instance.requestMediaPermissionOnce();
    final downloads = QuranDownloads.instance;
    await downloads.init();
    final sources = <AudioSource>[];
    for (final (surah, ayah) in ayat) {
      final uri = reciter.urlFor(surah.id, ayah);
      final item = MediaItem(
        id: uri.toString(),
        title: 'سورة ${surah.name} · الآية $ayah',
        album: album,
        artist: '${reciter.label} · $album',
        artUri: _artwork,
        extras: {'surah': surah.id, 'ayah': ayah, 'reciter': reciter.id},
      );
      final local = downloads.localFile(uri);
      sources.add(local == null
          ? AudioSource.uri(uri, tag: item)
          : AudioSource.file(local.path, tag: item));
    }
    await player.setSpeed(1.0);
    await player.setLoopMode(LoopMode.off);
    await player.setShuffleModeEnabled(false);
    await player.setAudioSources(sources, initialIndex: 0);
    // play() completes only when playback ends.
    handler.play();
  }

  /// Play a user playlist using only files already saved on this device.
  static Future<void> playPlaylist(List<PlaylistEntry> entries) async {
    final downloads = QuranDownloads.instance;
    await downloads.init();
    await Reminders.instance.requestMediaPermissionOnce();
    final sources = <AudioSource>[];
    for (final entry in entries) {
      final uri = Uri.tryParse(entry.uri);
      if (uri == null) continue;
      final file = downloads.localFile(uri);
      if (file == null || !await file.exists()) continue;
      final tag = MediaItem(
        id: entry.uri,
        title: entry.title,
        album: 'قوائم تشغيل نور',
        artist: entry.subtitle,
        artUri: _artwork,
      );
      sources.add(AudioSource.file(file.path, tag: tag));
    }
    if (sources.isEmpty) {
      throw StateError('لا توجد تسجيلات محمّلة ومتاحة في هذه القائمة');
    }
    await player.setSpeed(1.0);
    await player.setLoopMode(LoopMode.off);
    await player.setShuffleModeEnabled(false);
    await player.setAudioSources(sources, initialIndex: 0);
    await handler.play();
  }

  static Future<void> play(
    Reciter reciter,
    int surah,
    Map<int, String> names,
  ) async {
    if (!reciter.surahs.contains(surah)) throw ArgumentError.value(surah);
    final downloads = QuranDownloads.instance;
    await downloads.init();
    await Reminders.instance.requestMediaPermissionOnce();
    // Starting a saved recording makes a local-only playlist, so the audio
    // engine cannot try to preload or advance to an unsaved remote recording.
    final offline = downloads.isDownloaded(reciter.urlFor(surah));
    final ids = offline
        ? reciter.surahs
              .where((id) => downloads.isDownloaded(reciter.urlFor(id)))
              .toList()
        : reciter.surahs;
    final sources = <AudioSource>[];
    for (final id in ids) {
      final remote = reciter.urlFor(id);
      final file = downloads.localFile(remote);
      final tag = MediaItem(
        id: remote.toString(),
        title: 'سورة ${names[id] ?? id}',
        album: 'القرآن الكريم • نور',
        artUri: _artwork,
        artist: '${reciter.name} · ${reciter.type?.label ?? reciter.moshaf}',
      );
      sources.add(
        file == null
            ? AudioSource.uri(remote, tag: tag)
            : AudioSource.file(file.path, tag: tag),
      );
    }
    await player.setSpeed(1.0);
    await player.setLoopMode(LoopMode.off);
    await player.setAudioSources(sources, initialIndex: ids.indexOf(surah));
    await handler.play();
  }
}

// Publish a single media session shared by the phone UI, notification and
// lock screen. The player has no dependency on a screen's lifecycle.
class NoorAudioHandler extends BaseAudioHandler {
  NoorAudioHandler(this.player) {
    player.sequenceStateStream.listen((_) => _updateMedia());
    player.durationStream.listen((_) => _updateMedia());
    player.playbackEventStream.listen(
      (_) => _publish(),
      onError: (Object error, StackTrace stack) {
        debugPrint('Playback event: $error');
        _publish();
      },
    );
    player.playerStateStream.listen((_) => _publish());
  }

  final AudioPlayer player;

  void _updateMedia() {
    final state = player.sequenceState;
    final items = state.sequence
        .map((s) => s.tag)
        .whereType<MediaItem>()
        .toList();
    queue.add(items.length > _maxQueue ? const <MediaItem>[] : items);
    final tag = state.currentSource?.tag;
    final duration = player.duration;
    if (tag is MediaItem) {
      mediaItem.add(duration == null ? tag : tag.copyWith(duration: duration));
    } else {
      mediaItem.add(null);
    }
    _publish();
  }

  static const _maxQueue = 300;

  void refreshState() => _publish();

  void _publish() {
    if (PlaybackSession.instance.holding) {
      // An idle state would end the background service while the connection
      // is down, so report buffering until playback continues.
      playbackState.add(
        PlaybackState(
          processingState: AudioProcessingState.buffering,
          playing: true,
          controls: const [MediaControl.pause, MediaControl.stop],
          androidCompactActionIndices: const [0, 1],
          updatePosition: PlaybackSession.instance.position,
        ),
      );
      return;
    }
    final processing = player.processingState;
    final active = processing != ProcessingState.idle;
    final playing =
        active && player.playing && processing != ProcessingState.completed;
    final controls = <MediaControl>[
      if (player.hasPrevious) MediaControl.skipToPrevious,
      playing ? MediaControl.pause : MediaControl.play,
      if (player.hasNext) MediaControl.skipToNext,
      MediaControl.stop,
    ];
    playbackState.add(
      PlaybackState(
        processingState: switch (processing) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: playing,
        controls: active ? controls : const [],
        androidCompactActionIndices: active
            ? [for (var i = 0; i < controls.length && i < 3; i++) i]
            : const [],
        systemActions: active ? const {MediaAction.seek} : const {},
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: player.sequence.length > _maxQueue
            ? null
            : player.currentIndex,
      ),
    );
  }

  @override
  Future<void> play() async {
    if (player.processingState == ProcessingState.completed) {
      await player.seek(Duration.zero);
    }
    await player.play();
  }

  @override
  Future<void> pause() async {
    PlaybackSession.instance.remember();
    PlaybackSession.instance.cancelReconnect();
    await player.pause();
    _publish();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (player.hasNext) await player.seekToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    if (player.hasPrevious) await player.seekToPrevious();
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < player.sequenceState.sequence.length) {
      await player.seek(Duration.zero, index: index);
    }
  }

  @override
  Future<void> stop() async {
    PlaybackSession.instance.remember();
    PlaybackSession.instance.cancelReconnect();
    await player.stop();
    mediaItem.add(null);
    playbackState.add(
      PlaybackState(processingState: AudioProcessingState.idle),
    );
    await super.stop();
  }
}
