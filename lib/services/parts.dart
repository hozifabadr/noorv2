import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/mushaf.dart';
import '../data/repository.dart';
import '../data/rub.dart';
import 'audio.dart';
import 'ayah_reciters.dart';
import 'downloads.dart';
import 'reminders.dart';

/// A sheikh who can be heard by juz or by quarter: either one file per ayah
/// (EveryAyah), or whole-surah files with published ayah times (MP3Quran).
class PartReciter {
  const PartReciter.ayat(AyahReciter this.ayah)
      : surah = null,
        read = null;
  const PartReciter.timed(Reciter this.surah, int this.read) : ayah = null;

  final AyahReciter? ayah;
  final Reciter? surah;
  final int? read;

  String get name => ayah?.name ?? surah!.name;
  String get moshaf => ayah?.style ?? surah!.moshaf;
  String get id => ayah?.id ?? 'mp3q$read';
  RecitationType get type => ayah == null
      ? surah!.type!
      : RecitationType.fromLabel(ayah!.style) ?? RecitationType.murattal;
}

/// One stretch of a surah inside a juz or a quarter.
typedef Span = ({Surah surah, int first, int last});

class PartAudio {
  static String _folder(String url) => url
      .toLowerCase()
      .replaceFirst(RegExp(r'^https?://(www\.)?'), '')
      .replaceFirst(RegExp(r'/+$'), '');

  static Future<String> _get(Uri uri, String key) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(key);
    if (saved != null) return saved;
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw StateError('تعذر الاتصال بالمصدر');
    final body = utf8.decode(response.bodyBytes);
    if (jsonDecode(body) is! List) throw const FormatException('Not a list');
    await prefs.setString(key, body);
    return body;
  }

  /// Surah reciters whose ayah times are published. Only Hafs: juz borders
  /// are given in its ayah numbering.
  static Future<List<PartReciter>> timed(List<Reciter> reciters) async {
    final rows = jsonDecode(await _get(
        Uri.https('mp3quran.net', '/api/v3/ayat_timing/reads'),
        'timingReads')) as List;
    final reads = {
      for (final row in rows)
        _folder('${row['folder_url']}'): int.parse('${row['id']}'),
    };
    return [
      for (final r in reciters)
        if (r.moshaf.contains('حفص') && reads[_folder(r.server)] != null)
          PartReciter.timed(r, reads[_folder(r.server)]!),
    ];
  }

  static List<PartReciter> get ayahReciters =>
      [for (final r in AyahReciter.all) PartReciter.ayat(r)];

  /// Start and end, in milliseconds, of every ayah of a surah.
  static Future<Map<int, (int, int)>> _times(int read, int surah) async {
    final rows = jsonDecode(await _get(
        Uri.https('mp3quran.net', '/api/v3/ayat_timing',
            {'surah': '$surah', 'read': '$read'}),
        'timing-$read-$surah')) as List;
    return {
      for (final row in rows)
        int.parse('${row['ayah']}'): (
          num.parse('${row['start_time']}').toInt(),
          num.parse('${row['end_time']}').toInt()
        ),
    };
  }

  /// The surah stretches of juz or quarter [number] (from 1).
  static List<Span> spans(
      MushafIndex index, List<Surah> quran, bool quarters, int number) {
    final ayat = quarters
        ? QuranAudio.rubAyat(quran, number, 1)
        : QuranAudio.juzAyat(index, quran, number, number);
    final result = <Span>[];
    for (final (surah, ayah) in ayat) {
      if (result.isNotEmpty && result.last.surah.id == surah.id) {
        result.last = (surah: surah, first: result.last.first, last: ayah);
      } else {
        result.add((surah: surah, first: ayah, last: ayah));
      }
    }
    return result;
  }

  static int total(bool quarters) => quarters ? rubStarts.length : 30;

  static String title(bool quarters, int number) {
    if (!quarters) return 'الجزء $number';
    const names = ['الأول', 'الثاني', 'الثالث', 'الرابع'];
    final hizb = (number - 1) ~/ 4 + 1;
    return 'الحزب $hizb · الربع ${names[(number - 1) % 4]}';
  }

  /// The files a juz or quarter is made of.
  static List<Uri> files(PartReciter reciter, List<Span> spans) => [
        for (final span in spans)
          if (reciter.ayah != null)
            for (var a = span.first; a <= span.last; a++)
              reciter.ayah!.urlFor(span.surah.id, a)
          else
            reciter.surah!.urlFor(span.surah.id),
      ];

  static String setKey(PartReciter reciter, bool quarters) =>
      '${reciter.id}-${quarters ? 'q' : 'j'}';

  /// Plays [count] ajza or quarters starting at [from], then stops.
  static Future<void> play(
      PartReciter reciter, bool quarters, int from, int count) async {
    final index = await MushafIndex.data;
    final quran = await Repository.quran;
    final downloads = QuranDownloads.instance;
    await downloads.init();
    await Reminders.instance.requestMediaPermissionOnce();
    final set = setKey(reciter, quarters);
    final sources = <AudioSource>[];
    for (var n = from; n < from + count && n <= total(quarters); n++) {
      final name = title(quarters, n);
      for (final span in spans(index, quran, quarters, n)) {
        MediaItem tag(String id, String what, int first, int last) =>
            MediaItem(
              id: id,
              title: 'سورة ${span.surah.name} · $what',
              album: name,
              artist: '${reciter.name} · $name',
              artUri: QuranAudio.artwork,
              extras: {
                'set': set,
                'unit': n,
                'surah': span.surah.id,
                'from': first,
                'to': last,
              },
            );
        UriAudioSource source(Uri uri, MediaItem item) {
          final file = downloads.localFile(uri);
          return AudioSource.uri(file == null ? uri : Uri.file(file.path),
              tag: item);
        }

        if (reciter.ayah != null) {
          for (var a = span.first; a <= span.last; a++) {
            final uri = reciter.ayah!.urlFor(span.surah.id, a);
            sources.add(source(uri, tag(uri.toString(), 'الآية $a', a, a)));
          }
        } else {
          final uri = reciter.surah!.urlFor(span.surah.id);
          final times = await _times(reciter.read!, span.surah.id);
          final whole = span.last == span.surah.verses.length;
          final start = span.first == 1 ? 0 : times[span.first]?.$1;
          final end = whole ? null : times[span.last]?.$2;
          if (start == null || (!whole && (end == null || end <= start))) {
            throw StateError('توقيت الآيات غير متاح لهذه السورة عند هذا القارئ');
          }
          // The fragment keeps the part apart from the whole surah.
          final item = tag('$uri#$set-$n',
              'الآيات ${span.first}–${span.last}', span.first, span.last);
          sources.add(ClippingAudioSource(
            child: source(uri, item),
            start: Duration(milliseconds: start),
            end: end == null ? null : Duration(milliseconds: end),
            tag: item,
          ));
        }
      }
    }
    await QuranAudio.player.setSpeed(1.0);
    await QuranAudio.player.setLoopMode(LoopMode.off);
    await QuranAudio.player.setShuffleModeEnabled(false);
    await QuranAudio.player.setAudioSources(sources, initialIndex: 0);
    // play() completes only when playback ends.
    QuranAudio.handler.play();
  }
}
