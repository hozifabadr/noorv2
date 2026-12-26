import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';

import '../data/repository.dart';
import '../services/audio.dart';
import '../data/rub.dart';
import '../services/downloads.dart';
import '../services/session.dart';
import '../services/ayah_reciters.dart';
import '../services/settings.dart';
import 'devotional.dart';
import 'common.dart';
import 'playlists.dart' as playlist_ui;

class ListenScreen extends StatefulWidget {
  const ListenScreen({super.key});

  @override
  State<ListenScreen> createState() => _ListenScreenState();
}

class _ListenScreenState extends State<ListenScreen> {
  late final Future<List<Reciter>> _reciters = QuranAudio.fetchReciters();
  RecitationType _type = RecitationType.muallim;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
      appBar: AppBar(
        title: const Text('الاستماع'),
        bottom: const TabBar(tabs: [
          Tab(icon: Icon(Icons.headphones), text: 'السور'),
          Tab(icon: Icon(Icons.auto_stories_outlined), text: 'أجزاء وأرباع'),
          Tab(icon: Icon(Icons.mic_none), text: 'الابتهالات'),
        ]),
        actions: [
          IconButton(
            tooltip: 'قوائم التشغيل',
            icon: const Icon(Icons.queue_music),
            onPressed: () => open(context, const playlist_ui.PlaylistsScreen()),
          ),
          IconButton(
            tooltip: 'التحميلات',
            icon: const Icon(Icons.download_done),
            onPressed: () => open(context, DownloadedAudioScreen(reciters: _reciters)),
          ),
        ],
      ),
      body: TabBarView(children: [
      Loader<List<Reciter>>(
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
      const _RangePicker(),
      const DevotionalArtists(),
      ]),
    ));
  }
}

/// Listen by ajza or by quarters of a hizb.
class _RangePicker extends StatefulWidget {
  const _RangePicker();
  @override
  State<_RangePicker> createState() => _RangePickerState();
}

class _RangePickerState extends State<_RangePicker>
    with AutomaticKeepAliveClientMixin {
  bool quarters = false;
  int from = 1, to = 1;
  int juz = 1, quarter = 1, count = 1;
  AyahReciter reciter = Settings.favoriteAyahReciter.value;
  bool loading = false;
  String? error;

  @override
  bool get wantKeepAlive => true;

  /// Number of the chosen starting quarter, 1..240.
  int get first => (juz - 1) * 8 + quarter;

  Future<void> _play() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (quarters) {
        await QuranAudio.playRub(reciter, first, count);
      } else {
        await QuranAudio.playJuz(reciter, from, to);
      }
    } on PlayerInterruptedException {
      // A different recording was selected while loading.
    } catch (_) {
      if (mounted) {
        setState(() => error = 'تعذر التشغيل. تحقق من الاتصال بالإنترنت.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget _pick(String label, int value, int length, String Function(int) text,
          ValueChanged<int> changed) =>
      DropdownButtonFormField<int>(
        key: ValueKey('$label-$value'),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
            labelText: label, border: const OutlineInputBorder()),
        items: [
          for (var i = 1; i <= length; i++)
            DropdownMenuItem(value: i, child: Text(text(i))),
        ],
        onChanged: (v) {
          if (v != null) changed(v);
        },
      );

  String _quarterName(int q) {
    final hizb = (juz - 1) * 2 + (q - 1) ~/ 4 + 1;
    const names = ['الأول', 'الثاني', 'الثالث', 'الرابع'];
    return 'الحزب $hizb · الربع ${names[(q - 1) % 4]}';
  }

  Widget _startsAt() => FutureBuilder<List<Surah>>(
        future: Repository.quran,
        builder: (context, snapshot) {
          final quran = snapshot.data;
          if (quran == null) return const SizedBox.shrink();
          final (surah, ayah) = QuranAudio.rubAyat(quran, first, 1).first;
          return Card(
            child: ListTile(
              title: Text('يبدأ من سورة ${surah.name}، الآية $ayah'),
              subtitle: Text(surah.verses[ayah - 1],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: 'AmiriQuran')),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final most = rubStarts.length - first + 1;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('أجزاء')),
            ButtonSegment(value: true, label: Text('أرباع')),
          ],
          selected: {quarters},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() => quarters = v.first),
        ),
        const SizedBox(height: 16),
        if (!quarters) ...[
          Row(children: [
            Expanded(
                child: _pick('من', from, 30, (i) => 'الجزء $i', (v) => setState(() {
                      from = v;
                      if (to < v) to = v;
                    }))),
            const SizedBox(width: 12),
            Expanded(
                child: _pick('إلى', to, 30, (i) => 'الجزء $i', (v) => setState(() {
                      to = v;
                      if (from > v) from = v;
                    }))),
          ]),
          const SizedBox(height: 8),
          Text('عدد الأجزاء: ${to - from + 1}'),
        ] else ...[
          _pick('الجزء', juz, 30, (i) => 'الجزء $i', (v) => setState(() {
                juz = v;
                count = count.clamp(1, rubStarts.length - first + 1).toInt();
              })),
          const SizedBox(height: 12),
          _pick('البداية', quarter, 8, _quarterName, (v) => setState(() {
                quarter = v;
                count = count.clamp(1, rubStarts.length - first + 1).toInt();
              })),
          const SizedBox(height: 8),
          Row(children: [
            const Expanded(child: Text('عدد الأرباع')),
            IconButton.filledTonal(
              tooltip: 'أقل',
              icon: const Icon(Icons.remove),
              onPressed: count > 1 ? () => setState(() => count--) : null,
            ),
            SizedBox(
                width: 48,
                child: Text('$count',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge)),
            IconButton.filledTonal(
              tooltip: 'أكثر',
              icon: const Icon(Icons.add),
              onPressed: count < most ? () => setState(() => count++) : null,
            ),
          ]),
          _startsAt(),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<AyahReciter>(
          initialValue: reciter,
          isExpanded: true,
          decoration: const InputDecoration(
              labelText: 'القارئ', border: OutlineInputBorder()),
          items: [
            for (final r in AyahReciter.all)
              DropdownMenuItem(value: r, child: Text(r.label)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => reciter = v);
          },
        ),
        const SizedBox(height: 8),
        const Text('يحتاج اتصالًا بالإنترنت'),
        if (error != null)
          Text(error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: loading ? null : _play,
          icon: const Icon(Icons.play_arrow),
          label: Text(loading ? 'جارٍ التحضير…' : 'تشغيل'),
        ),
      ],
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

class ReciterScreen extends StatefulWidget {
  const ReciterScreen({super.key, required this.reciter});
  final Reciter reciter;
  @override
  State<ReciterScreen> createState() => _ReciterScreenState();
}

class _ReciterScreenState extends State<ReciterScreen> {
  bool savedOnly = false;
  String surahQuery = '';
  Reciter get reciter => widget.reciter;

  @override
  Widget build(BuildContext context) {
    final downloads = QuranDownloads.instance;
    return Scaffold(
      appBar: AppBar(
        title: Text(reciter.name),
        actions: [
          IconButton(
            tooltip: savedOnly ? 'عرض كل السور' : 'عرض السور المحملة فقط',
            icon: Icon(savedOnly ? Icons.download_done : Icons.download_outlined),
            onPressed: () => setState(() => savedOnly = !savedOnly),
          ),
        ],
      ),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: Loader<List<Surah>>(
        future: Repository.quran,
        builder: (quran) {
          final names = {for (final s in quran) s.id: s.name};
          return AnimatedBuilder(
            animation: downloads,
            builder: (context, _) {
              final query = normalizeArabic(surahQuery).replaceAll('سوره', '');
              final digits = query.split('').map((c) {
                final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
                final j = '۰۱۲۳۴۵۶۷۸۹'.indexOf(c);
                return i >= 0 ? '$i' : j >= 0 ? '$j' : c;
              }).join();
              final ids = reciter.surahs.where((id) =>
                (!savedOnly || downloads.isDownloaded(reciter.urlFor(id))) &&
                (query.isEmpty || normalizeArabic(names[id] ?? '').contains(query) ||
                 '$id' == digits)).toList();
              return Column(children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'ابحث باسم السورة أو رقمها',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => surahQuery = v),
                  ),
                ),
                SwitchListTile(title: const Text('السور المحملة فقط'),
                  value: savedOnly, onChanged: (v) => setState(() => savedOnly = v)),
                ListTile(
                  title: Text(reciter.moshaf),
                  subtitle: Text(savedOnly
                    ? '${ids.length} سورة محملة'
                    : '${ids.length} سورة · ${reciter.source}'),
                ),
                Expanded(child: ids.isEmpty
                  ? const Center(child: Text('لا توجد سور مطابقة'))
                  : ListView.builder(
                    itemCount: ids.length,
                    itemBuilder: (context, i) {
                      final id = ids[i];
                      return RecordingTile(
                        key: ValueKey(reciter.urlFor(id)),
                        uri: reciter.urlFor(id),
                        title: 'سورة ${names[id]}',
                        subtitle: reciter.name,
                        leading: CircleAvatar(child: Text('$id')),
                        onPlay: () => QuranAudio.play(reciter, id, names),
                      );
                    },
                  )),
              ]);
            },
          );
        },
      ),
    );
  }
}

/// Rebuilds with the playback state of one recording, so the row that was
/// pressed shows pause while it plays and play again once paused.
class NowPlayingBuilder extends StatelessWidget {
  const NowPlayingBuilder({super.key, required this.id, required this.builder});
  final String id;
  final Widget Function(BuildContext context, bool current, bool playing, bool loading) builder;

  /// Pause or resume the recording that is already loaded.
  static void toggle() {
    final player = QuranAudio.player;
    final playing = player.playing &&
        player.processingState != ProcessingState.completed;
    playing ? QuranAudio.handler.pause() : QuranAudio.handler.play();
  }

  @override
  Widget build(BuildContext context) {
    final player = QuranAudio.player;
    return StreamBuilder<PlayerState>(
      stream: player.playerStateStream,
      initialData: player.playerState,
      builder: (context, _) => StreamBuilder<SequenceState>(
        stream: player.sequenceStateStream,
        initialData: player.sequenceState,
        builder: (context, _) {
          final tag = player.sequenceState.currentSource?.tag;
          final state = player.processingState;
          final current = state != ProcessingState.idle &&
              tag is MediaItem && tag.id == id;
          final playing = current && player.playing &&
              state != ProcessingState.completed;
          final loading = current &&
              (state == ProcessingState.loading ||
                  state == ProcessingState.buffering);
          return builder(context, current, playing, loading);
        },
      ),
    );
  }
}

/// Same play/download/delete interaction for Quran and devotional recordings.
class RecordingTile extends StatelessWidget {
  const RecordingTile({
    super.key, required this.uri, required this.title, required this.subtitle,
    required this.onPlay, this.leading, this.assetPath,
  });
  final Uri uri;
  final String title, subtitle;
  final Future<void> Function() onPlay;
  final Widget? leading;
  final String? assetPath;

  Future<void> _play(BuildContext context) async {
    try {
      final session = PlaybackSession.instance;
      // The last recording heard continues from where it stopped.
      if (QuranAudio.player.processingState == ProcessingState.idle &&
          session.isSaved(uri)) {
        await session.resume();
      } else {
        await onPlay();
      }
    } on PlayerInterruptedException {
      // A different recording was selected while loading.
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر التشغيل. تحقق من الملف أو الاتصال بالإنترنت.')),
      );
    }
  }

  Future<void> _download(BuildContext context) async {
    try {
      await QuranDownloads.instance.download(uri, assetPath: assetPath);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ التسجيل للاستماع بدون إنترنت')),
      );
    } on DownloadCancelled {
      // Cancellation is a normal user action.
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error is StateError
          ? error.message.toString()
          : 'تعذر التحميل. تحقق من الاتصال ومساحة التخزين.')),
      );
    }
  }

  Future<void> _remove(BuildContext context) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف التحميل؟'),
        content: Text(assetPath != null
            ? 'سيُحذف التسجيل من قائمة التحميلات، ويظل التسجيل الأصلي متاحًا داخل التطبيق.'
            : 'سيتم حذف "$title" من الهاتف فقط، ويمكنك تحميله لاحقًا.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (accepted != true || !context.mounted) return;
    try {
      if (QuranAudio.player.processingState != ProcessingState.idle &&
          QuranAudio.player.sequenceState.sequence.any((s) {
            final tag = s.tag;
            return tag is MediaItem && tag.id == uri.toString();
          })) {
        await QuranAudio.stop();
      }
      await QuranDownloads.instance.remove(uri);
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حذف التسجيل')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final downloads = QuranDownloads.instance;
    return AnimatedBuilder(
      animation: downloads,
      builder: (context, _) {
        final saved = downloads.isDownloaded(uri);
        final running = downloads.job(uri);
        final pct = running?.progress;
        return NowPlayingBuilder(
          id: uri.toString(),
          builder: (context, current, playing, loading) => ListTile(
          selected: current,
          leading: leading ?? const CircleAvatar(child: Icon(Icons.headphones)),
          title: Text(title),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (saved || assetPath != null) Text(saved ? 'محفوظ • بدون إنترنت' : 'متاح بدون إنترنت',
                style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12)),
              if (running != null) ...[
                Text(running.cancelled ? 'جارٍ الإلغاء…' : pct == null
                  ? 'جارٍ التحميل…' : 'جارٍ التحميل ${(pct * 100).round()}٪',
                  style: const TextStyle(fontSize: 12)),
                LinearProgressIndicator(value: pct),
              ],
            ],
          ),
          onTap: current ? NowPlayingBuilder.toggle : () => _play(context),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: playing ? 'إيقاف مؤقت' : 'تشغيل التسجيل',
              icon: loading && playing
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(playing ? Icons.pause : Icons.play_arrow),
              onPressed: current ? NowPlayingBuilder.toggle : () => _play(context),
            ),
            if (saved)
              IconButton(
                tooltip: 'إضافة إلى قائمة تشغيل',
                icon: const Icon(Icons.playlist_add),
                onPressed: () => playlist_ui.showAddToPlaylist(
                  context, uri: uri, title: title, subtitle: subtitle,
                ),
              ),
            IconButton(
              tooltip: running != null ? 'إلغاء التحميل' : saved ? 'حذف التحميل' : assetPath != null ? 'حفظ في التحميلات' : 'تحميل التسجيل',
              icon: Icon(running != null ? Icons.cancel_outlined : saved ? Icons.download_done : Icons.download_outlined),
              onPressed: running != null
                ? (running.cancelled ? null : () => downloads.cancel(uri))
                : saved ? () => _remove(context) : () => _download(context),
            ),
          ]),
          ),
        );
      },
    );
  }
}

/// All saved recordings in one place, including devotional tracks.
class DownloadedAudioScreen extends StatelessWidget {
  const DownloadedAudioScreen({super.key, required this.reciters});
  final Future<List<Reciter>> reciters;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('التحميلات'), actions: [
      IconButton(tooltip: 'قوائم التشغيل', icon: const Icon(Icons.queue_music),
        onPressed: () => open(context, const playlist_ui.PlaylistsScreen())),
    ]),
    bottomNavigationBar: const SafeArea(child: MiniPlayer()),
    body: Loader<List<Reciter>>(
      future: reciters,
      builder: (reciterList) => Loader<List<Surah>>(
        future: Repository.quran,
        builder: (quran) => Loader<List<DevotionalTrack>>(
          future: DevotionalCatalog.data,
          builder: (tracks) {
            final names = {for (final surah in quran) surah.id: surah.name};
            final downloads = QuranDownloads.instance;
            return AnimatedBuilder(animation: downloads, builder: (context, _) {
              final saved = <Uri, (Reciter, int)>{};
              for (final reciter in downloads.count == 0 ? const <Reciter>[] : reciterList) {
                for (final surah in reciter.surahs) {
                  final uri = reciter.urlFor(surah);
                  if (downloads.isDownloaded(uri)) saved.putIfAbsent(uri, () => (reciter, surah));
                }
              }
              final savedTracks = tracks.where((t) => downloads.isDownloaded(t.uri)).toList();
              if (saved.isEmpty && savedTracks.isEmpty) {
                return const Center(child: Text('لم تُحمّل أي تسجيلات بعد'));
              }
              return ListView(children: [
                if (saved.isNotEmpty) const ListTile(title: Text('القرآن الكريم')),
                for (final item in saved.entries)
                  RecordingTile(
                    key: ValueKey(item.key), uri: item.key,
                    title: 'سورة ${names[item.value.$2]}',
                    subtitle: '${item.value.$1.name} · ${item.value.$1.moshaf}',
                    onPlay: () => QuranAudio.play(item.value.$1, item.value.$2, names),
                  ),
                if (savedTracks.isNotEmpty) const ListTile(title: Text('الابتهالات والمدائح')),
                for (final track in savedTracks)
                  RecordingTile(
                    key: ValueKey(track.uri), uri: track.uri,
                    title: track.title, subtitle: track.artist, assetPath: track.asset,
                    onPlay: () => DevotionalCatalog.play(savedTracks, track),
                  ),
              ]);
            });
          },
        ),
      ),
    ),
  );
}

/// A single player in the home shell; pushed reciter pages keep their own bar
/// because the shell is hidden on those routes.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: PlaybackSession.instance,
      builder: (context, _) => _player(context),
    );
  }

  /// Shown while waiting for the connection, or after reopening the app.
  Widget _savedBar(BuildContext context) {
    final session = PlaybackSession.instance;
    final item = session.saved;
    if (item == null || (!session.reconnecting && !session.showSaved)) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).colorScheme;
    final at = session.position;
    final stamp = '${at.inMinutes}:${(at.inSeconds % 60).toString().padLeft(2, '0')}';
    final waiting = session.reconnecting;
    Future<void> resume() async {
      try {
        await session.resume();
      } on PlayerInterruptedException {
        // A different recording was selected while loading.
      } catch (_) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر التشغيل. تحقق من الاتصال بالإنترنت.')),
        );
      }
    }
    return Material(
      color: colors.primaryContainer,
      child: ListTile(
        dense: true,
        leading: waiting
            ? const SizedBox(width: 22, height: 22,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.history),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          waiting
              ? 'انقطع الاتصال، سيكمل من $stamp عند رجوع النت'
              : '${item.artist ?? ''} • وقفت عند $stamp',
          maxLines: 2, overflow: TextOverflow.ellipsis,
        ),
        onTap: waiting ? null : resume,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (!waiting)
            IconButton(tooltip: 'متابعة الاستماع',
              icon: const Icon(Icons.play_arrow), onPressed: resume),
          IconButton(
            tooltip: 'إغلاق',
            icon: const Icon(Icons.close),
            onPressed: () async {
              session.dismiss();
              await QuranAudio.stop();
            },
          ),
        ]),
      ),
    );
  }

  Widget _player(BuildContext context) {
    final player = QuranAudio.player;
    return StreamBuilder<PlayerState>(
      stream: player.playerStateStream,
      initialData: player.playerState,
      builder: (context, playback) {
        final state = playback.data ?? player.playerState;
        if (PlaybackSession.instance.reconnecting ||
            state.processingState == ProcessingState.idle) {
          return _savedBar(context);
        }
        return StreamBuilder<SequenceState>(
          stream: player.sequenceStateStream,
          initialData: player.sequenceState,
          builder: (context, snap) {
            final item = snap.data?.currentSource?.tag as MediaItem?;
            if (item == null) return const SizedBox.shrink();
            final completed = state.processingState == ProcessingState.completed;
            final playing = state.playing && !completed;
            final loading = state.processingState == ProcessingState.loading ||
                state.processingState == ProcessingState.buffering;
            final colors = Theme.of(context).colorScheme;
            Widget control(IconData icon, String label, VoidCallback? action) =>
                IconButton(
                  icon: Icon(icon, size: 23),
                  tooltip: label,
                  onPressed: action,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(5),
                  constraints: const BoxConstraints(minWidth: 38, minHeight: 42),
                );
            return Material(
              color: colors.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 3, 10, 4),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const PlaybackSeekBar(),
                  Row(children: [
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: colors.onPrimaryContainer, fontWeight: FontWeight.w700)),
                        Text(item.artist ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: colors.onPrimaryContainer, fontSize: 12)),
                      ],
                    )),
                    Directionality(textDirection: TextDirection.ltr, child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        control(Icons.skip_previous, 'السابق', player.hasPrevious ? QuranAudio.handler.skipToPrevious : null),
                        if (loading && playing)
                          const SizedBox(width: 38, height: 42, child: Center(child: SizedBox(width: 19, height: 19, child: CircularProgressIndicator(strokeWidth: 2))))
                        else
                          control(completed ? Icons.replay : playing ? Icons.pause : Icons.play_arrow,
                            completed ? 'إعادة التشغيل' : playing ? 'إيقاف مؤقت' : 'تشغيل',
                            playing ? QuranAudio.handler.pause : QuranAudio.handler.play),
                        control(Icons.skip_next, 'التالي', player.hasNext ? QuranAudio.handler.skipToNext : null),
                        control(Icons.close, 'إيقاف التلاوة وإغلاق المشغل', () async {
                          PlaybackSession.instance.remember();
                          PlaybackSession.instance.dismiss();
                          await QuranAudio.stop();
                        }),
                      ],
                    )),
                  ]),
                ]),
              ),
            );
          },
        );
      },
    );
  }
}

class PlaybackSeekBar extends StatefulWidget {
  const PlaybackSeekBar({super.key});
  @override
  State<PlaybackSeekBar> createState() => _PlaybackSeekBarState();
}

class _PlaybackSeekBarState extends State<PlaybackSeekBar> {
  double? drag;
  String stamp(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final player = QuranAudio.player;
    return StreamBuilder<Duration?>(
      stream: player.durationStream,
      initialData: player.duration,
      builder: (context, duration) {
        final total = duration.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: player.positionStream,
          initialData: player.position,
          builder: (context, position) {
            final max = total.inMilliseconds.toDouble();
            final value = (drag ?? (position.data ?? Duration.zero).inMilliseconds.toDouble())
                .clamp(0.0, max).toDouble();
            return Directionality(
              textDirection: TextDirection.ltr,
              child: Row(children: [
                Text(stamp(Duration(milliseconds: value.toInt())), style: const TextStyle(fontSize: 12)),
                Expanded(child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(trackHeight: 3),
                  child: Slider(
                    value: value,
                    max: max > 0 ? max : 1.0,
                    onChanged: max > 0 ? (v) => setState(() => drag = v) : null,
                    onChangeEnd: max > 0 ? (v) async {
                      try {
                        await QuranAudio.handler.seek(Duration(milliseconds: v.toInt()));
                      } finally {
                        if (mounted) setState(() => drag = null);
                      }
                    } : null,
                  ),
                )),
                Text(stamp(total), style: const TextStyle(fontSize: 12)),
              ]),
            );
          },
        );
      },
    );
  }
}
