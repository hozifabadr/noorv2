import 'dart:convert';

import 'package:flutter/services.dart';

class Surah {
  Surah.fromJson(Map<String, dynamic> j)
    : id = j['id'] as int,
      name = j['name'] as String,
      meccan = j['type'] == 'meccan',
      verses = List<String>.from(j['verses'] as List);

  final int id;
  final String name;
  final bool meccan;
  final List<String> verses;
}

class Dhikr {
  Dhikr.fromJson(Map<String, dynamic> j)
    : text = j['text'] as String,
      count = j['count'] as int,
      note = j['note'] as String,
      source = j['source'] as String;

  final String text;
  final int count;
  final String note;
  final String source;
}

class DhikrCategory {
  DhikrCategory.fromJson(Map<String, dynamic> j)
    : title = j['title'] as String,
      items = [
        for (final i in j['items'] as List)
          Dhikr.fromJson(i as Map<String, dynamic>),
      ];

  final String title;
  final List<Dhikr> items;
}

class Lesson {
  Lesson.fromJson(Map<String, dynamic> j)
    : title = j['title'] as String,
      body = j['body'] as String;

  final String title;
  final String body;
}

class Section {
  Section.fromJson(Map<String, dynamic> j)
    : title = j['section'] as String,
      lessons = [
        for (final l in j['lessons'] as List)
          Lesson.fromJson(l as Map<String, dynamic>),
      ];

  final String title;
  final List<Lesson> lessons;
}

class Video {
  Video.fromJson(Map<String, dynamic> j)
    : section = j['section'] as String,
      title = j['title'] as String,
      url = j['url'] as String;

  final String section;
  final String title;
  final String url;
}

class SheikhLesson {
  SheikhLesson.fromJson(Map<String, dynamic> j)
    : title = j['title'] as String,
      url = j['url'] as String;

  final String title;
  final String url;
}

class Sheikh {
  Sheikh.fromJson(Map<String, dynamic> j)
    : name = j['name'] as String,
      lessons = [
        for (final l in j['lessons'] as List)
          SheikhLesson.fromJson(l as Map<String, dynamic>),
      ];

  final String name;
  final List<SheikhLesson> lessons;
}

/// كل المحتوى المكتوب محفوظ داخل التطبيق ويعمل بدون إنترنت.
class Repository {
  static Future<List<dynamic>> _list(String name) async =>
      jsonDecode(await rootBundle.loadString('assets/data/$name'))
          as List<dynamic>;

  static Future<List<T>> _load<T>(
    String name,
    T Function(Map<String, dynamic>) parse,
  ) async => [
    for (final e in await _list(name)) parse(e as Map<String, dynamic>),
  ];

  static final Future<List<Sheikh>> sheikhs = _load(
    'sheikhs.json',
    Sheikh.fromJson,
  );
  static final Future<List<Surah>> quran = _load('quran.json', Surah.fromJson);
  static final Future<List<DhikrCategory>> adhkar = _load(
    'adhkar.json',
    DhikrCategory.fromJson,
  );
  static final Future<List<Section>> learn = _load(
    'learn.json',
    Section.fromJson,
  );
  static final Future<List<String>> nawawi = _list('nawawi.json')
      .then(List<String>.from);
  static final Future<List<Video>> videos = _load(
    'videos.json',
    Video.fromJson,
  ).then((v) => v.where((e) => e.url.isNotEmpty).toList());
}
