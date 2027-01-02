import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'dart:io';

import '../data/ayah_marks.dart';
import '../data/mushaf.dart';
import '../data/repository.dart';
import '../services/audio.dart' show normalizeArabic;
import '../services/settings.dart';
import '../services/daily_store.dart';
import '../services/mushaf_images.dart';
import 'tafsir.dart';
import 'common.dart';
import 'appearance.dart';
import 'ayah_actions.dart';
import 'listen.dart' show MiniPlayer;

/// The Mushaf tab: choose the mushaf, then read.
class QuranScreen extends StatelessWidget {
  const QuranScreen({super.key});

  Future<void> _start(
      BuildContext context, MushafIndex index, bool madinah) async {
    await Settings.setMadinahMushaf(madinah);
    if (!context.mounted) return;
    final old = Settings.lastRead;
    final page = Settings.lastMushafPage ??
        (old == null ? 1 : index.pageFor(old.$1, old.$2));
    open(context, MushafReader(index: index, initialPage: page));
  }

  @override
  Widget build(BuildContext context) {
    Widget option(IconData icon, String title, String subtitle,
            VoidCallback onTap) =>
        Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Icon(icon, size: 48,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 10),
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(subtitle, textAlign: TextAlign.center),
              ]),
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('المصحف')),
      body: Loader<MushafIndex>(
        future: MushafIndex.data,
        builder: (index) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            option(Icons.palette_outlined, 'مصحف التجويد',
                'المصحف المجوّد الملوّن بأحكام التجويد',
                () => _start(context, index, false)),
            const SizedBox(height: 12),
            option(Icons.auto_stories_outlined, 'مصحف المدينة',
                'المصحف العادي بدون ألوان',
                () => _start(context, index, true)),
            const SizedBox(height: 12),
            const Text('في أي مصحف: اضغط على الآية للاستماع أو التفسير.',
                textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const _DownloadMushafTile(MushafEdition.tajweed),
            const _DownloadMushafTile(MushafEdition.madinah),
          ],
        ),
      ),
    );
  }
}

/// A button naming the current mushaf; pressing it offers the two choices.
class _EditionSwitch extends StatelessWidget {
  const _EditionSwitch();

  Future<void> _choose(BuildContext context) async {
    final current = Settings.madinahMushaf.value;
    final picked = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        Widget option(
                bool madinah, IconData icon, String title, String subtitle) =>
            ListTile(
              leading: Icon(icon),
              title: Text(title),
              subtitle: Text(subtitle),
              trailing: madinah == current ? const Icon(Icons.check) : null,
              selected: madinah == current,
              onTap: () => Navigator.pop(context, madinah),
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('اختر المصحف',
                style: Theme.of(context).textTheme.titleLarge),
            option(false, Icons.palette_outlined, 'مصحف التجويد',
                'ملوّن بأحكام التجويد'),
            option(true, Icons.auto_stories_outlined, 'مصحف المدينة',
                'المصحف العادي بدون ألوان'),
            const SizedBox(height: 8),
          ]),
        );
      },
    );
    if (picked != null) await Settings.setMadinahMushaf(picked);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Settings.madinahMushaf,
        builder: (context, madinah, _) => FilledButton.tonalIcon(
          onPressed: () => _choose(context),
          icon: const Icon(Icons.swap_horiz),
          label: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(madinah ? 'مصحف المدينة' : 'مصحف التجويد'),
            const Icon(Icons.arrow_drop_down),
          ]),
        ),
      );
}

class _DownloadMushafTile extends StatelessWidget {
  const _DownloadMushafTile(this.edition);
  final MushafEdition edition;

  @override
  Widget build(BuildContext context) {
    final images = MushafImages.instance;
    return AnimatedBuilder(
      animation: images,
      builder: (context, _) {
        final busy = images.downloadingEdition == edition;
        final name = edition == MushafEdition.madinah
            ? 'مصحف المدينة'
            : 'مصحف التجويد';
        return Card(
          child: ListTile(
            leading: Icon(busy
                ? Icons.stop_circle_outlined
                : Icons.download_for_offline_outlined),
            title: Text(busy
                ? 'جارٍ تحميل $name ${images.downloaded} / 604'
                : images.isComplete(edition)
                    ? '$name محفوظ على الهاتف'
                    : 'تحميل $name كاملًا'),
            subtitle: busy
                ? LinearProgressIndicator(
                    value: images.downloaded / MushafImages.pageCount)
                : Text(
                    'حوالي ${edition.megabytes} ميجا • للقراءة بدون إنترنت'),
            onTap: () async {
              if (busy) {
                images.stop();
                return;
              }
              if (images.downloadingAll) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('انتظر انتهاء التحميل الحالي أو أوقفه.')));
                return;
              }
              try {
                await images.downloadAll(edition,
                    dark: Theme.of(context).brightness == Brightness.dark &&
                        Settings.nightMushaf.value);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text(
                        'توقف التحميل. تحقق من الإنترنت ثم اضغط للمتابعة.')),
                  );
                }
              }
            },
          ),
        );
      },
    );
  }
}

MushafEdition _selectedEdition() => Settings.madinahMushaf.value
    ? MushafEdition.madinah
    : MushafEdition.tajweed;

/// Surah and juz index. Returns the chosen page to the reader.
class QuranIndexScreen extends StatefulWidget {
  const QuranIndexScreen({super.key});

  @override
  State<QuranIndexScreen> createState() => _QuranIndexScreenState();
}

class _QuranIndexScreenState extends State<QuranIndexScreen> {
  String _query = '';
  bool _showJuz = false;

  void _openPage(MushafIndex index, int page) => Navigator.pop(context, page);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الفهرس'),
        actions: [
          const AyahReciterButton(),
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
            final list = quran
                .where(
                  (s) =>
                      normalizeArabic(s.name).contains(normalizeArabic(_query)),
                )
                .toList();
            return Column(
              children: [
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

class _MushafReaderState extends State<MushafReader>
    with WidgetsBindingObserver {
  late int _page = widget.initialPage.clamp(1, MushafIndex.pageCount).toInt();
  late final PageController _controller = PageController(
    initialPage: _page - 1,
  );
  bool _bars = true;
  double? _slide;
  final _zoom = TransformationController();
  bool _zoomed = false;
  Size _pageSize = Size.zero;

  // How the current touch began, to tell a page turn from moving the page.
  bool _atLeftEdge = false;
  bool _atRightEdge = false;
  int _fingers = 0;

  // A page counts for the ward once it has been open long enough to be read:
  // after 30 seconds, or after 5 if the reader turns on to the next one.
  Timer? _readTimer;
  DateTime _pageOpened = DateTime.now();
  bool _wardDone = true;

  void _startPage() {
    _pageOpened = DateTime.now();
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(seconds: 30), () {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        DailyStore.instance.markPage(_page);
      }
    });
  }

  void _wardProgress() {
    final done = DailyStore.instance.quranDone;
    if (done && !_wardDone && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أتممت ورد القرآن لهذا اليوم، تقبّل الله منك')));
    }
    _wardDone = done;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && DailyStore.instance.ready) {
      _readTimer?.cancel();
      DailyStore.instance.noteInterrupted();
    } else if (state == AppLifecycleState.resumed) {
      _startPage();
    }
  }

  @override
  void initState() {
    super.initState();
    Settings.saveMushafPage(_page);
    Settings.madinahMushaf.addListener(_editionChanged);
    WidgetsBinding.instance.addObserver(this);
    if (DailyStore.instance.ready) {
      _wardDone = DailyStore.instance.quranDone;
      DailyStore.instance.addListener(_wardProgress);
      _startPage();
    }
  }

  void _editionChanged() {
    _zoom.value = Matrix4.identity();
    setState(() => _zoomed = false);
  }

  @override
  void dispose() {
    Settings.madinahMushaf.removeListener(_editionChanged);
    WidgetsBinding.instance.removeObserver(this);
    _readTimer?.cancel();
    if (DailyStore.instance.ready) {
      DailyStore.instance.removeListener(_wardProgress);
      DailyStore.instance.noteInterrupted();
    }
    _controller.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _setZoom(double scale) {
    final s = scale.clamp(1.0, 4.0).toDouble();
    // Magnify around the middle of the page.
    _zoom.value = Matrix4.diagonal3Values(s, s, 1)
      ..setTranslationRaw(
          _pageSize.width * (1 - s) / 2, _pageSize.height * (1 - s) / 2, 0);
    setState(() => _zoomed = s > 1.01);
  }

  /// +1 makes the page bigger, -1 smaller.
  void _resize(int step) =>
      _setZoom(_zoom.value.getMaxScaleOnAxis() + step * 0.5);

  void _touchStart(ScaleStartDetails details) {
    final x = _zoom.value.getTranslation().x;
    final s = _zoom.value.getMaxScaleOnAxis();
    _atLeftEdge = x >= -2;
    _atRightEdge = x <= _pageSize.width * (1 - s) + 2;
    _fingers = details.pointerCount;
  }

  /// A zoomed page turns with a sideways swipe that begins at its edge, in the
  /// same direction as an unzoomed one.
  void _touchEnd(ScaleEndDetails details) {
    final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
    final speed = details.velocity.pixelsPerSecond;
    final sideways =
        _fingers == 1 && speed.dx.abs() > 250 && speed.dx.abs() > speed.dy.abs();
    final wasZoomed = _zoomed;
    setState(() => _zoomed = zoomed);
    if (!wasZoomed || !zoomed || !sideways) return;
    if (speed.dx > 0 && _atLeftEdge) _go(_page + 1);
    if (speed.dx < 0 && _atRightEdge) _go(_page - 1);
  }

  /// A new page keeps the size and opens at its top, in the middle.
  void _keepZoom() {
    final s = _zoom.value.getMaxScaleOnAxis();
    if (s <= 1.01) {
      _zoom.value = Matrix4.identity();
      _zoomed = false;
      return;
    }
    _zoom.value = Matrix4.diagonal3Values(s, s, 1)
      ..setTranslationRaw(_pageSize.width * (1 - s) / 2, 0, 0);
  }

  void _go(int page) {
    if (page < 1 || page > MushafIndex.pageCount) return;
    _controller.jumpToPage(page - 1);
  }

  Future<void> _openIndex() async {
    final page = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => const QuranIndexScreen()),
    );
    if (mounted && page != null) _go(page);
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

  /// The ayat of the open page, as the edition on screen breaks its pages.
  Future<void> _chooseAyah({required bool listen}) async {
    final quran = await Repository.quran;
    final marks = await AyahMarks.load(_selectedEdition());
    if (!mounted) return;
    final ayat = [
      for (final position in marks.onPage(_page))
        AyahMarks.verse(quran, position),
    ];
    final picked = await showModalBottomSheet<(Surah, int)>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListView(children: [
        ListTile(title: Text(listen ? 'ابدأ من أي آية؟' : 'آيات الصفحة')),
        for (final item in ayat)
          ListTile(
            title: Text(
                'سورة ${item.$1.name} · الآية ${arabicNumber(item.$2)}'),
            subtitle: Text(item.$1.verses[item.$2 - 1],
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'AmiriQuran')),
            onTap: () => Navigator.pop(context, item),
          ),
      ]),
    );
    if (picked == null || !mounted) return;
    if (listen) {
      await listenToAyah(context, picked.$1, picked.$2);
      return;
    }
    await _ayahActions(picked.$1, picked.$2);
  }

  /// What a touch on an ayah offers: listening or its tafsir.
  Future<void> _ayahActions(Surah surah, int ayah) async {
    final action = await showAyahActions(context, surah, ayah);
    if (!mounted) return;
    if (action == AyahAction.tafsir) {
      await showVerseTafsir(context, surah, ayah);
    } else if (action == AyahAction.listen) {
      await listenToAyah(context, surah, ayah);
    }
  }

  void _toggleBars() => setState(() => _bars = !_bars);

  Future<void> _saveBookmark() async {
    await Settings.saveMushafBookmark(_page);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('تم حفظ العلامة')));
  }

  Widget _button(IconData icon, String label, VoidCallback? action) =>
      IconButton(tooltip: label, icon: Icon(icon), onPressed: action);

  Widget _topBar() => _ReaderBar(children: [
        _button(Icons.arrow_back, 'رجوع', () => Navigator.pop(context)),
        _button(Icons.bookmark_add_outlined, 'حفظ علامة القراءة',
            _saveBookmark),
        if (!Settings.madinahMushaf.value)
          _button(Icons.palette_outlined, 'دليل ألوان التجويد',
              () => showTajweedLegend(context)),
        _button(Icons.dark_mode_outlined, 'المظهر والوضع الليلي',
            () => showAppearanceSheet(context)),
        _button(Icons.list_alt, 'الفهرس', _openIndex),
      ]);

  Widget _bottomBar() => _ReaderBar(children: [
        _button(Icons.search, 'البحث في الآيات',
            () => open(context, const VerseSearchScreen())),
        _button(Icons.menu_book_outlined, 'تفسير آيات الصفحة',
            () => open(context,
                TafsirPageScreen(index: widget.index, page: _page))),
        _button(Icons.format_list_numbered_rtl, 'آيات الصفحة',
            () => _chooseAyah(listen: false)),
        _button(Icons.play_arrow, 'سماع وتكرار',
            () => _chooseAyah(listen: true)),
        _button(
          Icons.bookmarks_outlined,
          'الذهاب للعلامة المحفوظة',
          Settings.mushafBookmark == null
              ? null
              : () => _go(Settings.mushafBookmark!),
        ),
        _button(Icons.check_circle_outline, 'احتسب هذه الصفحة في وردي',
            () async {
          await DailyStore.instance.markPage(_page);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم احتساب الصفحة في الورد')));
        }),
        const AyahReciterButton(),
      ]);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          if (_bars) _topBar(),
          if (_bars) const _EditionSwitch(),
          if (_bars && DailyStore.instance.ready) const _WardProgressBar(),
          Expanded(
            child: GestureDetector(
              // A tap on an ayah opens its choices; a long press, or a tap
              // away from the text, shows or hides the toolbars.
              onTap: _toggleBars,
              onLongPress: _toggleBars,
              child: Stack(children: [
                LayoutBuilder(builder: (context, box) {
                  _pageSize = box.biggest;
                  return InteractiveViewer(
                    transformationController: _zoom,
                    minScale: 1,
                    maxScale: 4,
                    panEnabled: _zoomed,
                    onInteractionStart: _touchStart,
                    onInteractionUpdate: (details) {
                      if (details.pointerCount > _fingers) {
                        _fingers = details.pointerCount;
                      }
                    },
                    onInteractionEnd: _touchEnd,
                    child: PageView.builder(
                  controller: _controller,
                  // While zoomed, dragging moves the page; _touchEnd turns it.
                  physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                  // الاتجاه موروث من لغة التطبيق: الصفحات من اليمين لليسار.
                  itemCount: MushafIndex.pageCount,
                  onPageChanged: (i) {
                    _keepZoom();
                    if (i + 1 == _page + 1 &&
                        DateTime.now().difference(_pageOpened) >=
                            const Duration(seconds: 5)) {
                      DailyStore.instance.markPage(_page);
                    }
                    setState(() => _page = i + 1);
                    if (DailyStore.instance.ready) _startPage();
                    Settings.saveMushafPage(i + 1);
                  },
                  itemBuilder: (context, i) {
                    final edition = _selectedEdition();
                    return MushafImagePage(
                        index: widget.index,
                        edition: edition,
                        key: ValueKey('${edition.name}-$i'),
                        page: i + 1,
                        onAyah: _ayahActions,
                        onBlank: _toggleBars);
                  },
                ),
                  );
                }),
                // At the bottom, clear of the text being read.
                if (_zoomed)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: Row(
                      textDirection: TextDirection.ltr,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'الصفحة التالية',
                          icon: const Icon(Icons.keyboard_double_arrow_left),
                          onPressed: () => _go(_page + 1),
                        ),
                        const SizedBox(width: 24),
                        IconButton.filledTonal(
                          tooltip: 'الصفحة السابقة',
                          icon: const Icon(Icons.keyboard_double_arrow_right),
                          onPressed: () => _go(_page - 1),
                        ),
                      ],
                    ),
                  ),
                if (_bars)
                  PositionedDirectional(
                    end: 8,
                    bottom: 8,
                    child: Column(children: [
                      IconButton.filledTonal(
                        tooltip: 'تكبير',
                        icon: const Icon(Icons.zoom_in),
                        onPressed: () => _resize(1),
                      ),
                      IconButton.filledTonal(
                        tooltip: 'تصغير',
                        icon: const Icon(Icons.zoom_out),
                        onPressed: () => _resize(-1),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),
          if (_bars) const MiniPlayer(),
          if (_bars) ...[
            Row(children: [
              Expanded(
                child: Slider(
                  value: _slide ?? _page.toDouble(),
                  min: 1,
                  max: MushafIndex.pageCount.toDouble(),
                  onChanged: (v) => setState(() => _slide = v),
                  onChangeEnd: (v) {
                    setState(() => _slide = null);
                    _go(v.round());
                  },
                ),
              ),
              TextButton(
                onPressed: _choosePage,
                child: Text(
                    '${arabicNumber((_slide ?? _page.toDouble()).round())} / ٦٠٤'),
              ),
            ]),
            _bottomBar(),
          ],
        ]),
      ),
    );
  }
}

/// What each colour of the tajweed pages means: day shade, night shade, rule.
const _tajweedColors = <(Color, Color, String, String)>[
  (Color(0xFFB7001F), Color(0xFFD90101), 'مد لازم', 'يُمدّ ٦ حركات، مثل: ٱلضَّآلِّينَ'),
  (Color(0xFFF40000), Color(0xFFFF5E8E), 'مد متصل أو منفصل', 'يُمدّ ٤ أو ٥ حركات، مثل: شَآءَ'),
  (Color(0xFFFF7B00), Color(0xFFFF8E3B), 'مد عارض للسكون ونحوه', '٢ أو ٤ أو ٦ حركات عند الوقف، مثل: ٱلْعَٰلَمِينَ'),
  (Color(0xFFC2A255), Color(0xFFAA8A1C), 'مد طبيعي', 'يُمدّ حركتين'),
  (Color(0xFF09B000), Color(0xFF26B55D), 'غنّة (ومنها الإخفاء)', 'صوت من الأنف مقدار حركتين، مثل: مِن نِّعْمَةٍ'),
  (Color(0xFF2FADFF), Color(0xFF00DEFF), 'قلقلة', 'حروف «قطب جد» الساكنة، مثل: أَحَدْ'),
  (Color(0xFF3F48E6), Color(0xFF3C84D5), 'تفخيم', 'الراء المفخمة وحروف الاستعلاء، مثل: خَٰلِدِينَ'),
  (Color(0xFFADADAD), Color(0xFF999999), 'حرف لا يُنطق', 'ساكت أو مدغم، مثل همزة الوصل أثناء الوصل'),
];

Future<void> showTajweedLegend(BuildContext context) {
  final night = Settings.nightMushaf.value &&
      Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('دليل ألوان التجويد',
                style: Theme.of(context).textTheme.titleLarge),
            for (final row in _tajweedColors)
              ListTile(
                dense: true,
                leading: CircleAvatar(
                    radius: 13, backgroundColor: night ? row.$2 : row.$1),
                title: Text(row.$3),
                subtitle: Text(row.$4),
              ),
            const Text(
              'الألوان للتذكير فقط، والنطق الصحيح يُؤخذ بالتلقي من شيخ متقن.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}

/// How much of today's ward has been read, and how much is left.
class _WardProgressBar extends StatelessWidget {
  const _WardProgressBar();

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: DailyStore.instance,
        builder: (context, _) {
          final store = DailyStore.instance;
          final left = store.remainingLabel;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(children: [
              Text(
                left == null
                    ? 'أتممت وردك اليوم (${store.sizeLabel}) ✓'
                    : 'وردك ${store.sizeLabel} • باقي $left',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                  value: (store.pages.length / store.goal)
                      .clamp(0.0, 1.0)
                      .toDouble()),
            ]),
          );
        },
      );
}

class _ReaderBar extends StatelessWidget {
  const _ReaderBar({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [for (final child in children) Flexible(child: child)],
      ),
    );
  }
}

/// One page image of the chosen edition, downloaded once then read offline.
class MushafImagePage extends StatefulWidget {
  const MushafImagePage(
      {super.key,
      required this.index,
      required this.page,
      required this.edition,
      this.onAyah,
      this.onBlank});
  final void Function(Surah surah, int ayah)? onAyah;
  final VoidCallback? onBlank;
  final MushafIndex index;
  final int page;
  final MushafEdition edition;
  @override
  State<MushafImagePage> createState() => _MushafImagePageState();
}

class _MushafImagePageState extends State<MushafImagePage> {
  Future<File>? _file;
  bool? _dark;

  Future<void> _tap(double fx, double fy) async {
    final marks = await AyahMarks.load(widget.edition);
    final position = marks.ayahAt(widget.page, fx, fy);
    if (position == null) {
      if (mounted) widget.onBlank?.call();
      return;
    }
    final quran = await Repository.quran;
    if (!mounted) return;
    final (surah, ayah) = AyahMarks.verse(quran, position);
    widget.onAyah?.call(surah, ayah);
  }

  void _load(bool dark) {
    _dark = dark;
    final images = MushafImages.instance;
    _file = images.page(widget.edition, widget.page, dark: dark);
    // Fetch the next page ahead of the swipe; a failure is retried later.
    if (widget.page < MushafImages.pageCount) {
      images
          .page(widget.edition, widget.page + 1, dark: dark)
          .then((_) {}, onError: (_) {});
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Settings.nightMushaf,
        builder: (context, night, _) {
          final dark = night && Theme.of(context).brightness == Brightness.dark;
          if (_dark != dark) _load(dark);
          final paper = dark ? const Color(0xFF0D0F12) : Colors.white;
          return ColoredBox(
            color: paper,
            child: FutureBuilder<File>(
              key: ValueKey(dark),
              future: _file,
              builder: (context, snapshot) {
                if (snapshot.hasError) return _offline(dark);
                final file = snapshot.data;
                if (file == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                // The Madinah pages are ink only: recolour it for the night.
                final madinah = widget.edition == MushafEdition.madinah;
                return LayoutBuilder(builder: (context, box) {
                  final picture = Image.file(file,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.medium,
                      color: madinah && dark ? const Color(0xFFECE6D8) : null,
                      colorBlendMode: BlendMode.srcIn,
                      semanticLabel: 'صفحة المصحف ${widget.page}',
                      errorBuilder: (_, __, ___) => _offline(dark));
                  // Sized exactly to the page, so a touch maps onto it.
                  final image = AspectRatio(
                    aspectRatio: madinah ? 3 / 4 : 1 / 2,
                    child: LayoutBuilder(
                      builder: (context, size) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (tap) => _tap(
                            tap.localPosition.dx / size.maxWidth,
                            tap.localPosition.dy / size.maxHeight),
                        child: picture,
                      ),
                    ),
                  );
                  // In landscape the page fills the width and scrolls.
                  return box.maxWidth > box.maxHeight
                      ? SingleChildScrollView(
                          child: SizedBox(
                              width: box.maxWidth,
                              height: box.maxWidth * (madinah ? 4 / 3 : 2),
                              child: image))
                      : Center(child: image);
                });
              },
            ),
          );
        },
      );

  /// Without the image the digital text is still readable offline.
  Widget _offline(bool dark) => Column(children: [
        Material(
          child: ListTile(
            leading: const Icon(Icons.cloud_off),
            title: const Text('صفحة المصحف تحتاج إنترنت أول مرة'),
            subtitle: const Text('يظهر النص الرقمي الآن'),
            trailing: IconButton(
              tooltip: 'إعادة المحاولة',
              icon: const Icon(Icons.refresh),
              onPressed: () => setState(() => _load(dark)),
            ),
          ),
        ),
        Expanded(
            child: DigitalMushafPage(index: widget.index, page: widget.page)),
      ]);
}

class DigitalMushafPage extends StatelessWidget {
  const DigitalMushafPage({super.key, required this.index, required this.page});
  final MushafIndex index;
  final int page;

  Future<void> showVerse(BuildContext context, Surah surah, int ayah) async {
    final action = await showAyahActions(context, surah, ayah);
    if (!context.mounted) return;
    switch (action) {
      case AyahAction.tafsir:
        await showVerseTafsir(context, surah, ayah);
        return;
      case AyahAction.listen:
        await listenToAyah(context, surah, ayah);
        return;
      case null:
        return;
    }
  }

  @override
  Widget build(BuildContext context) => Loader<List<Surah>>(
    future: Repository.quran,
    builder: (quran) => ValueListenableBuilder<bool>(
      valueListenable: Settings.nightMushaf,
      builder: (context, nightEnabled, _) => ValueListenableBuilder<double>(
        valueListenable: Settings.fontSize,
        builder: (context, size, _) {
          final sections = index.sectionsForPage(quran, page);
          final dark =
              Theme.of(context).brightness == Brightness.dark && nightEnabled;
          final paper = dark
              ? const Color(0xFF162920)
              : const Color(0xFFFFF8E7);
          final ink = dark ? const Color(0xFFF4E8CF) : const Color(0xFF191E17);
          final ornament = dark
              ? const Color(0xFFB7AE7C)
              : const Color(0xFF897036);
          final banner = dark
              ? const Color(0xFF263D30)
              : const Color(0xFFE9E8D3);
          return LayoutBuilder(
            builder: (context, viewport) {
              return SingleChildScrollView(
                key: PageStorageKey('mushaf-$page'),
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 650,
                      minHeight: (viewport.maxHeight - 14)
                          .clamp(0.0, double.infinity)
                          .toDouble(),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: paper,
                        border: Border.all(color: ornament, width: 1.6),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                        decoration: BoxDecoration(
                          border: Border.all(color: ornament, width: 0.8),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  sections.first.surah.name,
                                  style: TextStyle(
                                    color: ornament,
                                    fontFamily: 'AmiriQuran',
                                    fontSize: 19,
                                  ),
                                ),
                                Text(
                                  'الجزء ${arabicNumber(index.juzForPage(page))}',
                                  style: TextStyle(
                                    color: ornament,
                                    fontFamily: 'AmiriQuran',
                                    fontSize: 19,
                                  ),
                                ),
                              ],
                            ),
                            Divider(height: 12, color: ornament),
                            for (final section in sections) ...[
                              if (section.first == 1) ...[
                                Container(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 7,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: banner,
                                    border: Border.all(color: ornament),
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '❖',
                                        style: TextStyle(
                                          color: ornament,
                                          fontSize: 15,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          'سورة ${section.surah.name}',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontFamily: 'AmiriQuran',
                                            color: ink,
                                            fontSize: 27,
                                            height: 1.8,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '❖',
                                        style: TextStyle(
                                          color: ornament,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (section.surah.id != 1 &&
                                    section.surah.id != 9)
                                  Text(
                                    'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'AmiriQuran',
                                      fontSize: size,
                                      height: 1.9,
                                      color: ink,
                                    ),
                                  ),
                              ],
                              _ConnectedVerses(
                                key: ValueKey((page, section.surah.id)),
                                surah: section.surah,
                                first: section.first,
                                last: section.last,
                                fontSize: size,
                                ink: ink,
                                ornament: ornament,
                                onTap: (ayah) =>
                                    showVerse(context, section.surah, ayah),
                                centered: page <= 2,
                              ),
                            ],
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(child: Divider(color: ornament)),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    '﴿${arabicNumber(page)}﴾',
                                    style: TextStyle(
                                      color: ornament,
                                      fontFamily: 'AmiriQuran',
                                      fontSize: 20,
                                    ),
                                  ),
                                ),
                                Expanded(child: Divider(color: ornament)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    ),
  );
}

/// Inline spans let words flow naturally across the whole line rather than
/// wrapping each verse as a separate block. The original verse string is kept.
class _ConnectedVerses extends StatefulWidget {
  const _ConnectedVerses({
    super.key,
    required this.surah,
    required this.first,
    required this.last,
    required this.fontSize,
    required this.ink,
    required this.ornament,
    required this.onTap,
    required this.centered,
  });
  final Surah surah;
  final int first, last;
  final double fontSize;
  final Color ink, ornament;
  final ValueChanged<int> onTap;
  final bool centered;

  @override
  State<_ConnectedVerses> createState() => _ConnectedVersesState();
}

class _ConnectedVersesState extends State<_ConnectedVerses> {
  final Map<int, TapGestureRecognizer> _taps = {};

  TapGestureRecognizer _tap(int ayah) => _taps.putIfAbsent(
    ayah,
    () => TapGestureRecognizer()..onTap = () => widget.onTap(ayah),
  );

  @override
  void dispose() {
    for (final tap in _taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      style: TextStyle(
        fontFamily: 'AmiriQuran',
        fontSize: widget.fontSize,
        height: 1.95,
        color: widget.ink,
      ),
      children: [
        for (var ayah = widget.first; ayah <= widget.last; ayah++) ...[
          TextSpan(text: widget.surah.verses[ayah - 1], recognizer: _tap(ayah)),
          TextSpan(
            text: ' ۝${arabicNumber(ayah)} ',
            recognizer: _tap(ayah),
            style: TextStyle(color: widget.ornament),
          ),
        ],
      ],
    ),
    textDirection: TextDirection.rtl,
    textAlign: widget.centered ? TextAlign.center : TextAlign.justify,
    textWidthBasis: TextWidthBasis.parent,
  );
}
