import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

import '../data/repository.dart';
import '../data/rub.dart';
import 'audio.dart';
import 'daily_store.dart';

/// Measures how much of the Quran is heard, in quarters of a hizb, for the
/// listening ward. An ayah counts as its share of the quarter it is in.
class ListeningTracker {
  ListeningTracker._();
  static const _tick = Duration(milliseconds: 500);
  static Timer? _timer;

  /// The weight of every ayah, surah by surah.
  static List<List<double>> _weights = const [];

  static IndexedAudioSource? _source;
  static double _weight = 0;
  static Duration _position = Duration.zero;
  static Duration _length = Duration.zero;
  static double _unsaved = 0;
  static int _ticks = 0;
  static bool _heard = false;

  static void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(_tick, (_) => _watch());
    Repository.quran.then((quran) {
      final all = <double>[];
      final total = quran.fold<int>(0, (sum, s) => sum + s.verses.length);
      for (var r = 0; r < rubStarts.length; r++) {
        final end = r + 1 < rubStarts.length ? rubStarts[r + 1] : total + 1;
        final count = end - rubStarts[r];
        for (var i = 0; i < count; i++) {
          all.add(1 / count);
        }
      }
      var first = 0;
      _weights = [
        for (final surah in quran)
          all.sublist(first, first += surah.verses.length),
      ];
    });
  }

  /// The quarters a recitation holds; zero for anything else.
  static double _weigh(IndexedAudioSource source) {
    final tag = source.tag;
    // Every recitation is titled by its surah; other recordings are not.
    if (tag is! MediaItem || !tag.title.startsWith('سورة ')) return 0;
    // The silence between repeated ayat.
    if (source is UriAudioSource && source.uri.scheme == 'asset') return 0;
    final extras = tag.extras ?? const <String, dynamic>{};
    var surah = extras['surah'] as int?;
    if (surah == null) {
      // A saved recording of a whole surah is named by its number.
      final match = RegExp(r'/(\d{3})\.mp3').firstMatch(tag.id);
      surah = match == null ? null : int.parse(match[1]!);
    }
    if (surah == null || surah < 1 || surah > _weights.length) return 0;
    final ayat = _weights[surah - 1];
    final one = extras['ayah'] as int?;
    final from = one ?? extras['from'] as int? ?? 1;
    final to = one ?? extras['to'] as int? ?? ayat.length;
    var sum = 0.0;
    for (var a = from; a <= to && a <= ayat.length; a++) {
      if (a >= 1) sum += ayat[a - 1];
    }
    return sum;
  }

  static void _count(Duration heard) {
    if (_weight <= 0 || _length <= Duration.zero || heard <= Duration.zero) {
      return;
    }
    _unsaved +=
        _weight * (heard.inMilliseconds / _length.inMilliseconds).clamp(0, 1);
    _heard = true;
  }

  static Future<void> _watch() async {
    final player = QuranAudio.player;
    final state = player.processingState;
    final playing = player.playing && player.volume > 0;
    if (playing &&
        (state == ProcessingState.ready ||
            state == ProcessingState.completed)) {
      final source = player.sequenceState.currentSource;
      final length = player.duration;
      if (source != null && length != null) {
        final position = player.position;
        // Anything longer than this between two looks is a skip.
        final step = _tick * (3 * player.speed);
        if (!identical(source, _source)) {
          // The end of the file before, and the start of this one.
          final rest = _length - _position;
          if (rest <= step) _count(rest);
          _source = source;
          _weight = _weigh(source);
          _length = length;
          if (position <= step) _count(position);
        } else {
          _length = length;
          final moved = position - _position;
          if (moved <= step) _count(moved);
        }
        _position = position;
      }
    }
    final stopped = !playing || state == ProcessingState.completed;
    // Saved every five seconds, and when listening stops.
    if (_unsaved > 0 && (stopped || ++_ticks >= 10)) {
      final amount = _unsaved;
      _unsaved = 0;
      _ticks = 0;
      await DailyStore.instance.addListened(amount);
    }
    if (stopped && _heard) {
      _heard = false;
      DailyStore.instance.listeningStopped();
    }
  }
}
