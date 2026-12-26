import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/mushaf.dart';
import '../data/repository.dart';
import '../services/audio.dart';
import '../services/recitation.dart';
import '../services/settings.dart';
import '../services/tasmee_engine.dart';
import '../services/tasmee_model.dart';
import 'quran.dart' show arabicNumber;

/// The words to recite, hidden until they are said: one Mushaf page, or a
/// whole surah shown a page at a time.
class _Text {
  _Text(MushafIndex index, List<Surah> quran, {required int page, int? surah}) {
    void add(({Surah surah, int first, int last}) section) {
      if (section.first == 1) headers[words.length] = section.surah.name;
      for (var ayah = section.first; ayah <= section.last; ayah++) {
        ayahStarts.add(words.length);
        words.addAll(section.surah.verses[ayah - 1]
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty));
        ayahEnds[words.length - 1] = ayah;
      }
    }

    final from = surah == null ? page : index.pageFor(surah);
    final to = surah == null
        ? page
        : index.pageFor(surah, quran[surah - 1].verses.length);
    for (var p = from; p <= to; p++) {
      final here = index
          .sectionsForPage(quran, p)
          .where((s) => surah == null || s.surah.id == surah);
      if (here.isEmpty) continue;
      pages.add((number: p, start: words.length));
      here.forEach(add);
    }
  }

  final words = <String>[];
  final ayahStarts = <int>{};
  final ayahEnds = <int, int>{};
  final headers = <int, String>{};
  final pages = <({int number, int start})>[];

  /// Which of [pages] holds [word].
  int pageOf(int word) {
    final i = pages.lastIndexWhere((p) => p.start <= word);
    return i < 0 ? 0 : i;
  }

  int end(int at) =>
      at + 1 < pages.length ? pages[at + 1].start : words.length;
}

/// Recite from memory: the phone listens and uncovers each word said.
/// It compares words, not vowels or tajweed.
class TasmeeScreen extends StatefulWidget {
  const TasmeeScreen(
      {super.key, required this.index, required this.page, this.surah});
  final MushafIndex index;
  final int page;

  /// Recite this whole surah instead of one page.
  final int? surah;

  @override
  State<TasmeeScreen> createState() => _TasmeeScreenState();
}

class _TasmeeScreenState extends State<TasmeeScreen> {
  static const _speech = MethodChannel('com.sadaqa.noor/speech');

  late int page = widget.page;
  late int? surah = widget.surah;
  List<Surah>? _quran;
  _Text? _text;

  /// What is settled, and what the words still being spoken would add.
  Recitation? _done;
  Recitation? _preview;
  String _heard = '';
  String? _error;
  bool _listening = false;
  final _current = GlobalKey();
  TasmeeEngine? _engine;

  /// The model is being downloaded or loaded, or the last words recognized.
  String? _busy;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _speech.setMethodCallHandler(_fromPhone);
    Repository.quran.then((quran) {
      if (!mounted) return;
      _quran = quran;
      _show(page);
    });
  }

  @override
  void dispose() {
    _speech.setMethodCallHandler(null);
    if (_listening) _speech.invokeMethod<void>('stop').catchError((Object _) {});
    _engine?.dispose();
    super.dispose();
  }

  void _show(int number) {
    final text = _Text(widget.index, _quran!, page: number, surah: surah);
    setState(() {
      page = surah == null ? number : text.pages.first.number;
      _text = text;
      _done = Recitation(text.words, ayahStarts: text.ayahStarts);
      _preview = null;
      _heard = '';
    });
    _engine?.reset();
  }

  /// Keeps the words of an unfinished phrase.
  void _settle() {
    if (_heard.isNotEmpty) _done?.hear(_heard);
    _heard = '';
    _preview = null;
  }

  Future<void> _fromPhone(MethodCall call) async {
    if (!mounted) return;
    if (call.method == 'pcm') {
      _engine?.feed(call.arguments as Uint8List);
    } else if (call.method == 'stopped') {
      final code = call.arguments as int? ?? 0;
      await _finish();
      if (mounted && code != 0) setState(() => _error = 'تعذر استخدام الميكروفون.');
    }
  }

  void _hear(Heard heard) {
    if (!mounted || _done == null) return;
    setState(() {
      if (heard.isFinal) {
        if (heard.text.isNotEmpty) _heard = heard.text;
        _settle();
      } else if (heard.text.isNotEmpty) {
        _heard = heard.text;
        // The last word may still be incomplete.
        final words = heard.text.split(RegExp(r'\s+'))..removeLast();
        _preview = _done!.copy()..hear(words.join(' '));
      }
    });
    _follow();
    if (_done!.done && _listening) _stop();
  }

  Future<bool> _agreeToDownload() async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('تحميل موديل التسميع'),
          content: Text(
              'يُحمّل مرة واحدة (حوالي ${TasmeeModel.megabytes} ميجا)، وبعدها يعمل التسميع بدون إنترنت. يُفضّل استخدام الواي فاي.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('لاحقًا')),
            FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('تحميل')),
          ],
        ),
      ) ??
      false;

  /// Downloads the model if needed and loads it.
  Future<bool> _prepare() async {
    if (_engine != null) return true;
    try {
      if (!await TasmeeModel.ready()) {
        if (!mounted || !await _agreeToDownload() || !mounted) return false;
        setState(() {
          _busy = 'جاري تحميل الموديل…';
          _progress = 0;
        });
        var shown = 0;
        await TasmeeModel.download((value) {
          final percent = (value * 100).floor();
          if (mounted && percent != shown) {
            shown = percent;
            setState(() => _progress = value);
          }
        }, () => !mounted);
      }
      if (!mounted) return false;
      setState(() {
        _busy = 'جاري تجهيز الموديل…';
        _progress = null;
      });
      final engine = await TasmeeEngine.start(_hear);
      if (!mounted) {
        engine.dispose();
        return false;
      }
      _engine = engine;
      return true;
    } catch (error) {
      debugPrint('Tasmee model: $error');
      if (mounted) {
        setState(() => _error =
            'تعذر تجهيز التسميع. تحقق من الإنترنت ومساحة التخزين ثم حاول مرة أخرى.');
      }
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _busy = null;
          _progress = null;
        });
      }
    }
  }

  Future<void> _start() async {
    setState(() => _error = null);
    if (!await _prepare() || !mounted) return;
    try {
      await QuranAudio.player.pause();
      final answer = await _speech.invokeMethod<String>('start');
      if (!mounted) return;
      setState(() {
        _listening = answer == 'ok';
        _error = switch (answer) {
          'denied' => 'يلزم إذن الميكروفون للتسميع.',
          'unavailable' => 'تعذر استخدام الميكروفون.',
          _ => null,
        };
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر بدء الاستماع.');
    }
  }

  Future<void> _stop() async {
    try {
      await _speech.invokeMethod<void>('stop');
    } catch (_) {
      // Nothing is listening.
    }
    await _finish();
  }

  /// Recognizes what was said just before the microphone stopped.
  Future<void> _finish() async {
    if (!mounted || !_listening) return;
    setState(() {
      _listening = false;
      _busy = 'لحظة…';
    });
    // Let the last pieces of sound arrive first.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await _engine?.flush();
    if (!mounted) return;
    setState(() {
      _settle();
      _busy = null;
    });
  }

  void _restartAt(int word) {
    final text = _text!;
    setState(() {
      final next =
          Recitation(text.words, ayahStarts: text.ayahStarts, from: word);
      for (var i = 0; i < word; i++) {
        next.states[i] = _done!.states[i];
      }
      _done = next;
      _preview = null;
      _heard = '';
    });
    _engine?.reset();
  }

  void _follow() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final place = _current.currentContext;
        if (place != null) {
          Scrollable.ensureVisible(place,
              alignment: 0.5, duration: const Duration(milliseconds: 250));
        }
      });

  /// In a surah, moving a page starts from that page and keeps the rest.
  Future<void> _turn(int by) async {
    if (_listening) await _stop();
    if (!mounted) return;
    if (surah == null) {
      final number = page + by;
      if (number >= 1 && number <= MushafIndex.pageCount) _show(number);
      return;
    }
    final at = _text!.pageOf(_done!.next) + by;
    if (at >= 0 && at < _text!.pages.length) _restartAt(_text!.pages[at].start);
  }

  Future<void> _choose() async {
    if (_listening) await _stop();
    if (!mounted) return;
    final chosen = await showModalBottomSheet<int>(
      context: context,
      builder: (sheet) => SafeArea(
        child: ListView(children: [
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('الصفحة الحالية فقط'),
            onTap: () => Navigator.pop(sheet, 0),
          ),
          for (final s in _quran!)
            ListTile(
              leading: CircleAvatar(child: Text('${s.id}')),
              title: Text('سورة ${s.name} كاملة'),
              onTap: () => Navigator.pop(sheet, s.id),
            ),
        ]),
      ),
    );
    if (chosen == null || !mounted) return;
    final current = _text!.pages[_text!.pageOf(_done!.next)].number;
    surah = chosen == 0 ? null : chosen;
    _show(current);
  }

  Widget _word(int i, Recitation shown, double size) {
    final colors = Theme.of(context).colorScheme;
    final state = shown.states[i];
    final hidden = state == WordState.hidden;
    final bad = state == WordState.wrong || state == WordState.skipped;
    final ayah = _text!.ayahEnds[i];
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: GestureDetector(
          onTap: () => _restartAt(i),
          child: Container(
            key: i == shown.next ? _current : null,
            decoration: BoxDecoration(
              color: hidden ? colors.surfaceContainerHighest : null,
              borderRadius: BorderRadius.circular(6),
              border: i == shown.next
                  ? Border.all(color: colors.primary, width: 2)
                  : null,
            ),
            child: Text(
              _text!.words[i],
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: size,
                height: 1.9,
                color: hidden
                    ? Colors.transparent
                    : bad
                        ? colors.error
                        : colors.onSurface,
              ),
              semanticsLabel: hidden ? 'كلمة مخفية' : null,
            ),
          ),
        ),
      ),
      if (ayah != null)
        Text(' ﴿${arabicNumber(ayah)}﴾',
            style: TextStyle(color: colors.primary, fontSize: size * 0.7)),
    ]);
  }

  Widget _verses(Recitation shown) => ValueListenableBuilder<double>(
        valueListenable: Settings.fontSize,
        builder: (context, size, _) {
          final blocks = <Widget>[];
          var line = <Widget>[];
          void close() {
            if (line.isEmpty) return;
            blocks.add(Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: line));
            line = [];
          }

          // Only the page being recited, so long surahs stay quick.
          final at = _text!.pageOf(shown.next);
          for (var i = _text!.pages[at].start; i < _text!.end(at); i++) {
            final surah = _text!.headers[i];
            if (surah != null) {
              close();
              blocks.add(Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text('سورة $surah',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium),
              ));
            }
            line.add(_word(i, shown, size));
          }
          close();
          return SingleChildScrollView(
            key: ValueKey(_text!.pages[at].number),
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: blocks),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final shown = _preview ?? _done;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(shown == null
            ? 'تسميع'
            : surah == null
                ? 'تسميع · صفحة ${arabicNumber(page)}'
                : 'سورة ${_quran![surah! - 1].name} · ص ${arabicNumber(_text!.pages[_text!.pageOf(shown.next)].number)}'),
        actions: [
          IconButton(
            tooltip: 'سورة كاملة أو صفحة',
            icon: const Icon(Icons.menu_book),
            onPressed: _text == null ? null : _choose,
          ),
          IconButton(
            tooltip: 'من البداية',
            icon: const Icon(Icons.restart_alt),
            onPressed: _text == null ? null : () => _show(page),
          ),
        ],
      ),
      body: shown == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    shown.done
                        ? '${surah == null ? 'انتهت الصفحة' : 'انتهت السورة'} · الأخطاء: ${shown.mistakes}'
                        : _listening
                            ? 'أسمعك… الأخطاء: ${shown.mistakes}'
                            : 'اضغط «ابدأ» واقرأ من حفظك. اضغط أي كلمة للبدء منها.',
                    textAlign: TextAlign.center,
                  ),
                ),
                if (_busy != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Column(children: [
                      LinearProgressIndicator(value: _progress),
                      Text(_progress == null
                          ? _busy!
                          : '$_busy ${(_progress! * 100).floor()}٪'),
                    ]),
                  ),
                if (_heard.isNotEmpty)
                  Text(_heard,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.outline)),
                if (shown.missed)
                  Text('راجع الكلمة المحددة',
                      style: TextStyle(color: colors.error)),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(_error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.error)),
                  ),
                Expanded(child: _verses(shown)),
                Row(children: [
                  IconButton(
                    tooltip: 'الصفحة السابقة',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: (surah == null
                            ? page > 1
                            : _text!.pageOf(shown.next) > 0)
                        ? () => _turn(-1)
                        : null,
                  ),
                  TextButton(
                    onPressed: shown.done
                        ? null
                        : () {
                            setState(() {
                              _settle();
                              _done!.hint();
                            });
                            // What is still unrecognized was before the help.
                            _engine?.reset();
                            _follow();
                          },
                    child: const Text('ساعدني'),
                  ),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy != null
                          ? null
                          : _listening
                              ? _stop
                              : shown.done
                                  ? null
                                  : _start,
                      icon: Icon(_listening ? Icons.stop : Icons.mic),
                      label: Text(_listening ? 'إيقاف' : 'ابدأ'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'الصفحة التالية',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: (surah == null
                            ? page < MushafIndex.pageCount
                            : _text!.pageOf(shown.next) <
                                _text!.pages.length - 1)
                        ? () => _turn(1)
                        : null,
                  ),
                ]),
              ]),
            ),
    );
  }
}
