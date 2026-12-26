import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../data/mushaf.dart';
import '../data/repository.dart';
import '../services/audio.dart';
import '../services/downloads.dart';
import '../services/parts.dart';
import 'common.dart';
import 'listen.dart';

/// Choose a sheikh for ajza and quarters, laid out like the surah list.
class PartReciters extends StatefulWidget {
  const PartReciters({super.key, required this.reciters});
  final Future<List<Reciter>> reciters;

  @override
  State<PartReciters> createState() => _PartRecitersState();
}

class _PartRecitersState extends State<PartReciters>
    with AutomaticKeepAliveClientMixin {
  RecitationType _type = RecitationType.murattal;
  String _query = '';
  List<PartReciter> _timed = const [];
  bool _loading = true;
  bool _failed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final timed = await PartAudio.timed(await widget.reciters);
      if (mounted) setState(() => _timed = timed);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final query = normalizeArabic(_query);
    final groups = <String, List<PartReciter>>{};
    for (final r in [...PartAudio.ayahReciters, ..._timed]) {
      if (r.type != _type || !normalizeArabic(r.name).contains(query)) continue;
      groups.putIfAbsent(r.name, () => []).add(r);
    }
    final names = groups.keys.toList()
      ..sort((a, b) {
        final rank = QuranAudio.rank(a).compareTo(QuranAudio.rank(b));
        return rank != 0 ? rank : a.compareTo(b);
      });
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
        child: SegmentedButton<RecitationType>(
          segments: [
            for (final type in RecitationType.values)
              ButtonSegment(value: type, label: Text(type.label)),
          ],
          showSelectedIcon: false,
          selected: {_type},
          onSelectionChanged: (v) => setState(() => _type = v.first),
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
      if (_loading) const LinearProgressIndicator(),
      if (_failed)
        ListTile(
          leading: const Icon(Icons.wifi_off),
          title: const Text('اتصل بالإنترنت لعرض باقي المشايخ'),
          trailing:
              TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
        ),
      Expanded(
        child: names.isEmpty
            ? const Center(child: Text('لا توجد تلاوات بهذا الاسم في هذا القسم'))
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                itemCount: names.length,
                itemBuilder: (context, i) {
                  final name = names[i];
                  final editions = groups[name]!;
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.headphones)),
                      title: Text(name),
                      subtitle: Text(editions.length == 1
                          ? editions.first.moshaf
                          : '${editions.length} تسجيلات'),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () {
                        if (editions.length == 1) {
                          open(context, PartsScreen(reciter: editions.first));
                          return;
                        }
                        showModalBottomSheet<void>(
                          context: context,
                          builder: (sheet) => SafeArea(
                            child: ListView(shrinkWrap: true, children: [
                              for (final edition in editions)
                                ListTile(
                                  title: Text(edition.moshaf),
                                  onTap: () {
                                    Navigator.pop(sheet);
                                    open(context,
                                        PartsScreen(reciter: edition));
                                  },
                                ),
                            ]),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
      ),
    ]);
  }
}

/// The thirty ajza, or the quarters, of one sheikh.
class PartsScreen extends StatefulWidget {
  const PartsScreen({super.key, required this.reciter});
  final PartReciter reciter;

  @override
  State<PartsScreen> createState() => _PartsScreenState();
}

class _PartsScreenState extends State<PartsScreen> {
  bool quarters = false;

  /// How many to play one after another.
  int count = 1;

  @override
  Widget build(BuildContext context) {
    final most = PartAudio.total(quarters);
    return Scaffold(
      appBar: AppBar(title: Text(widget.reciter.name)),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: Loader<MushafIndex>(
        future: MushafIndex.data,
        builder: (index) => Loader<List<Surah>>(
          future: Repository.quran,
          builder: (quran) => Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('أجزاء')),
                  ButtonSegment(value: true, label: Text('أرباع')),
                ],
                selected: {quarters},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() {
                  quarters = v.first;
                  count = 1;
                }),
              ),
            ),
            ListTile(
              title: Text(quarters ? 'عدد الأرباع' : 'عدد الأجزاء'),
              subtitle: Text(widget.reciter.moshaf),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton.filledTonal(
                  tooltip: 'أقل',
                  icon: const Icon(Icons.remove),
                  onPressed: count > 1 ? () => setState(() => count--) : null,
                ),
                SizedBox(
                    width: 40,
                    child: Text('$count', textAlign: TextAlign.center)),
                IconButton.filledTonal(
                  tooltip: 'أكثر',
                  icon: const Icon(Icons.add),
                  onPressed:
                      count < most ? () => setState(() => count++) : null,
                ),
              ]),
            ),
            Expanded(
              child: ListView.builder(
                key: ValueKey(quarters),
                itemCount: most,
                itemBuilder: (context, i) {
                  final spans =
                      PartAudio.spans(index, quran, quarters, i + 1);
                  return _PartTile(
                    key: ValueKey('$quarters-$i'),
                    reciter: widget.reciter,
                    quarters: quarters,
                    number: i + 1,
                    count: count,
                    spans: spans,
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Play, pause and download for one juz or quarter.
class _PartTile extends StatefulWidget {
  const _PartTile({
    super.key,
    required this.reciter,
    required this.quarters,
    required this.number,
    required this.count,
    required this.spans,
  });

  final PartReciter reciter;
  final bool quarters;
  final int number, count;
  final List<Span> spans;

  @override
  State<_PartTile> createState() => _PartTileState();
}

class _PartTileState extends State<_PartTile> {
  bool _saving = false;
  bool _starting = false;

  late final List<Uri> _files = PartAudio.files(widget.reciter, widget.spans);

  void _say(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _play() async {
    setState(() => _starting = true);
    try {
      await PartAudio.play(
          widget.reciter, widget.quarters, widget.number, widget.count);
    } on PlayerInterruptedException {
      // A different recording was selected while loading.
    } on StateError catch (error) {
      _say(error.message);
    } catch (_) {
      _say('تعذر التشغيل. تحقق من الاتصال بالإنترنت.');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _download() async {
    setState(() => _saving = true);
    try {
      for (final uri in _files) {
        if (!mounted) return;
        await QuranDownloads.instance.download(uri);
      }
      _say('تم الحفظ للاستماع بدون إنترنت');
    } on DownloadCancelled {
      // Cancellation is a normal user action.
    } catch (error) {
      _say(error is StateError
          ? error.message
          : 'تعذر التحميل. تحقق من الاتصال ومساحة التخزين.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف التحميل؟'),
        content: Text(widget.reciter.ayah == null
            ? 'ستُحذف ملفات السور من الهاتف، وقد تشترك فيها أجزاء أخرى.'
            : 'سيُحذف من الهاتف، ويمكنك تحميله لاحقًا.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (accepted != true) return;
    try {
      await QuranAudio.stop();
      for (final uri in _files) {
        await QuranDownloads.instance.remove(uri);
      }
    } catch (_) {
      _say('تعذر حذف التسجيل');
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = QuranAudio.player;
    final first = widget.spans.first;
    final set = PartAudio.setKey(widget.reciter, widget.quarters);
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
              tag is MediaItem &&
              tag.extras?['set'] == set &&
              tag.extras?['unit'] == widget.number;
          final playing = current &&
              player.playing &&
              state != ProcessingState.completed;
          return AnimatedBuilder(
            animation: QuranDownloads.instance,
            builder: (context, _) {
              final saved =
                  _files.where(QuranDownloads.instance.isDownloaded).length;
              final complete = saved == _files.length;
              void toggle() => current ? NowPlayingBuilder.toggle() : _play();
              return ListTile(
                selected: current,
                leading: CircleAvatar(child: Text('${widget.number}')),
                title: Text(
                    PartAudio.title(widget.quarters, widget.number)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'من سورة ${first.surah.name}، الآية ${first.first}'),
                    if (complete) const Text('محفوظ • بدون إنترنت'),
                    if (_saving)
                      LinearProgressIndicator(value: saved / _files.length),
                  ],
                ),
                onTap: toggle,
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: playing ? 'إيقاف مؤقت' : 'تشغيل',
                    icon: _starting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(playing ? Icons.pause : Icons.play_arrow),
                    onPressed: _starting ? null : toggle,
                  ),
                  IconButton(
                    tooltip: complete ? 'حذف التحميل' : 'تحميل',
                    icon: Icon(complete
                        ? Icons.download_done
                        : Icons.download_outlined),
                    onPressed: _saving
                        ? null
                        : complete
                            ? _remove
                            : _download,
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}
