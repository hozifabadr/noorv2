import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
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
  static const _album = 'الابتهالات والمدائح • نور';
  static StreamSubscription<SequenceState>? _keeping;

  /// Saves every ibtihal that is heard, also those the list moves on to.
  static void _keepHeard() {
    _keeping ??= QuranAudio.player.sequenceStateStream.listen((state) {
      final tag = state.currentSource?.tag;
      if (tag is! MediaItem || tag.album != _album) return;
      final uri = Uri.parse(tag.id);
      final downloads = QuranDownloads.instance;
      if (downloads.isDownloaded(uri)) return;
      // A failure just means it is saved another time.
      downloads.download(uri).catchError((Object error) {
        debugPrint('Devotional download: $error');
      });
    });
  }

  static final Future<List<DevotionalTrack>> data = _load();
  static Future<List<DevotionalTrack>> _load() async {
    final raw = jsonDecode(await rootBundle.loadString('assets/data/devotional.json')) as List;
    return [for (final item in raw) DevotionalTrack.fromJson(item as Map<String, dynamic>)];
  }

  static Future<void> play(List<DevotionalTrack> collection, DevotionalTrack track) async {
    final downloads = QuranDownloads.instance;
    await downloads.init();
    await Reminders.instance.requestMediaPermissionOnce();
    final index = collection.indexWhere((item) => item.uri == track.uri);
    if (index < 0) throw StateError('التسجيل غير موجود');
    final sources = <AudioSource>[];
    for (final item in collection) {
      final tag = MediaItem(
        id: item.uri.toString(), title: item.title,
        artist: item.artist, album: _album,
      );
      // Recordings are not bundled: the saved copy, or else the network.
      final file = downloads.localFile(item.uri);
      sources.add(file == null
          ? AudioSource.uri(item.uri, tag: tag)
          : AudioSource.file(file.path, tag: tag));
    }
    await QuranAudio.player.setAudioSources(sources, initialIndex: index);
    _keepHeard();
    await QuranAudio.handler.play();
  }
}

/// The sheikhs, each opening their own recordings.
class DevotionalArtists extends StatelessWidget {
  const DevotionalArtists({super.key});

  @override
  Widget build(BuildContext context) => Loader<List<DevotionalTrack>>(
    future: DevotionalCatalog.data,
    builder: (all) {
      final groups = <String, List<DevotionalTrack>>{};
      for (final track in all) {
        groups.putIfAbsent(track.artist, () => []).add(track);
      }
      return ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final entry in groups.entries)
            Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.mic_none)),
              title: Text(entry.key),
              subtitle: Text('عدد التسجيلات: ${entry.value.length}'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => open(context, DevotionalScreen(artist: entry.key)),
            )),
        ],
      );
    },
  );
}

class DevotionalScreen extends StatefulWidget {
  const DevotionalScreen({super.key, required this.artist});
  final String artist;

  @override
  State<DevotionalScreen> createState() => _DevotionalScreenState();
}

class _DevotionalScreenState extends State<DevotionalScreen> {
  String category = 'الكل';
  bool savedOnly = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.artist),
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
          final tracks = all.where((t) =>
            t.artist == widget.artist &&
            (category == 'الكل' || t.category == category) &&
            (!savedOnly || QuranDownloads.instance.isDownloaded(t.uri))).toList();
          return Column(children: [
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
