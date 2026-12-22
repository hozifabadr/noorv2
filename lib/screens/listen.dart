import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../data/repository.dart';
import '../services/audio.dart';
import 'common.dart';

class ListenScreen extends StatefulWidget {
  const ListenScreen({super.key});

  @override
  State<ListenScreen> createState() => _ListenScreenState();
}

class _ListenScreenState extends State<ListenScreen> {
  late final Future<List<Reciter>> _reciters = QuranAudio.fetchReciters();
  RecitationType _type = RecitationType.murattal;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الاستماع للقرآن')),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: Loader<List<Reciter>>(
        future: _reciters,
        builder: (reciters) {
          final groups = <String, List<Reciter>>{};
          final query = normalizeArabic(_query);
          for (final r in reciters) {
            if (r.type != _type || !normalizeArabic(r.name).contains(query)) {
              continue;
            }
            groups.putIfAbsent(r.name, () => []).add(r);
          }
          final names = groups.keys.toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: SegmentedButton<RecitationType>(
                  segments: [
                    for (final type in RecitationType.values)
                      ButtonSegment(value: type, label: Text(type.label)),
                  ],
                  showSelectedIcon: false,
                  selected: {_type},
                  onSelectionChanged: (values) =>
                      setState(() => _type = values.first),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'ابحث عن قارئ',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ),
              Expanded(
                child: names.isEmpty
                    ? const Center(
                        child: Text('لا توجد تلاوات بهذا الاسم في هذا القسم'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        itemCount: names.length,
                        itemBuilder: (context, i) {
                          final name = names[i];
                          final editions = groups[name]!;
                          final featured = QuranAudio.rank(name) < 7;
                          return Card(child: ListTile(
                            leading: CircleAvatar(
                              child: Icon(
                                featured ? Icons.headphones : Icons.mic_none,
                              ),
                            ),
                            title: Text(name),
                            subtitle: Text(
                              editions.length == 1
                                  ? editions.first.moshaf
                                  : '${editions.length} تسجيلات وروايات',
                            ),
                            trailing: const Icon(
                              Icons.arrow_forward_ios,
                              size: 14,
                            ),
                            onTap: () => open(
                              context,
                              editions.length == 1
                                  ? ReciterScreen(reciter: editions.first)
                                  : ReciterEditionsScreen(
                                      name: name,
                                      editions: editions,
                                    ),
                            ),
                          ));
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ReciterEditionsScreen extends StatelessWidget {
  const ReciterEditionsScreen({
    super.key,
    required this.name,
    required this.editions,
  });

  final String name;
  final List<Reciter> editions;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(name)),
        bottomNavigationBar: const SafeArea(child: MiniPlayer()),
        body: ListView(
          children: [
            for (final edition in editions)
              ListTile(
                leading: const Icon(Icons.library_music_outlined),
                title: Text(edition.moshaf),
                subtitle:
                    Text('${edition.surahs.length} سورة · ${edition.source}'),
                onTap: () => open(context, ReciterScreen(reciter: edition)),
              ),
          ],
        ),
      );
}

class ReciterScreen extends StatelessWidget {
  const ReciterScreen({super.key, required this.reciter});

  final Reciter reciter;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(reciter.name)),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: Loader<List<Surah>>(
        future: Repository.quran,
        builder: (quran) {
          final names = {for (final s in quran) s.id: s.name};
          return ListView.builder(
            itemCount: reciter.surahs.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return ListTile(
                  title: Text(reciter.moshaf),
                  subtitle: Text(
                    '${reciter.surahs.length} سورة · ${reciter.source} · يحتاج إنترنت',
                  ),
                );
              }
              final id = reciter.surahs[i - 1];
              return ListTile(
                leading: CircleAvatar(child: Text('$id')),
                title: Text('سورة ${names[id]}'),
                trailing: const Icon(Icons.play_arrow),
                onTap: () async {
                  try {
                    await QuranAudio.play(reciter, id, names);
                  } on PlayerInterruptedException {
                    // المستخدم اختار سورة أخرى أثناء التحميل.
                  } catch (_) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'تعذر تشغيل التلاوة، تحقق من اتصال الإنترنت',
                        ),
                      ),
                    );
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}

/// شريط التشغيل السفلي، يظهر فقط عند وجود تلاوة.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = QuranAudio.player;
    return StreamBuilder<SequenceState>(
      stream: player.sequenceStateStream,
      builder: (context, snap) {
        final item = snap.data?.currentSource?.tag as MediaItem?;
        if (item == null) return const SizedBox.shrink();
        return Material(
          color: Theme.of(context).colorScheme.primaryContainer,
          elevation: 0,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const PlaybackSeekBar(),
            ListTile(
            title:
                Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(item.artist ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                IconButton(
                  tooltip: 'السورة السابقة',
                  icon: const Icon(Icons.skip_previous),
                  onPressed: player.hasPrevious ? player.seekToPrevious : null,
                ),
                StreamBuilder<PlayerState>(
                  stream: player.playerStateStream,
                  builder: (_, s) {
                    final state = s.data;
                    final playing = state?.playing ?? false;
                    if (state?.processingState == ProcessingState.completed) {
                      return IconButton(
                        tooltip: 'إعادة التشغيل',
                        icon: const Icon(Icons.replay),
                        onPressed: () async {
                          await player.seek(Duration.zero);
                          await player.play();
                        },
                      );
                    }
                    return IconButton(
                      tooltip: playing ? 'إيقاف مؤقت' : 'تشغيل',
                      icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                      onPressed: playing ? player.pause : player.play,
                    );
                  },
                ),
                IconButton(
                  tooltip: 'السورة التالية',
                  icon: const Icon(Icons.skip_next),
                  onPressed: player.hasNext ? player.seekToNext : null,
                ),
              ],
            ),
          ),
          ]),
        );
      },
    );
  }
}

class PlaybackSeekBar extends StatelessWidget {
  const PlaybackSeekBar({super.key});
  String stamp(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final player = QuranAudio.player;
    return StreamBuilder<Duration?>(stream: player.durationStream, builder: (context, duration) {
      final total = duration.data ?? Duration.zero;
      return StreamBuilder<Duration>(stream: player.positionStream, builder: (context, position) {
        final max = total.inMilliseconds.toDouble();
        final value = (position.data ?? Duration.zero).inMilliseconds.toDouble().clamp(0.0, max).toDouble();
        return Directionality(textDirection: TextDirection.ltr, child: Row(children: [
          const SizedBox(width: 12), Text(stamp(Duration(milliseconds: value.toInt()))),
          Expanded(child: Slider(value: value, max: max > 0 ? max : 1.0,
            onChanged: max > 0 ? (v) => player.seek(Duration(milliseconds: v.toInt())) : null)),
          Text(stamp(total)), const SizedBox(width: 12),
        ]));
      });
    });
  }
}
