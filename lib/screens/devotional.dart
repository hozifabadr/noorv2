import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../services/audio.dart';
import '../services/downloads.dart';
import '../services/reminders.dart';
import 'common.dart';
import 'listen.dart';

class DevotionalTrack {
  const DevotionalTrack(this.title, this.artist, this.category, this.uri, this.source);
  final String title, artist, category, source;
  final Uri uri;
  factory DevotionalTrack.fromJson(Map<String, dynamic> data) => DevotionalTrack(
    data['title'] as String,
    data['artist'] as String,
    data['category'] as String,
    Uri.parse(data['url'] as String),
    data['source'] as String,
  );
}

class DevotionalCatalog {
  static final Future<List<DevotionalTrack>> data = _load();
  static Future<List<DevotionalTrack>> _load() async {
    final raw = jsonDecode(await rootBundle.loadString('assets/data/devotional.json')) as List;
    return [for (final item in raw) DevotionalTrack.fromJson(item as Map<String, dynamic>)];
  }

  static Future<void> play(List<DevotionalTrack> collection, DevotionalTrack track) async {
    final downloads = QuranDownloads.instance;
    await downloads.init();
    await Reminders.instance.requestMediaPermissionOnce();
    final offline = downloads.isDownloaded(track.uri);
    final playlist = offline
        ? collection.where((item) => downloads.isDownloaded(item.uri)).toList()
        : collection;
    final index = playlist.indexWhere((item) => item.uri == track.uri);
    if (index < 0) throw StateError('التسجيل غير موجود');
    final sources = <AudioSource>[];
    for (final item in playlist) {
      final local = downloads.localFile(item.uri);
      final tag = MediaItem(
        id: item.uri.toString(), title: item.title,
        artist: item.artist, album: 'الابتهالات والمدائح • نور',
      );
      sources.add(local != null
        ? AudioSource.file(local.path, tag: tag)
        : AudioSource.uri(item.uri, tag: tag));
    }
    await QuranAudio.player.setAudioSources(sources, initialIndex: index);
    await QuranAudio.handler.play();
  }
}

class DevotionalScreen extends StatefulWidget {
  const DevotionalScreen({super.key});

  @override
  State<DevotionalScreen> createState() => _DevotionalScreenState();
}

class _DevotionalScreenState extends State<DevotionalScreen> {
  String artist = 'الكل';
  String category = 'الكل';
  bool savedOnly = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('الابتهالات والمدائح'),
      actions: [
        IconButton(
          tooltip: savedOnly ? 'عرض كل التسجيلات' : 'التسجيلات المحملة',
          icon: Icon(savedOnly ? Icons.download_done : Icons.download_outlined),
          onPressed: () => setState(() => savedOnly = !savedOnly),
        ),
      ],
    ),
    bottomNavigationBar: const SafeArea(child: MiniPlayer()),
    body: Loader<List<DevotionalTrack>>(
      future: DevotionalCatalog.data,
      builder: (all) => AnimatedBuilder(
        animation: QuranDownloads.instance,
        builder: (context, _) {
          final artists = ['الكل', ...all.map((t) => t.artist).toSet()];
          final tracks = all.where((t) =>
            (artist == 'الكل' || t.artist == artist) &&
            (category == 'الكل' || t.category == category) &&
            (!savedOnly || QuranDownloads.instance.isDownloaded(t.uri))).toList();
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: DropdownButtonFormField<String>(
                initialValue: artist,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'المبتهل', prefixIcon: Icon(Icons.mic_none)),
                items: [for (final name in artists) DropdownMenuItem(value: name, child: Text(name))],
                onChanged: (v) { if (v != null) setState(() => artist = v); },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'الكل', label: Text('الكل')),
                  ButtonSegment(value: 'ابتهال', label: Text('ابتهالات')),
                  ButtonSegment(value: 'مديح', label: Text('مدائح')),
                ],
                selected: {category},
                showSelectedIcon: false,
                onSelectionChanged: (values) => setState(() => category = values.first),
              ),
            ),
            Expanded(child: tracks.isEmpty
              ? Center(child: Text(savedOnly ? 'لا توجد تسجيلات محملة' : 'لا توجد تسجيلات هنا'))
              : ListView.builder(
                itemCount: tracks.length,
                itemBuilder: (context, i) {
                  final track = tracks[i];
                  return RecordingTile(
                    key: ValueKey(track.uri), uri: track.uri,
                    title: track.title,
                    subtitle: '${track.artist} · ${track.category}',
                    onPlay: () => DevotionalCatalog.play(tracks, track),
                  );
                },
              )),
          ]);
        },
      ),
    ),
  );
}
