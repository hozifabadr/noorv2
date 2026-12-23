import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum HadithCollection {
  bukhari('صحيح البخاري', 7481),
  muslim('صحيح مسلم', 7733);

  const HadithCollection(this.title, this.count);
  final String title;
  final int count;
}

/// Normalization is for search only. The original text is never changed.
String normalizeHadithSearch(String text) => text
    .replaceAll(RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u0640\u06D6-\u06ED]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
      final c = m[0]!.codeUnitAt(0);
      return (c >= 0x06F0 ? c - 0x06F0 : c - 0x0660).toString();
    })
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class HadithRecord {
  HadithRecord(Map<String, dynamic> json, this.book, this.chapter)
      : id = json['id'] as String,
        numbers = List<String>.from(json['numbers'] as List),
        standard = json['standard']?.toString(),
        text = json['text'] as String {
    searchText = normalizeHadithSearch('$book $chapter $text');
  }
  final String id, book, chapter, text;
  final List<String> numbers;
  final String? standard;
  late final String searchText;

  String get reference {
    if (standard != null && standard!.isNotEmpty) return 'حديث $standard · ترقيم عبد الباقي';
    return numbers.isEmpty ? 'نص غير مرقم في الطبعة' : 'حديث ${numbers.join('، ')}';
  }

  bool matches(String normalized) {
    if (RegExp(r'^\d+$').hasMatch(normalized)) {
      return standard != null ? standard!.split('/').contains(normalized) : numbers.contains(normalized);
    }
    return normalized.split(' ').every(searchText.contains);
  }
}

class HadithChapter {
  HadithChapter(Map<String, dynamic> json, String book)
      : title = json['title'] as String {
    hadiths = (json['hadiths'] as List).map((h) =>
        HadithRecord(h as Map<String, dynamic>, book, title)).toList(growable: false);
  }
  final String title;
  late final List<HadithRecord> hadiths;
}

class HadithBook {
  HadithBook(Map<String, dynamic> json)
      : id = json['id'] as int, title = json['title'] as String {
    chapters = (json['chapters'] as List).map((c) =>
        HadithChapter(c as Map<String, dynamic>, title)).toList(growable: false);
  }
  final int id;
  final String title;
  late final List<HadithChapter> chapters;
  int get count => chapters.fold<int>(0, (total, c) => total + c.hadiths.length);
}

class HadithLibrary {
  HadithLibrary._(this.edition, this.books, this.records);
  final String edition;
  final List<HadithBook> books;
  final List<HadithRecord> records;

  static final _cache = <HadithCollection, Future<HadithLibrary>>{};

  static Future<HadithLibrary> load(HadithCollection collection) =>
      _cache.putIfAbsent(collection, () async {
        try {
          final json = await rootBundle.loadString('assets/data/hadith_${collection.name}.json');
          final result = await compute(_parse, json);
          if (result.records.length != collection.count) {
            throw const FormatException('Unexpected hadith count');
          }
          return result;
        } catch (_) {
          _cache.remove(collection);
          rethrow;
        }
      });

  static HadithLibrary _parse(String text) {
    final data = jsonDecode(text) as Map<String, dynamic>;
    final books = (data['books'] as List).map((b) =>
        HadithBook(b as Map<String, dynamic>)).toList(growable: false);
    final records = [
      for (final book in books)
        for (final chapter in book.chapters) ...chapter.hadiths,
    ];
    return HadithLibrary._(data['edition'] as String, books, records);
  }

  List<HadithRecord> search(String input) {
    final normalized = normalizeHadithSearch(input);
    if (normalized.isEmpty) return const [];
    return records.where((record) => record.matches(normalized)).toList(growable: false);
  }
}
