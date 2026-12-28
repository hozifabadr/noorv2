import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../data/repository.dart';
import '../services/settings.dart';
import '../services/daily_store.dart';
import 'common.dart';

/// Ignore vowel marks and common Arabic letter variants only for matching.
String normalizeDhikrSearch(String value) => value
    .replaceAll(
      RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u0640\u06D6-\u06ED]'),
      '',
    )
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'[\s،؛؟.!:«»()]+'), ' ')
    .trim();

bool matchesDhikr(String value, String query) {
  final normalized = normalizeDhikrSearch(value);
  return normalizeDhikrSearch(query).split(' ').every(normalized.contains);
}

class AdhkarScreen extends StatefulWidget {
  const AdhkarScreen({super.key});
  @override
  State<AdhkarScreen> createState() => _AdhkarScreenState();
}

class _AdhkarScreenState extends State<AdhkarScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _category(BuildContext context, DhikrCategory category) => Card(
    child: ListTile(
      leading: const CircleAvatar(child: Icon(Icons.favorite_border)),
      title: Text(category.title),
      subtitle: Text('${category.items.length} ذكر'),
      trailing: const Icon(Icons.chevron_left),
      onTap: () => open(context, DhikrScreen(category: category)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الأذكار')),
      body: Loader<List<DhikrCategory>>(
        future: Repository.adhkar,
        builder: (cats) {
          final query = normalizeDhikrSearch(_query);
          final categoryMatches = cats
              .where((c) => query.isEmpty || matchesDhikr(c.title, query))
              .toList();
          final hits = <(DhikrCategory, int)>[
            if (query.isNotEmpty)
              for (final category in cats)
                for (var i = 0; i < category.items.length; i++)
                  if (matchesDhikr(
                    '${category.items[i].text} ${category.items[i].note}',
                    query,
                  ))
                    (category, i),
          ];
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _search,
                  key: const ValueKey('adhkar-search'),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن ذكر أو قسم',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'مسح البحث',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Expanded(
                child: categoryMatches.isEmpty && hits.isEmpty
                    ? const Center(
                        child: Text('لا توجد نتائج، جرّب كلمة أخرى.'),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: categoryMatches.length + hits.length,
                        itemBuilder: (context, i) {
                          if (i < categoryMatches.length)
                            return _category(context, categoryMatches[i]);
                          final hit = hits[i - categoryMatches.length];
                          final dhikr = hit.$1.items[hit.$2];
                          return Card(
                            child: ListTile(
                              title: Text(
                                dhikr.text,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(hit.$1.title),
                              trailing: const Icon(Icons.chevron_left),
                              onTap: () => open(
                                context,
                                DhikrScreen(
                                  category: hit.$1,
                                  initialIndex: hit.$2,
                                ),
                              ),
                            ),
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
}

class DhikrScreen extends StatefulWidget {
  const DhikrScreen({super.key, required this.category, this.initialIndex = 0});

  final DhikrCategory category;
  final int initialIndex;

  @override
  State<DhikrScreen> createState() => _DhikrScreenState();
}

class _DhikrScreenState extends State<DhikrScreen> {
  late final String? _kind = DailyStore.instance.ready
      ? wardKindOf(widget.category.title)
      : null;
  late final List<int> _left = _restore();

  /// Where the user stopped earlier today, or the full counts.
  List<int> _restore() {
    final full = [for (final d in widget.category.items) d.count];
    final saved =
        _kind == null ? null : DailyStore.instance.dhikrLeft(_kind!);
    // A finished category starts over when opened again.
    if (saved == null ||
        saved.length != full.length ||
        saved.every((v) => v == 0)) return full;
    return saved;
  }

  @override
  void dispose() {
    if (_kind != null) DailyStore.instance.noteInterrupted();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.category.items;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.category.title),
        actions: const [FontSizeButton()],
      ),
      body: ValueListenableBuilder<double>(
        valueListenable: Settings.fontSize,
        builder: (context, size, _) => ScrollablePositionedList.builder(
          initialScrollIndex: widget.initialIndex,
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final d = items[i];
            final done = _left[i] == 0;
            return Card(
              color: done
                  ? Theme.of(context).colorScheme.secondaryContainer
                  : null,
              child: InkWell(
                onTap: done
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        setState(() => _left[i]--);
                        if (_kind != null) {
                          DailyStore.instance.saveDhikrLeft(_kind!, _left);
                          if (_left.every((v) => v == 0)) {
                            DailyStore.instance.setDone(_kind!, true);
                          }
                        }
                      },
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        d.text,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: size - 4, height: 1.9),
                      ),
                      if (d.note.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(d.note, textAlign: TextAlign.center),
                      ],
                      if (d.source.isNotEmpty)
                        ExpansionTile(
                          title: const Text('المصدر'),
                          children: [Text(d.source)],
                        ),
                      const SizedBox(height: 8),
                      Chip(label: Text(done ? 'تم' : 'المتبقي: ${_left[i]}')),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
