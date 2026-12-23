import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/mushaf.dart';
import '../data/repository.dart';
import '../services/audio.dart' show normalizeArabic;
import '../services/settings.dart';
import 'common.dart';
import 'quran.dart';

class TafsirEntry {
  const TafsirEntry(this.text, this.footnotes);
  final String text;
  final String footnotes;
}

class TafsirRepository {
  static final Future<List<List<TafsirEntry>>> data = _load();
  static Future<List<List<TafsirEntry>>> _load() async {
    final raw = jsonDecode(
      await rootBundle.loadString('assets/data/tafsir_muyassar.json'),
    ) as List;
    return [
      for (final surah in raw)
        [
          for (final row in surah as List)
            TafsirEntry(row['text'] as String, row['footnotes'] as String),
        ],
    ];
  }
}

class TafsirIndexScreen extends StatefulWidget {
  const TafsirIndexScreen({super.key});
  @override
  State<TafsirIndexScreen> createState() => _TafsirIndexScreenState();
}

class _TafsirIndexScreenState extends State<TafsirIndexScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('التفسير الميسر')),
    body: Loader<List<Surah>>(
      future: Repository.quran,
      builder: (quran) {
        final list = quran
            .where(
              (s) => normalizeArabic(s.name).contains(normalizeArabic(query)),
            )
            .toList();
        return Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('مجمع الملك فهد لطباعة المصحف الشريف · بدون إنترنت'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'ابحث عن سورة',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) => ListTile(
                  leading: CircleAvatar(child: Text(arabicNumber(list[i].id))),
                  title: Text('سورة ${list[i].name}'),
                  onTap: () => open(context, TafsirSurahScreen(surah: list[i])),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _TafsirCard extends StatelessWidget {
  const _TafsirCard({
    required this.surah,
    required this.ayah,
    required this.entry,
  });
  final Surah surah;
  final int ayah;
  final TafsirEntry entry;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
    child: ValueListenableBuilder<double>(
      valueListenable: Settings.fontSize,
      builder: (context, size, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${surah.name} • ${arabicNumber(ayah)}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SelectableText(
                surah.verses[ayah - 1],
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'AmiriQuran',
                  fontSize: size,
                  height: 2,
                ),
              ),
            ),
            const Divider(),
            SelectableText(
              entry.text,
              style: TextStyle(fontSize: size - 5, height: 1.8),
            ),
            if (entry.footnotes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(entry.footnotes, style: TextStyle(fontSize: size - 8)),
            ],
          ],
        ),
      ),
    ),
  );
}

class TafsirSurahScreen extends StatelessWidget {
  const TafsirSurahScreen({
    super.key,
    required this.surah,
    this.initialAyah = 1,
  });
  final Surah surah;
  final int initialAyah;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('تفسير سورة ${surah.name}'),
      actions: const [FontSizeButton()],
    ),
    body: Loader<List<List<TafsirEntry>>>(
      future: TafsirRepository.data,
      builder: (all) => ScrollablePositionedList.builder(
        initialScrollIndex: (initialAyah - 1)
            .clamp(0, surah.verses.length - 1)
            .toInt(),
        itemCount: surah.verses.length,
        itemBuilder: (context, i) =>
            _TafsirCard(surah: surah, ayah: i + 1, entry: all[surah.id - 1][i]),
      ),
    ),
  );
}

class TafsirPageScreen extends StatelessWidget {
  const TafsirPageScreen({super.key, required this.index, required this.page});
  final MushafIndex index;
  final int page;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('تفسير صفحة ${arabicNumber(page)}'),
      actions: const [FontSizeButton()],
    ),
    body: Loader<List<Surah>>(
      future: Repository.quran,
      builder: (quran) => Loader<List<List<TafsirEntry>>>(
        future: TafsirRepository.data,
        builder: (data) {
          final verses = [
            for (final s in quran)
              for (int i = 0; i < s.verses.length; i++)
                if (index.pageFor(s.id, i + 1) == page) (s, i + 1),
          ];
          return ListView.builder(
            itemCount: verses.length,
            itemBuilder: (context, i) => _TafsirCard(
              surah: verses[i].$1,
              ayah: verses[i].$2,
              entry: data[verses[i].$1.id - 1][verses[i].$2 - 1],
            ),
          );
        },
      ),
    ),
  );
}

class VerseSearchScreen extends StatefulWidget {
  const VerseSearchScreen({super.key});
  @override
  State<VerseSearchScreen> createState() => _VerseSearchScreenState();
}

class _VerseSearchScreenState extends State<VerseSearchScreen> {
  String query = '';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('البحث في القرآن')),
    body: Loader<List<Surah>>(
      future: Repository.quran,
      builder: (quran) {
        final term = normalizeArabic(query);
        final result = term.length < 2
            ? <(Surah, int)>[]
            : [
                for (final s in quran)
                  for (int i = 0; i < s.verses.length; i++)
                    if (normalizeArabic(s.verses[i]).contains(term)) (s, i + 1),
              ];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                  hintText: 'اكتب كلمة أو جزءًا من آية',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            if (term.length >= 2) Text('${result.length} نتيجة'),
            Expanded(
              child: term.length < 2
                  ? const Center(child: Text('اكتب حرفين على الأقل'))
                  : result.isEmpty
                  ? const Center(child: Text('لا توجد نتائج'))
                  : ListView.builder(
                      itemCount: result.length,
                      itemBuilder: (context, i) {
                        final s = result[i].$1;
                        final ayah = result[i].$2;
                        return ListTile(
                          title: Text(
                            s.verses[ayah - 1],
                            style: const TextStyle(
                              fontFamily: 'AmiriQuran',
                              fontSize: 23,
                              height: 1.8,
                            ),
                          ),
                          subtitle: Text(
                            'سورة ${s.name} · آية ${arabicNumber(ayah)}',
                          ),
                          trailing: IconButton(
                            tooltip: 'التفسير الميسر',
                            icon: const Icon(Icons.menu_book_outlined),
                            onPressed: () => open(
                              context,
                              TafsirSurahScreen(surah: s, initialAyah: ayah),
                            ),
                          ),
                          onTap: () async {
                            final index = await MushafIndex.data;
                            if (context.mounted)
                              open(
                                context,
                                MushafReader(
                                  index: index,
                                  initialPage: index.pageFor(s.id, ayah),
                                ),
                              );
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );
}

enum VerseTafsir { muyassar, muharrar, tabari }

/// Load one surah at a time to avoid decoding the entire 41 MB book on launch.
class TabariRepository {
  static int? _lastId;
  static Future<List<String>>? _last;

  static Future<List<String>> surah(int id) {
    if (id < 1 || id > 114) throw ArgumentError.value(id);
    if (_lastId != id || _last == null) {
      _lastId = id;
      _last = _load(id);
    }
    return _last!;
  }

  static Future<List<String>> _load(int id) async {
    try {
      return List<String>.from(
        jsonDecode(await rootBundle.loadString('assets/data/tabari/$id.json'))
            as List,
      );
    } catch (_) {
      if (_lastId == id) {
        _lastId = null;
        _last = null;
      }
      rethrow;
    }
  }

  // The source has seven empty verse slots where the commentary is grouped
  // under a neighbouring verse. These references were checked against the
  // headings and text of the original entries; keep the source files intact.
  static const groupedEntries = <(int, int), int>{
    (4, 168): 169,
    (26, 16): 17,
    (26, 205): 206,
    (37, 25): 26,
    (37, 62): 63,
    (37, 103): 104,
    (50, 13): 12,
  };

  static Future<String> verse(int surahId, int ayah) async {
    final entries = await surah(surahId);
    final text = entries[ayah - 1];
    if (text.trim().isNotEmpty) return text;
    final group = groupedEntries[(surahId, ayah)];
    if (group == null) {
      return 'لا يوجد مدخل مستقل لهذه الآية في بيانات المصدر.';
    }
    return 'ورد تفسير هذه الآية ضمن مجموعة آيات في المصدر؛ يُعرض المقطع المرتبط بها (المدخل $group).\n\n${entries[group - 1]}';
  }
}

Future<VerseTafsir?> chooseVerseTafsir(BuildContext context) =>
    showModalBottomSheet<VerseTafsir>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('اختر التفسير', style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 8),
              ListTile(
                key: const ValueKey('tafsir-muyassar'),
                leading: const Icon(Icons.menu_book_outlined),
                title: const Text('التفسير الميسر'),
                subtitle: const Text('داخل التطبيق · بدون إنترنت'),
                onTap: () => Navigator.pop(sheet, VerseTafsir.muyassar),
              ),
              ListTile(
                key: const ValueKey('tafsir-muharrar'),
                leading: const Icon(Icons.open_in_new),
                title: const Text('التفسير المحرر'),
                subtitle: const Text('موسوعة الدرر السنية · الموقع الرسمي'),
                onTap: () => Navigator.pop(sheet, VerseTafsir.muharrar),
              ),
              ListTile(
                key: const ValueKey('tafsir-tabari'),
                leading: const Icon(Icons.menu_book_outlined),
                title: const Text('تفسير الطبري'),
                subtitle: const Text('جامع البيان · بدون إنترنت'),
                onTap: () => Navigator.pop(sheet, VerseTafsir.tabari),
              ),
            ],
          ),
        ),
      ),
    );

Future<void> showVerseTafsir(
  BuildContext context,
  Surah surah,
  int ayah,
) async {
  final selection = await chooseVerseTafsir(context);
  if (selection == null || !context.mounted) return;
  if (selection == VerseTafsir.muharrar) {
    // Dorar's public links are grouped by verse ranges, so the official
    // surah page is used rather than incorrectly guessing a section number.
    final url = Uri.https('dorar.net', '/tafseer/${surah.id}');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'التفسير المحرر · ${surah.name} · الآية $ayah',
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(
                surah.verses[ayah - 1],
                style: const TextStyle(fontFamily: 'AmiriQuran', fontSize: 24),
              ),
              const SizedBox(height: 12),
              const Text(
                'افتح صفحة السورة الرسمية في موسوعة الدرر السنية ثم اختر المجموعة التي تشمل الآية. يتطلب الإنترنت. لم يتم تضمين نص الموسوعة لاحتياجه إلى إذن استخدام.',
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('فتح التفسير المحرر'),
                onPressed: () async {
                  try {
                    if (!await launchUrl(
                      url,
                      mode: LaunchMode.externalApplication,
                    )) {
                      throw StateError('Could not open source');
                    }
                  } catch (_) {
                    if (sheet.mounted)
                      ScaffoldMessenger.of(sheet).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'تعذر فتح الموقع الرسمي. تحقق من الإنترنت.',
                          ),
                        ),
                      );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
    return;
  }

  final isTabari = selection == VerseTafsir.tabari;
  final title = isTabari ? 'تفسير الطبري' : 'التفسير الميسر';
  final future = isTabari
      ? TabariRepository.verse(surah.id, ayah)
      : TafsirRepository.data.then((data) {
          final entry = data[surah.id - 1][ayah - 1];
          return entry.footnotes.isEmpty
              ? entry.text
              : '${entry.text}\n\n${entry.footnotes}';
        });
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .8,
        child: Loader<String>(
          future: future,
          builder: (data) {
            final paragraphs = data
                .split('\n')
                .where((line) => line.trim().isNotEmpty)
                .toList();
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              itemCount: paragraphs.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '$title · ${surah.name} · الآية $ayah',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isTabari
                            ? 'المصدر: مركز تفسير للدراسات القرآنية (CC BY 4.0)'
                            : 'المصدر: التفسير الميسر، مجمع الملك فهد',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        surah.verses[ayah - 1],
                        style: const TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: 30,
                          height: 2,
                        ),
                      ),
                      const Divider(),
                    ],
                  );
                }
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SelectableText(
                    paragraphs[index - 1],
                    style: const TextStyle(fontSize: 20, height: 1.8),
                  ),
                );
              },
            );
          },
        ),
      ),
    ),
  );
}
