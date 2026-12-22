import 'package:flutter/material.dart';

import '../data/mushaf.dart';
import '../data/repository.dart';
import '../services/audio.dart' show normalizeArabic;
import '../services/settings.dart';
import '../services/daily_store.dart';
import 'tafsir.dart';
import 'common.dart';
import 'appearance.dart';


class QuranScreen extends StatefulWidget {
  const QuranScreen({super.key});

  @override
  State<QuranScreen> createState() => _QuranScreenState();
}

class _QuranScreenState extends State<QuranScreen> {
  String _query = '';
  bool _showJuz = false;

  @override
  void initState() {
    super.initState();
    Settings.lastPage.addListener(_lastPageChanged);
  }

  void _lastPageChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    Settings.lastPage.removeListener(_lastPageChanged);
    super.dispose();
  }

  Future<void> _openPage(MushafIndex index, int page) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => MushafReader(index: index, initialPage: page),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('مصحف المدينة النبوية'),
        actions: [
          IconButton(
            tooltip: 'البحث في الآيات',
            icon: const Icon(Icons.search),
            onPressed: () => open(context, const VerseSearchScreen()),
          ),
          IconButton(
            tooltip: 'التفسير الميسر',
            icon: const Icon(Icons.menu_book),
            onPressed: () => open(context, const TafsirIndexScreen()),
          ),
        ],
      ),
      body: Loader<MushafIndex>(
        future: MushafIndex.data,
        builder: (index) => Loader<List<Surah>>(
          future: Repository.quran,
          builder: (quran) {
            final old = Settings.lastRead;
            final last = Settings.lastMushafPage ??
                (old == null ? null : index.pageFor(old.$1, old.$2));
            final list = quran
                .where(
                  (s) =>
                      normalizeArabic(s.name).contains(normalizeArabic(_query)),
                )
                .toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(16),
                      leading: const Icon(
                        Icons.auto_stories_outlined,
                        size: 34,
                      ),
                      title: const Text('رواية حفص عن عاصم'),
                      subtitle: Text(
                        last == null
                            ? '٦٠٤ صفحة • قراءة بدون إنترنت'
                            : 'متابعة القراءة من صفحة ${arabicNumber(last)}',
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                      onTap: () => _openPage(index, last ?? 1),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('السور'),
                        icon: Icon(Icons.list_alt),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('الأجزاء'),
                        icon: Icon(Icons.bookmarks_outlined),
                      ),
                    ],
                    selected: {_showJuz},
                    onSelectionChanged: (v) =>
                        setState(() => _showJuz = v.first),
                  ),
                ),
                if (!_showJuz)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'ابحث باسم السورة',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => setState(() => _query = v.trim()),
                    ),
                  ),
                Expanded(
                  child: _showJuz
                      ? ListView.builder(
                          itemCount: 30,
                          itemBuilder: (_, i) => ListTile(
                            leading: CircleAvatar(
                              child: Text(arabicNumber(i + 1)),
                            ),
                            title: Text('الجزء ${arabicNumber(i + 1)}'),
                            trailing: Text(
                              'ص ${arabicNumber(index.pageForJuz(i + 1))}',
                            ),
                            onTap: () =>
                                _openPage(index, index.pageForJuz(i + 1)),
                          ),
                        )
                      : list.isEmpty
                          ? const Center(child: Text('لا توجد سورة بهذا الاسم'))
                          : ListView.builder(
                              itemCount: list.length,
                              itemBuilder: (_, i) {
                                final s = list[i];
                                final page = index.pageFor(s.id);
                                return ListTile(
                                  leading: CircleAvatar(
                                    child: Text(arabicNumber(s.id)),
                                  ),
                                  title: Text(s.name),
                                  subtitle: Text(
                                    '${s.meccan ? 'مكية' : 'مدنية'} · ${arabicNumber(s.verses.length)} آية',
                                  ),
                                  trailing: Text('ص ${arabicNumber(page)}'),
                                  onTap: () => _openPage(index, page),
                                );
                              },
                            ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

String arabicNumber(int n) =>
    n.toString().split('').map((d) => '٠١٢٣٤٥٦٧٨٩'[int.parse(d)]).join();

class MushafReader extends StatefulWidget {
  const MushafReader({
    super.key,
    required this.index,
    required this.initialPage,
  });

  final MushafIndex index;
  final int initialPage;

  @override
  State<MushafReader> createState() => _MushafReaderState();
}

class _MushafReaderState extends State<MushafReader> {
  late int _page = widget.initialPage.clamp(1, MushafIndex.pageCount).toInt();
  late final PageController _controller = PageController(
    initialPage: _page - 1,
  );

  @override
  void initState() {
    super.initState();
    Settings.saveMushafPage(_page);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int page) {
    if (page < 1 || page > MushafIndex.pageCount) return;
    _controller.jumpToPage(page - 1);
  }

  Future<void> _choosePage() async {
    var input = '$_page';
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('انتقل إلى صفحة'),
        content: TextFormField(
          initialValue: input,
          onChanged: (value) => input = value,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: '١ – ٦٠٤'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final value = input.trim().split('').map((c) {
                final a = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
                final p = '۰۱۲۳۴۵۶۷۸۹'.indexOf(c);
                return a >= 0
                    ? '$a'
                    : p >= 0
                        ? '$p'
                        : c;
              }).join();
              final number = int.tryParse(value);
              if (number != null &&
                  number >= 1 &&
                  number <= MushafIndex.pageCount) {
                Navigator.pop(context, number);
              }
            },
            child: const Text('انتقال'),
          ),
        ],
      ),
    );
    if (mounted && selected != null) _go(selected);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('صفحة ${arabicNumber(_page)}'),
        actions: [
          const FontSizeButton(),
          IconButton(
            tooltip: 'تفسير آيات الصفحة',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => open(
              context,
              TafsirPageScreen(index: widget.index, page: _page),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'خيارات المصحف',
            onSelected: (value) async {
              if (value == 'appearance') {
                await showAppearanceSheet(context);
              } else if (value == 'page') {
                await _choosePage();
              } else if (value == 'bookmark') {
                if (Settings.mushafBookmark != null) {
                  _go(Settings.mushafBookmark!);
                }
              } else if (value == 'save') {
                await Settings.saveMushafBookmark(_page);
                if (!context.mounted) return;
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حفظ العلامة')),
                );
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'appearance', child: Text('المظهر والوضع الليلي')),
              const PopupMenuItem(
                  value: 'page', child: Text('انتقال إلى صفحة')),
              const PopupMenuItem(
                  value: 'save', child: Text('حفظ علامة القراءة')),
              PopupMenuItem(
                value: 'bookmark',
                enabled: Settings.mushafBookmark != null,
                child: const Text('الذهاب للعلامة المحفوظة'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              // Directionality موروثة من لغة التطبيق العربية: الصفحات من اليمين لليسار.
              itemCount: MushafIndex.pageCount,
              onPageChanged: (i) {
                if (i + 1 == _page + 1) DailyStore.instance.markPage(_page);
                setState(() => _page = i + 1);
                Settings.saveMushafPage(i + 1);
              },
              itemBuilder: (context, i) => DigitalMushafPage(
                index: widget.index,
                key: ValueKey(i),
                page: i + 1,
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'الصفحة السابقة',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _page > 1 ? () => _go(_page - 1) : null,
                ),
                IconButton(
                  tooltip: 'احتسب هذه الصفحة في وردي',
                  icon: const Icon(Icons.check_circle_outline),
                  onPressed: () async {
                    await DailyStore.instance.markPage(_page);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم احتساب الصفحة في الورد'),
                      ),
                    );
                  },
                ),
                Expanded(
                  child: TextButton(
                    onPressed: _choosePage,
                    child: Text('${arabicNumber(_page)} / ٦٠٤'),
                  ),
                ),
                IconButton(
                  tooltip: 'الصفحة التالية',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _page < MushafIndex.pageCount
                      ? () => _go(_page + 1)
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DigitalMushafPage extends StatelessWidget {
  const DigitalMushafPage({super.key, required this.index, required this.page});
  final MushafIndex index;
  final int page;

  void showVerse(BuildContext context, Surah surah, int ayah) {
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, showDragHandle: true,
      builder: (context) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .65,
        child: Loader<List<List<TafsirEntry>>>(
          future: TafsirRepository.data,
          builder: (data) => ListView(padding: const EdgeInsets.all(24), children: [
            Text('التفسير الميسر • ${surah.name} • ${arabicNumber(ayah)}', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Text(surah.verses[ayah - 1], style: const TextStyle(fontFamily: 'AmiriQuran', fontSize: 30, height: 2)),
            const Divider(),
            Text(data[surah.id - 1][ayah - 1].text, style: const TextStyle(fontSize: 20, height: 1.8)),
            if (data[surah.id - 1][ayah - 1].footnotes.isNotEmpty)
              Text(data[surah.id - 1][ayah - 1].footnotes),
          ]),
        ),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Loader<List<Surah>>(
    future: Repository.quran,
    builder: (quran) => ValueListenableBuilder<double>(
      valueListenable: Settings.fontSize,
      builder: (context, size, _) {
        final start = index.pages[page - 1];
        final end = page < MushafIndex.pageCount ? index.pages[page] : (115, 1);
        final colors = Theme.of(context).colorScheme;
        return ListView(padding: const EdgeInsets.all(18), children: [
          for (final surah in quran.where((s) => s.id >= start.$1 && s.id <= end.$1))
            if (surah.id < end.$1 || end.$2 > 1) ...[
              if (surah.id != start.$1 || start.$2 == 1) ...[
                Container(padding: const EdgeInsets.all(12), margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(border: Border.all(color: colors.primary), borderRadius: BorderRadius.circular(16)),
                  child: Text('سورة ${surah.name}', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'AmiriQuran', fontSize: 30, color: colors.primary))),
                if (surah.id != 1 && surah.id != 9)
                  const Text('بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'AmiriQuran', fontSize: 25)),
              ],
              Wrap(alignment: WrapAlignment.center, children: [
                for (int a = surah.id == start.$1 ? start.$2 : 1;
                    a <= surah.verses.length && (surah.id != end.$1 || a < end.$2); a++)
                  InkWell(onTap: () => showVerse(context, surah, a),
                    child: Text('${surah.verses[a - 1]} ۞${arabicNumber(a)} ', textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'AmiriQuran', fontSize: size, height: 2.1))),
              ]),
            ],
          const SizedBox(height: 16),
          Text('اضغط على الآية لعرض تفسيرها', textAlign: TextAlign.center, style: TextStyle(color: colors.primary)),
        ]);
      },
    ),
  );
}
