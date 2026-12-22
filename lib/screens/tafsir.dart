import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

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
