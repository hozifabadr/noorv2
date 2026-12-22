import 'dart:convert';

import 'package:flutter/services.dart';

/// Page starts for the 604-page Hafs Madinah Mushaf (Tanzil metadata).
class MushafIndex {
  MushafIndex(this.pages, this.juz);

  final List<(int, int)> pages;
  final List<(int, int)> juz;
  static const pageCount = 604;

  static final Future<MushafIndex> data = _load();

  static Future<MushafIndex> _load() async {
    final json = jsonDecode(
      await rootBundle.loadString('assets/data/mushaf_index.json'),
    ) as Map<String, dynamic>;
    List<(int, int)> read(String key) => [
      for (final entry in json[key] as List) (entry[0] as int, entry[1] as int),
    ];
    final index = MushafIndex(read('pages'), read('juz'));
    if (index.pages.length != pageCount || index.juz.length != 30) {
      throw const FormatException('Invalid Mushaf index');
    }
    return index;
  }

  int pageFor(int surah, [int ayah = 1]) {
    final goal = surah * 1000 + ayah;
    var low = 0;
    var high = pages.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      final start = pages[middle];
      if (start.$1 * 1000 + start.$2 <= goal) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low.clamp(1, pageCount).toInt();
  }

  int pageForJuz(int number) {
    final start = juz[number - 1];
    return pageFor(start.$1, start.$2);
  }

  static String imagePath(int page) =>
      'assets/mushaf/${page.toString().padLeft(3, '0')}.webp';
}
