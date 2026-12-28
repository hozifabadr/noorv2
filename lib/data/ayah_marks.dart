import 'dart:convert';

import 'package:flutter/services.dart';

import '../services/mushaf_images.dart';
import 'repository.dart';

/// Where each ayah ends on the page images of one edition, found from the
/// round end-of-ayah marks. It turns a tap on a page into an ayah. The two
/// editions do not break every page at the same ayah, so each has its own.
class AyahMarks {
  AyahMarks(this.width, this.height, this.pages) {
    var before = 0;
    for (final page in pages) {
      _before.add(before);
      before += page.length;
    }
  }

  factory AyahMarks.parse(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    return AyahMarks(json['width'] as int, json['height'] as int, [
      for (final page in json['pages'] as List)
        [for (final m in page as List) ((m as List)[0] as int, m[1] as int)],
    ]);
  }

  final int width, height;

  /// The marks of each page in reading order: down, then right to left.
  final List<List<(int, int)>> pages;
  final List<int> _before = [];

  static final Map<MushafEdition, Future<AyahMarks>> _cache = {};

  static Future<AyahMarks> load(MushafEdition edition) => _cache[edition] ??=
      rootBundle
          .loadString('assets/data/ayah_marks_${edition.name}.json')
          .then(AyahMarks.parse);

  /// The position, counted from the start of the Quran, of the ayah under a
  /// point given as fractions of the page image. Null away from the text.
  int? ayahAt(int page, double fx, double fy) {
    if (fx < 0.02 || fx > 0.98 || fy < 0.03) return null;
    final marks = pages[page - 1];
    final x = fx * width;
    final y = fy * height;
    // Half a line of text; the first two pages are set closer together.
    var half = height / (height > 1500 ? 40 : 32);
    for (var i = 1; i < marks.length; i++) {
      final gap = marks[i].$2 - marks[i - 1].$2;
      if (gap > 0 && gap / 2 < half) half = gap / 2;
    }
    const markHalfWidth = 36;
    for (var i = 0; i < marks.length; i++) {
      final (markX, markY) = marks[i];
      if (markY > y + half ||
          ((markY - y).abs() <= half && markX <= x + markHalfWidth)) {
        return _before[page - 1] + i;
      }
    }
    // The end of a page is always the end of an ayah: nothing follows.
    return null;
  }

  /// The positions of every ayah on [page].
  List<int> onPage(int page) => [
        for (var i = 0; i < pages[page - 1].length; i++) _before[page - 1] + i,
      ];

  static (Surah, int) verse(List<Surah> quran, int position) {
    var left = position;
    for (final surah in quran) {
      if (left < surah.verses.length) return (surah, left + 1);
      left -= surah.verses.length;
    }
    throw RangeError.index(position, quran, 'position');
  }
}
