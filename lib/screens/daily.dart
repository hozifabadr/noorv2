import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';

import '../services/adhan.dart';
import 'listen.dart';

import 'package:timezone/timezone.dart' as tz;

import '../data/mushaf.dart';
import '../data/repository.dart';
import '../services/audio.dart';
import '../services/daily_store.dart';
import '../services/prayer.dart';
import '../services/reminders.dart';
import '../services/settings.dart';
import '../services/ward.dart';
import 'adhkar.dart';
import 'appearance.dart';
import '../theme/noor_theme.dart';
import '../theme/noor_wordmark.dart';
import 'common.dart';
import 'guide.dart';
import 'learn.dart';
import 'quran.dart';
import 'tafsir.dart';

String _clock(BuildContext context, DateTime time) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay(hour: time.hour, minute: time.minute),
      alwaysUse24HourFormat: true,
    );

Future<void> _continueMushaf(BuildContext context) async {
  final index = await MushafIndex.data;
  final old = Settings.lastRead;
  final page =
      Settings.lastMushafPage ??
      (old == null ? 1 : index.pageFor(old.$1, old.$2));
  if (context.mounted)
    open(context, MushafReader(index: index, initialPage: page));
}

class DailyScreen extends StatefulWidget {
  const DailyScreen({super.key});
  static final content = Future.wait<Object>([
    Repository.quran,
    Repository.nawawi,
  ]);

  @override
  State<DailyScreen> createState() => _DailyScreenState();
}

class _DailyScreenState extends State<DailyScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = PrayerPreferences.instance;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset('assets/branding/noor_icon.png', width: 34, height: 34),
            const SizedBox(width: 10),
            const NoorWordmark(size: 25),
          ],
        ),
        actions: [
          const AppearanceButton(),
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => open(context, const SettingsScreen()),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          const GuideButton(),
          AnimatedBuilder(
            animation: prefs,
            builder: (context, _) {
              final now = DateTime.now();
              final h = prefs.hijri(now);
              final months = [
                'محرم',
                'صفر',
                'ربيع الأول',
                'ربيع الآخر',
                'جمادى الأولى',
                'جمادى الآخرة',
                'رجب',
                'شعبان',
                'رمضان',
                'شوال',
                'ذو القعدة',
                'ذو الحجة',
              ];
              final fasting = prefs.fastingReason(
                DateTime(now.year, now.month, now.day + 1),
              );
              final dark = Theme.of(context).brightness == Brightness.dark;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: dark
                        ? const [Color(0xFF294F40), Color(0xFF1D382F)]
                        : const [Color(0xFF24634F), Color(0xFF103F32)],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${arabicNumber(h.hDay)} ${months[h.hMonth - 1]} ${arabicNumber(h.hYear)} هـ',
                                style: const TextStyle(
                                  color: Color(0xFFF7F4E9),
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Text(
                                'التاريخ الهجري تقديري',
                                style: TextStyle(
                                  color: Color(0xFFD5E6D9),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.calendar_month_outlined,
                          color: NoorTheme.gold,
                          size: 30,
                        ),
                      ],
                    ),
                    if (fasting != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'غدًا: صيام $fasting لمن استطاع',
                        style: const TextStyle(color: NoorTheme.gold),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFE3ECD9),
                          foregroundColor: const Color(0xFF174637),
                        ),
                        onPressed: () => _continueMushaf(context),
                        icon: const Icon(Icons.auto_stories_outlined),
                        label: const Text('متابعة قراءة القرآن'),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const PrayerSummary(),
          const SizedBox(height: 8),
          AnimatedBuilder(
            animation: DailyStore.instance,
            builder: (context, _) {
              final store = DailyStore.instance;
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.auto_stories)),
                  title: const Text('الورد اليومي'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store.quranDone
                            ? 'أتممت ورد القرآن (${store.sizeLabel}) ✓'
                            : 'وردك ${store.sizeLabel} • باقي ${store.remainingLabel}',
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: (store.pages.length / store.goal)
                            .clamp(0.0, 1.0)
                            .toDouble(),
                      ),
                    ],
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => open(context, const WardScreen()),
                ),
              );
            },
          ),
          Row(
            children: [
              Expanded(
                child: _DailyShortcut(
                  title: 'السبحة',
                  icon: Icons.touch_app_outlined,
                  onTap: () => open(context, const TasbeehScreen()),
                ),
              ),
              Expanded(
                child: _DailyShortcut(
                  title: 'القبلة',
                  icon: Icons.explore_outlined,
                  onTap: () => open(context, const QiblaScreen()),
                ),
              ),
            ],
          ),
          Loader<List<Object>>(
            future: DailyScreen.content,
            builder: (data) {
              final quran = data[0] as List<Surah>;
              final hadiths = data[1] as List<String>;
              final today = DateTime.now();
              final day = DateTime.utc(
                today.year,
                today.month,
                today.day,
              ).difference(DateTime.utc(2020)).inDays;
              final allVerses = [
                for (final surah in quran)
                  for (int i = 0; i < surah.verses.length; i++) (surah, i + 1),
              ];
              final selection = allVerses[day % allVerses.length];
              final hadithIndex = day % hadiths.length;
              return Column(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'آية اليوم',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            selection.$1.verses[selection.$2 - 1],
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'AmiriQuran',
                              fontSize: 27,
                              height: 1.9,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'سورة ${selection.$1.name} · الآية ${arabicNumber(selection.$2)}',
                          ),
                          TextButton.icon(
                            onPressed: () => open(
                              context,
                              TafsirSurahScreen(
                                surah: selection.$1,
                                initialAyah: selection.$2,
                              ),
                            ),
                            icon: const Icon(Icons.menu_book_outlined),
                            label: const Text('التفسير الميسر والسياق'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'حديث اليوم',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            hadiths[hadithIndex],
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 18, height: 1.8),
                          ),
                          TextButton(
                            onPressed: () => open(
                              context,
                              TextScreen(
                                title:
                                    'الحديث ${hadithIndex + 1} من الأربعين النووية',
                                body: hadiths[hadithIndex],
                              ),
                            ),
                            child: const Text('قراءة الحديث كاملًا'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DailyShortcut extends StatelessWidget {
  const _DailyShortcut({
    required this.title,
    required this.icon,
    required this.onTap,
  });
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: Icon(icon),
              ),
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class PrayerSummary extends StatelessWidget {
  const PrayerSummary({super.key});

  @override
  Widget build(BuildContext context) {
    final pref = PrayerPreferences.instance;
    return AnimatedBuilder(
      animation: pref,
      builder: (context, _) {
        final place = pref.place;
        final zone = pref.prayerZone;
        Map<String, DateTime> times = {};
        DateTime? now;
        if (place != null && zone != null) {
          now = tz.TZDateTime.now(zone);
          try {
            times = pref.times(now);
          } catch (_) {}
        }
        final upcoming = now == null
            ? <String>[]
            : times.entries
                  .where((e) => e.value.isAfter(now!))
                  .map((e) => e.key)
                  .toList();
        final next = upcoming.isEmpty ? null : upcoming.first;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'مواقيت الصلاة',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'الموقع وإعدادات الصلاة',
                      onPressed: () => open(context,
                          const ReminderScreen(section: NotifySection.location)),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ],
                ),
                if (times.isEmpty)
                  FilledButton.icon(
                    onPressed: () => open(context,
                          const ReminderScreen(section: NotifySection.location)),
                    icon: const Icon(Icons.location_on_outlined),
                    label: const Text('حدّد موقعك لحساب المواقيت'),
                  )
                else ...[
                  Text(place!.name),
                  if (next != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'الصلاة القادمة: $next · ${_clock(context, times[next]!)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context)
                              .colorScheme
                              .onPrimaryContainer,
                        ),
                      ),
                    ),
                  if (next == null) const Text('الصلاة القادمة: فجر الغد'),
                  const SizedBox(height: 10),
                  for (final e in times.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              e.key,
                              style: TextStyle(
                                fontWeight: e.key == next
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          Text(_clock(context, e.value)),
                        ],
                      ),
                    ),
                  const Divider(),
                  const Text('مواقيت محسوبة فلكيًا؛ راجع توقيت المسجد المحلي.'),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class WardScreen extends StatelessWidget {
  const WardScreen({super.key});

  Future<void> _openAdhkar(BuildContext context, String kind) async {
    final list = await Repository.adhkar;
    final found = list.where((c) => wardKindOf(c.title) == kind).toList();
    if (context.mounted && found.isNotEmpty) {
      open(context, DhikrScreen(category: found.first));
    }
  }

  Future<void> _chooseSize(BuildContext context) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('كم تقرأ كل يوم؟',
                style: Theme.of(context).textTheme.titleLarge),
            for (final (rubs, name) in const [
              (1, 'ربع'),
              (2, 'نصف حزب (ربعان)'),
              (4, 'حزب (٤ أرباع)'),
              (8, 'جزء (٨ أرباع)'),
              (16, 'جزءان'),
              (24, 'ثلاثة أجزاء'),
            ])
              ListTile(
                  title: Text(name),
                  onTap: () => Navigator.pop(context, rubs)),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('عدد صفحات أختاره'),
              onTap: () => Navigator.pop(context, 0),
            ),
          ]),
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    if (picked == 0) {
      await _numberDialog(context, khatma: false);
    } else {
      await DailyStore.instance.setGoalRubs(picked);
    }
  }

  Future<void> _chooseListen(BuildContext context) async {
    // A negative choice asks for a number: -1 quarters, -8 ajza.
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('كم تسمع كل يوم؟',
                style: Theme.of(context).textTheme.titleLarge),
            for (final (rubs, name) in const [
              (1, 'ربع'),
              (2, 'نصف حزب (ربعان)'),
              (4, 'حزب (٤ أرباع)'),
              (8, 'جزء (٨ أرباع)'),
              (16, 'جزءان'),
              (24, 'ثلاثة أجزاء'),
            ])
              ListTile(
                  title: Text(name),
                  onTap: () => Navigator.pop(context, rubs)),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('عدد أرباع أختاره'),
              onTap: () => Navigator.pop(context, -1),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('عدد أجزاء أختاره'),
              onTap: () => Navigator.pop(context, -8),
            ),
          ]),
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    var rubs = picked;
    if (picked < 0) {
      final unit = -picked;
      final count = await showDialog<int>(
        context: context,
        builder: (_) => _IntervalDialog(
          1,
          title: unit == 1 ? 'كم ربعًا كل يوم؟' : 'كم جزءًا كل يوم؟',
          min: 1,
          max: DailyStore.maxListenRubs ~/ unit,
          unit: unit == 1 ? 'ربع' : 'جزء',
        ),
      );
      if (count == null) return;
      rubs = count * unit;
    }
    await DailyStore.instance.setListenRubs(rubs);
  }

  Widget _listenCard(BuildContext context) {
    final prefs = PrayerPreferences.instance;
    final store = DailyStore.instance;
    final time = TimeOfDay(
        hour: prefs.listenMinutes ~/ 60, minute: prefs.listenMinutes % 60);
    return Card(
      child: Column(children: [
        ListTile(
          leading: const Icon(Icons.headphones),
          title: const Text('ورد السماع'),
          subtitle: Text(store.listenDone
              ? 'أتممت ورد السماع (${listenLabel(store.listenRubs)}) ✓'
              : 'وردك ${listenLabel(store.listenRubs)} • باقي ${listenLabel(store.listenLeft)}'),
          trailing: TextButton(
            onPressed: () => _chooseListen(context),
            child: const Text('تغيير'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LinearProgressIndicator(
            value: (store.listened / store.listenRubs)
                .clamp(0.0, 1.0)
                .toDouble(),
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('يُحسب تلقائيًا وأنت تسمع القرآن داخل التطبيق.'),
        ),
        SwitchListTile(
          title: const Text('ذكّرني بورد السماع'),
          value: prefs.listen,
          onChanged: (v) async {
            if (v && !prefs.enabled) {
              if (!await Reminders.instance.requestPermissions()) return;
              await prefs.setBool('remindersEnabled', true);
            }
            await prefs.setBool('reminderListen', v);
            await Reminders.instance.refresh();
          },
        ),
        if (prefs.listen)
          ListTile(
            title: const Text('موعد تذكير السماع'),
            trailing: Text(time.format(context)),
            onTap: () async {
              final t =
                  await showTimePicker(context: context, initialTime: time);
              if (t == null) return;
              await prefs.setInt('listenMinutes', t.hour * 60 + t.minute);
              await Reminders.instance.refresh();
            },
          ),
      ]),
    );
  }

  Widget _reminderCard(BuildContext context) {
    final prefs = PrayerPreferences.instance;
    return Card(
      child: Column(children: [
        SwitchListTile(
          title: const Text('ذكّرني بوردي'),
          subtitle: const Text(
              'في موعده، ثم عند العصر إن لم تكمله، وبعد ساعتين إن توقفت في منتصفه'),
          value: prefs.daily,
          onChanged: (v) async {
            if (v && !prefs.enabled) {
              if (!await Reminders.instance.requestPermissions()) return;
              await prefs.setBool('remindersEnabled', true);
            }
            await prefs.setBool('reminderDaily', v);
            await Reminders.instance.refresh();
          },
        ),
        if (prefs.daily)
          ListTile(
            title: const Text('موعد تذكير الورد'),
            trailing: Text(TimeOfDay(
                    hour: prefs.dailyMinutes ~/ 60,
                    minute: prefs.dailyMinutes % 60)
                .format(context)),
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(
                    hour: prefs.dailyMinutes ~/ 60,
                    minute: prefs.dailyMinutes % 60),
              );
              if (t == null) return;
              await prefs.setInt('dailyMinutes', t.hour * 60 + t.minute);
              await Reminders.instance.refresh();
            },
          ),
        if (prefs.daily && !prefs.enabled)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'الإشعارات متوقفة: أطفئ هذا المفتاح ثم شغّله لتفعيلها.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ]),
    );
  }

  Future<void> _numberDialog(
    BuildContext context, {
    required bool khatma,
  }) async {
    final store = DailyStore.instance;
    var input = khatma ? '${store.khatmaDays}' : '${store.goal}';
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          khatma ? 'مدة خطة الختمة بالأيام' : 'عدد صفحات الورد اليومي',
        ),
        content: TextFormField(
          initialValue: input,
          keyboardType: TextInputType.number,
          onChanged: (v) => input = v,
          decoration: const InputDecoration(hintText: 'من 1 إلى 604'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(input);
              if (value != null && value > 0 && value <= 604)
                Navigator.pop(context, value);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (result == null) return;
    if (khatma) {
      await store.startKhatma(result);
      if (context.mounted) {
        final index = await MushafIndex.data;
        if (context.mounted)
          open(context, MushafReader(index: index, initialPage: 1));
      }
    } else {
      await store.setGoal(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = DailyStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('وردي اليومي')),
      body: AnimatedBuilder(
        animation: Listenable.merge([store, PrayerPreferences.instance]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ورد القرآن',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      store.quranDone
                          ? 'أتممت وردك (${store.sizeLabel}) ✓'
                          : 'باقي ${store.remainingLabel}',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Text(
                        'وردك ${store.sizeLabel} • قرأت ${store.pages.length} من ${store.goal} صفحة'),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: (store.pages.length / store.goal)
                          .clamp(0.0, 1.0)
                          .toDouble(),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: () => _continueMushaf(context),
                      icon: const Icon(Icons.auto_stories),
                      label: const Text('تابع القراءة'),
                    ),
                    TextButton(
                      onPressed: () => _chooseSize(context),
                      child: const Text('تغيير مقدار الورد'),
                    ),
                  ],
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('أذكار وردي',
                        style: Theme.of(context).textTheme.titleLarge),
                    Wrap(spacing: 8, children: [
                      for (final e in wardAdhkarNames.entries)
                        FilterChip(
                          label: Text(e.value),
                          selected: store.adhkarChoice.contains(e.key),
                          onSelected: (v) => store.chooseAdhkar(e.key, v),
                        ),
                    ]),
                  ],
                ),
              ),
            ),
            for (final e in wardAdhkarNames.entries)
              if (store.adhkarChoice.contains(e.key))
                Card(
                  child: CheckboxListTile(
                    title: Text(e.value),
                    subtitle: !store.done(e.key) &&
                            store.dhikrLeft(e.key) != null
                        ? Text(
                            'باقي ${adhkarItemsLabel(store.dhikrLeft(e.key)!.where((v) => v > 0).length)}')
                        : null,
                    value: store.done(e.key),
                    onChanged: (v) => store.setDone(e.key, v ?? false),
                    secondary: IconButton(
                      tooltip: 'قراءة الأذكار',
                      icon: const Icon(Icons.menu_book),
                      onPressed: () => _openAdhkar(context, e.key),
                    ),
                  ),
                ),
            _reminderCard(context),
            _listenCard(context),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'خطة الختمة',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (store.khatmaStart != null) ...[
                      Text(
                        'خطة ${store.khatmaDays} يومًا · بدءًا من ${store.khatmaStart}',
                      ),
                      const SizedBox(height: 8),
                      Text('${store.khatmaPages} من 604 صفحة'),
                      LinearProgressIndicator(
                        value: (store.khatmaPages / 604)
                            .clamp(0.0, 1.0)
                            .toDouble(),
                      ),
                    ],
                    TextButton.icon(
                      icon: const Icon(Icons.event_note),
                      label: Text(
                        store.khatmaStart == null
                            ? 'ابدأ خطة ختمة'
                            : 'بدء خطة جديدة',
                      ),
                      onPressed: () => _numberDialog(context, khatma: true),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TasbeehScreen extends StatelessWidget {
  const TasbeehScreen({super.key});
  static const _phrases = [
    'سبحان الله',
    'الحمد لله',
    'الله أكبر',
    'أستغفر الله',
    'لا إله إلا الله',
  ];

  @override
  Widget build(BuildContext context) {
    final store = DailyStore.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('السبحة الإلكترونية')),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<int>(
                  value: store.tasbeehType,
                  items: [
                    for (int i = 0; i < _phrases.length; i++)
                      DropdownMenuItem(value: i, child: Text(_phrases[i])),
                  ],
                  onChanged: (i) {
                    if (i != null) store.selectTasbeeh(i);
                  },
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: 230,
                  height: 230,
                  child: FilledButton(
                    style: FilledButton.styleFrom(shape: const CircleBorder()),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      store.countTasbeeh();
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          arabicNumber(store.tasbeeh),
                          style: const TextStyle(
                            fontSize: 54,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text('اضغط للتسبيح'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('تصفير العداد'),
                  onPressed: store.resetTasbeeh,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The groups of the notification settings.
enum NotifySection {
  location('الموقع ومواقيت الصلاة', Icons.location_on_outlined),
  adhan('الصلاة والأذان', Icons.mosque_outlined),
  adhkar('الأذكار', Icons.favorite_border),
  salawat('الصلاة على النبي ﷺ', Icons.volume_up_outlined),
  ward('الورد اليومي', Icons.auto_stories_outlined),
  fasting('الصيام ويوم الجمعة', Icons.calendar_month_outlined);

  const NotifySection(this.title, this.icon);
  final String title;
  final IconData icon;
}

class ReminderScreen extends StatefulWidget {
  const ReminderScreen({super.key, this.section});

  /// Null shows the main switch and the list of groups.
  final NotifySection? section;
  @override
  State<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends State<ReminderScreen> {
  final prefs = PrayerPreferences.instance;
  final reminders = Reminders.instance;
  bool busy = false;
  String? _fetching;

  Future<void> _run(
    Future<void> Function() action, {
    bool refresh = true,
  }) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (refresh) await reminders.refresh();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e is StateError ? e.message : 'تعذر تنفيذ العملية'),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _locate() => _run(() async {
    await prefs.locate();
  });

  Future<void> _manual() async {
    final result = await showDialog<PrayerPlace>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('اختر مدينتك'),
        children: [
          for (final city in PrayerPlace.cities)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, city),
              child: Text(city.name),
            ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    await _run(() async {
      await prefs.setPlace(result);
      await prefs.setInt(
        'prayerMethod',
        result.zone == 'Africa/Cairo'
            ? 0
            : result.zone == 'Asia/Riyadh'
            ? 1
            : 2,
      );
    });
  }

  Future<void> _time(String key, int minutes) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    if (t != null) await _run(() => prefs.setInt(key, t.hour * 60 + t.minute));
  }

  Widget _switch(String title, String key, bool value) => SwitchListTile(
    title: Text(title),
    value: value,
    onChanged: busy ? null : (v) => _run(() => prefs.setBool(key, v)),
  );

  static String _hhmm(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  Widget _minutesTile(
    String title,
    String subtitle, {
    required int value,
    required int max,
    required Future<void> Function(int) save,
  }) => ListTile(
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.edit_outlined),
    onTap: busy
        ? null
        : () async {
            final minutes = await showDialog<int>(
              context: context,
              builder: (_) => _IntervalDialog(value,
                  title: title, min: 1, max: max),
            );
            if (minutes == null || !mounted) return;
            await _run(() => save(minutes));
          },
  );

  Widget _timeTile(String title, String key, int minutes) => ListTile(
    title: Text(title),
    trailing: Text(_hhmm(minutes)),
    onTap: busy ? null : () => _time(key, minutes),
  );

  /// Downloads a voice if it is not on the phone yet, then selects it.
  Future<void> _chooseVoice(AdhanVoice voice) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!voice.installed) {
      try {
        setState(() => _fetching = voice.id);
        await voice.download();
      } catch (_) {
        messenger.showSnackBar(const SnackBar(
            content: Text('تعذر تحميل الأذان. تأكد من الإنترنت وحاول مرة أخرى.')));
      } finally {
        if (mounted) setState(() => _fetching = null);
      }
    }
    if (mounted && voice.installed) {
      await _run(() => prefs.setAdhanVoice(voice.id));
    }
  }

  Future<void> _previewAdhan(AdhanVoice voice) async {
    try {
      await reminders.requestMediaPermissionOnce();
      final tag = MediaItem(
        id: 'adhan-${voice.id}',
        title: voice.name,
        artist: voice.artist,
        album: 'نُور',
      );
      final file = voice.file;
      await QuranAudio.player.setAudioSource(
        voice.bundled
            ? AudioSource.asset(voice.mp3, tag: tag)
            : AudioSource.uri(file == null ? voice.url : Uri.file(file.path),
                tag: tag),
      );
      await QuranAudio.handler.play();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تعذر تشغيل الأذان. تأكد من الإنترنت.')));
    }
  }

  Widget _voiceTile(AdhanVoice voice, {bool fajr = false}) {
    final selected = AdhanVoice.selected(prefs.adhanVoiceId).id == voice.id;
    final fetching = _fetching == voice.id;
    return ListTile(
      leading: fajr
          ? const Icon(Icons.dark_mode_outlined)
          : fetching
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : voice.installed
          ? Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            )
          : const Icon(Icons.cloud_download_outlined),
      title: Text(voice.name),
      subtitle: Text(
        fajr
            ? 'صوت الفجر المخصص'
            : fetching
            ? 'جارٍ التحميل…'
            : voice.installed
            ? (selected ? 'صوت التنبيه المحدد' : 'متاح بدون إنترنت')
            : 'اضغط للتحميل مرة واحدة واختياره',
      ),
      onTap: !fajr && !busy && _fetching == null
          ? () => _chooseVoice(voice)
          : null,
      trailing: StreamBuilder<PlayerState>(
        stream: QuranAudio.player.playerStateStream,
        initialData: QuranAudio.player.playerState,
        builder: (context, snap) {
          final active = QuranAudio.player.sequenceState.currentSource?.tag;
          final playing =
              active is MediaItem &&
              active.id == 'adhan-${voice.id}' &&
              QuranAudio.player.playing &&
              QuranAudio.player.processingState != ProcessingState.completed;
          return IconButton(
            tooltip: playing ? 'إيقاف' : 'استمع',
            icon: Icon(playing ? Icons.stop : Icons.play_arrow),
            onPressed: playing ? QuranAudio.stop : () => _previewAdhan(voice),
          );
        },
      ),
    );
  }

  List<Widget> _locationItems(BuildContext context) => [
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: Text(prefs.place?.name ?? 'لم يُحدّد الموقع'),
              subtitle: const Text(
                'يُحفظ الموقع على جهازك لحساب الصلاة والقبلة',
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : _locate,
                  icon: const Icon(Icons.my_location),
                  label: const Text('تحديد تلقائي'),
                ),
                OutlinedButton(
                  onPressed: busy ? null : _manual,
                  child: const Text('اختيار مدينة'),
                ),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          await Geolocator.openLocationSettings();
                        },
                  icon: const Icon(Icons.location_searching),
                  label: const Text('إعدادات GPS'),
                ),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          await Geolocator.openAppSettings();
                        },
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('أذونات التطبيق'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ListTile(
              title: const Text('طريقة حساب مواقيت الصلاة'),
              subtitle: DropdownButton<int>(
                isExpanded: true,
                value: prefs.method,
                onChanged: busy
                    ? null
                    : (v) {
                        if (v != null)
                          _run(() => prefs.setInt('prayerMethod', v));
                      },
                items: const [
                  DropdownMenuItem(
                    value: 0,
                    child: Text('هيئة المساحة المصرية'),
                  ),
                  DropdownMenuItem(value: 1, child: Text('أم القرى')),
                  DropdownMenuItem(
                    value: 2,
                    child: Text('رابطة العالم الإسلامي'),
                  ),
                ],
              ),
            ),
          ];

  List<Widget> _adhanItems(BuildContext context) => [
            _switch('تذكير بالصلوات الخمس', 'reminderPrayers', prefs.prayers),
            _switch('صوت الأذان عند الصلاة', 'reminderAdhan', prefs.adhan),
            _switch('إقامة الصلاة بعد الأذان', 'reminderIqama', prefs.iqama),
            if (prefs.iqama)
              _minutesTile(
                'موعد الإقامة',
                'بعد الأذان بـ${minutesLabel(prefs.iqamaMinutes)} (أقصى مدة ٣٠)',
                value: prefs.iqamaMinutes,
                max: PrayerPreferences.maxIqamaMinutes,
                save: (v) => prefs.setInt('iqamaMinutes', v),
              ),
            const SizedBox(height: 12),
            Text(
              'اختر صوت الأذان',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Text(
              'الأصوات المتوفرة محليًا تُستخدم لتنبيه الصلاة دون إنترنت. أذان الفجر له تسجيل منفصل.',
            ),
            for (final voice in AdhanVoice.voices) _voiceTile(voice),
            _voiceTile(AdhanVoice.fajr, fajr: true),
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => _run(() async {
                      await reminders.testAdhan();
                      if (mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'تم تسجيل تنبيه الاختبار. اقفل الشاشة وانتظر 15 ثانية.',
                            ),
                          ),
                        );
                    }, refresh: false),
              icon: const Icon(Icons.alarm),
              label: const Text('اختبار الأذان بعد 15 ثانية'),
            ),
            const Text(
              'اختبر التنبيه والشاشة مقفولة. تأكد أن صوت المنبه والإشعارات مسموع.',
            ),
            if (Theme.of(context).platform == TargetPlatform.android)
              const Text(
                'الأذان الكامل يعمل في الخلفية مع إذن المنبهات الدقيقة. افتح الستارة دون قطع الصوت واضغط «إيقاف الأذان» عند رغبتك. لا يُوقفه مجرد قفل الشاشة.',
              ),
            if (Theme.of(context).platform == TargetPlatform.iOS)
              const Text(
                'على iPhone يحدد النظام مدة صوت التنبيه، ولا يمكن للتطبيق التحكم في زر الباور.',
              ),
          ];

  List<Widget> _salawatItems(BuildContext context) => [
            _switch('التذكير بالصلاة على النبي ﷺ', 'reminderSalawat', prefs.salawat),
            if (prefs.salawat)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('يتوقف من وقت الأذان إلى نصف ساعة بعده.'),
              ),
            if (prefs.salawat)
              ListTile(
                title: const Text('التذكير كل'),
                subtitle: Text('${prefs.salawatMinutes} دقيقة'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: busy
                    ? null
                    : () async {
                        final minutes = await showDialog<int>(
                          context: context,
                          builder: (_) => _IntervalDialog(
                            prefs.salawatMinutes,
                            title: 'التذكير كل كام دقيقة؟',
                            min: PrayerPreferences.minSalawatMinutes,
                            max: PrayerPreferences.maxSalawatMinutes,
                          ),
                        );
                        if (minutes == null || !mounted) return;
                        await _run(() => prefs.setInt('salawatMinutes', minutes));
                      },
              ),
            _switch('آية الصلاة على النبي ﷺ خمس مرات', 'reminderSalawatAyah',
                prefs.salawatAyah),
            if (prefs.salawatAyah) ...[
              _timeTile('موعد المرة الأولى', 'salawatMorningMinutes',
                  prefs.salawatMorningMinutes),
              for (final (turn, title, prayer) in const [
                (1, 'المرة الثانية', 'الظهر'),
                (2, 'المرة الثالثة', 'العصر'),
                (3, 'المرة الرابعة', 'المغرب'),
                (4, 'المرة الخامسة', 'العشاء'),
              ])
                ListTile(
                  title: Text(title),
                  subtitle: prefs.salawatTime(turn) == null
                      ? Text('بعد $prayer • اضغط لاختيار وقت')
                      : null,
                  trailing: prefs.salawatTime(turn) == null
                      ? null
                      : Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(_hhmm(prefs.salawatTime(turn)!)),
                          IconButton(
                            tooltip: 'ارجع لبعد $prayer',
                            icon: const Icon(Icons.restart_alt),
                            onPressed: busy
                                ? null
                                : () => _run(
                                    () => prefs.clearSalawatTime(turn)),
                          ),
                        ]),
                  onTap: busy
                      ? null
                      : () => _time('salawatTime$turn',
                          prefs.salawatTime(turn) ?? 12 * 60),
                ),
              _minutesTile(
                'المدة بعد الأذان للمرات التي لم تحدد وقتها',
                'بعد الأذان بـ${minutesLabel(prefs.salawatAfterMinutes)}',
                value: prefs.salawatAfterMinutes,
                max: PrayerPreferences.maxSalawatAfter,
                save: (v) => prefs.setInt('salawatAfterMinutes', v),
              ),
              if (prefs.place == null)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text('حدّد موقعك لتعمل بعد الصلوات، أو حدّد وقت كل مرة.'),
                ),
            ],
          ];

  List<Widget> _adhkarItems(BuildContext context) => [
            _switch('أذكار الصباح والمساء', 'reminderAdhkar', prefs.adhkar),
            if (prefs.adhkar) ...[
              _timeTile(
                'موعد تذكير الصباح',
                'morningMinutes',
                prefs.morningMinutes,
              ),
              _timeTile(
                'موعد تذكير المساء',
                'eveningMinutes',
                prefs.eveningMinutes,
              ),
            ],
            _switch('أذكار النوم', 'reminderSleep', prefs.sleep),
            if (prefs.sleep)
              _timeTile('موعد أذكار النوم', 'sleepMinutes', prefs.sleepMinutes),
          ];

  List<Widget> _wardItems(BuildContext context) => [
            _switch('تذكير الورد اليومي', 'reminderDaily', prefs.daily),
            if (prefs.daily) ...[
              _timeTile('موعد تذكير الورد', 'dailyMinutes', prefs.dailyMinutes),
              ListTile(
                title: const Text('التذكير الثاني إن لم تكمله'),
                subtitle: prefs.wardAgainMinutes == null
                    ? const Text('عند العصر • اضغط لاختيار موعد')
                    : null,
                trailing: prefs.wardAgainMinutes == null
                    ? null
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_hhmm(prefs.wardAgainMinutes!)),
                        IconButton(
                          tooltip: 'ارجع لوقت العصر',
                          icon: const Icon(Icons.restart_alt),
                          onPressed:
                              busy ? null : () => _run(prefs.clearWardAgain),
                        ),
                      ]),
                onTap: busy
                    ? null
                    : () => _time('wardAgainMinutes',
                        prefs.wardAgainMinutes ?? 16 * 60),
              ),
            ],
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                  'يذكّرك في موعده بما بقي، ثم مرة ثانية إن لم تكمله، وبعد ساعتين إن توقفت في منتصفه.'),
            ),
            const Divider(),
            _switch('تذكير ورد السماع', 'reminderListen', prefs.listen),
            if (prefs.listen)
              _timeTile(
                  'موعد تذكير السماع', 'listenMinutes', prefs.listenMinutes),
            ListTile(
              leading: const Icon(Icons.tune),
              title: const Text('مقدار الورد والأذكار'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => open(context, const WardScreen()),
            ),
          ];

  List<Widget> _fastingItems(BuildContext context) => [
            _switch(
              'الصيام يومي الاثنين والخميس',
              'reminderMonThu',
              prefs.monThu,
            ),
            _switch(
              'صيام الأيام البيض (13، 14، 15)',
              'reminderWhiteDays',
              prefs.whiteDays,
            ),
            if (prefs.whiteDays || prefs.monThu)
              _timeTile(
                'تذكير الصيام مساء اليوم السابق',
                'fastingMinutes',
                prefs.fastingMinutes,
              ),
            ListTile(
              title: const Text('تصحيح التاريخ الهجري'),
              subtitle: const Text('التاريخ حسابي؛ طابق رؤية الهلال في بلدك'),
              trailing: DropdownButton<int>(
                value: prefs.hijriAdjustment,
                items: [
                  for (int i = -2; i <= 2; i++)
                    DropdownMenuItem(
                      value: i,
                      child: Text('${i > 0 ? '+' : ''}$i يوم'),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (v) {
                        if (v != null)
                          _run(() => prefs.setInt('hijriAdjustment', v));
                      },
              ),
            ),
            _switch(
              'سورة الكهف والصلاة على النبي يوم الجمعة',
              'reminderFriday',
              prefs.friday,
            ),
            if (prefs.friday)
              _timeTile('موعد تذكير الجمعة', 'fridayMinutes',
                  prefs.fridayMinutes),
          ];

  List<Widget> _mainItems(BuildContext context) => [
            SwitchListTile(
              title: const Text('تفعيل الإشعارات'),
              value: prefs.enabled,
              onChanged: busy
                  ? null
                  : (value) => _run(() async {
                      if (value && !await reminders.requestPermissions()) {
                        throw StateError(
                          'امنح إذن الإشعارات من إعدادات الهاتف',
                        );
                      }
                      await prefs.setBool('remindersEnabled', value);
                    }),
            ),
            if (!reminders.available)
              const Text(
                'الإشعارات غير متاحة على هذه المنصة أو لم تُهيَّأ بعد.',
              ),
            if (reminders.error != null) Text(reminders.error!),
            if (prefs.enabled && reminders.scheduledUntil != null)
              Text(
                'تمت الجدولة حتى ${DailyStore.dayKey(reminders.scheduledUntil!)}. افتح التطبيق دوريًا لتجديد التنبيهات.',
              ),
            if (prefs.enabled && !reminders.notificationsAllowed)
              const Text('إذن الإشعارات غير متاح. افتح أذونات التطبيق.'),
            if (prefs.enabled && !reminders.exact) ...[
              const Text('إذن المنبهات الدقيقة غير متاح؛ قد يتأخر الأذان.'),
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => _run(() async {
                        await reminders.requestPermissions();
                      }),
                icon: const Icon(Icons.alarm_on),
                label: const Text('تفعيل المنبهات في الموعد المحدد'),
              ),
            ],
            if (prefs.enabled && prefs.prayers && reminders.nextPrayer != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.alarm_on_outlined),
                  title: Text(reminders.nextPrayer!.title),
                  subtitle: Text(
                    '${DailyStore.dayKey(reminders.nextPrayer!.at)} • '
                    '${_clock(context, reminders.nextPrayer!.at)}\n'
                    '${reminders.pendingPrayers} صلاة مسجلة في جدول التنبيهات',
                  ),
                ),
              ),
            for (final section in NotifySection.values)
              if (section != NotifySection.location)
                ListTile(
                  leading: Icon(section.icon),
                  title: Text(section.title),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () =>
                      open(context, ReminderScreen(section: section)),
                ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => _run(() async {
                      if (prefs.enabled) await reminders.requestPermissions();
                      await reminders.refresh(force: true);
                    }, refresh: false),
              icon: const Icon(Icons.refresh),
              label: const Text('تجديد جدولة الإشعارات'),
            ),
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text(
                'نظام الهاتف قد يحدد مدة الصوت، خاصةً آيفون (تنبيه قصير). '
                'التذكير حسب التاريخ الهجري المحسوب لا يغني عن إعلان الرؤية.',
              ),
            ),
          ];

  @override
  Widget build(BuildContext context) {
    final section = widget.section;
    return Scaffold(
      appBar: AppBar(title: Text(section?.title ?? 'الإشعارات')),
      bottomNavigationBar: const SafeArea(child: MiniPlayer()),
      body: AnimatedBuilder(
        animation: Listenable.merge([prefs, reminders]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (section != null &&
                section != NotifySection.location &&
                !prefs.enabled)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'لن تصلك هذه التنبيهات حتى تفعّل «تفعيل الإشعارات» في صفحة الإشعارات.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ...switch (section) {
              null => _mainItems(context),
              NotifySection.location => _locationItems(context),
              NotifySection.adhan => _adhanItems(context),
              NotifySection.adhkar => _adhkarItems(context),
              NotifySection.salawat => _salawatItems(context),
              NotifySection.ward => _wardItems(context),
              NotifySection.fasting => _fastingItems(context),
            },
          ],
        ),
      ),
    );
  }
}

/// The app's settings.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Widget _tile(BuildContext context, IconData icon, String title,
          String subtitle, VoidCallback onTap) =>
      Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_left),
          onTap: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الإعدادات')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          _tile(
              context,
              Icons.notifications_outlined,
              'الإشعارات',
              'الأذان والأذكار والصلاة على النبي والورد والصيام',
              () => open(context, const ReminderScreen())),
          _tile(context, Icons.auto_stories_outlined, 'وردي اليومي',
              'مقدار القرآن والأذكار', () => open(context, const WardScreen())),
          _tile(
              context,
              Icons.location_on_outlined,
              'الموقع ومواقيت الصلاة',
              'المدينة وطريقة الحساب',
              () => open(context,
                  const ReminderScreen(section: NotifySection.location))),
          _tile(context, Icons.dark_mode_outlined, 'المظهر', 'فاتح أو داكن',
              () => showAppearanceSheet(context)),
          _tile(context, Icons.explore, 'دليل التطبيق',
              'الأقسام وطريقة تفعيل الإشعارات',
              () => open(context, const GuideScreen())),
        ]),
      );
}

/// Picks the salawat reminder interval in minutes.
class _IntervalDialog extends StatefulWidget {
  const _IntervalDialog(
    this.initial, {
    required this.title,
    required this.min,
    required this.max,
    this.unit = 'دقيقة',
  });
  final int initial, min, max;
  final String title, unit;
  @override
  State<_IntervalDialog> createState() => _IntervalDialogState();
}

class _IntervalDialogState extends State<_IntervalDialog> {
  late String text = '${widget.initial}';
  String? error;

  void _save() {
    // Accept Arabic keyboard digits as well as Latin ones.
    final digits = text.trim().split('').map((c) {
      final i = '٠١٢٣٤٥٦٧٨٩'.indexOf(c);
      final j = '۰۱۲۳۴۵۶۷۸۹'.indexOf(c);
      return i >= 0 ? '$i' : j >= 0 ? '$j' : c;
    }).join();
    final value = int.tryParse(digits);
    final min = widget.min;
    final max = widget.max;
    if (value == null || value < min || value > max) {
      setState(() => error = 'اكتب عددًا من $min إلى $max');
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextFormField(
      initialValue: text,
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        suffixText: widget.unit,
        helperText: 'من ${widget.min} إلى ${widget.max}',
        errorText: error,
      ),
      onChanged: (v) => text = v,
      onFieldSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(onPressed: _save, child: const Text('حفظ')),
    ],
  );
}

class QiblaScreen extends StatefulWidget {
  const QiblaScreen({super.key});

  static double bearing(double latitude, double longitude) {
    const radians = math.pi / 180;
    final lat = latitude * radians;
    final kaabaLat = 21.422487 * radians;
    final lonDiff = (39.826206 - longitude) * radians;
    final y = math.sin(lonDiff);
    final x =
        math.cos(lat) * math.tan(kaabaLat) - math.sin(lat) * math.cos(lonDiff);
    return (math.atan2(y, x) / radians + 360) % 360;
  }

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> {
  bool busy = false;
  double correction = 0;
  Future<void> locate() async {
    setState(() => busy = true);
    try {
      await PrayerPreferences.instance.locate();
      await Reminders.instance.refresh();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError
                  ? e.message.toString()
                  : 'تعذر تحديد الموقع، تحقق من GPS والأذونات',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = PrayerPreferences.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text('اتجاه القبلة'),
        actions: [
          IconButton(
            onPressed: busy ? null : locate,
            icon: const Icon(Icons.my_location),
            tooltip: 'تحديث الموقع',
          ),
        ],
      ),
      body: AnimatedBuilder(
        animation: prefs,
        builder: (context, _) {
          final p = prefs.place;
          if (p == null)
            return Center(
              child: FilledButton.icon(
                onPressed: () => open(context,
                          const ReminderScreen(section: NotifySection.location)),
                icon: const Icon(Icons.location_on),
                label: const Text('حدد موقعك أولًا'),
              ),
            );
          final direction = QiblaScreen.bearing(p.lat, p.lon);
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(p.name, style: Theme.of(context).textTheme.titleLarge),
                  Text(
                    '${direction.round()}° من الشمال الجغرافي باتجاه عقارب الساعة',
                  ),
                  const SizedBox(height: 28),
                  StreamBuilder<CompassEvent>(
                    stream: FlutterCompass.events,
                    builder: (context, snap) {
                      final heading = snap.data?.heading;
                      final valid =
                          heading != null && heading.isFinite && heading >= 0;
                      final delta = valid
                          ? ((direction - heading! - correction + 540) % 360) -
                                180
                          : 0.0;
                      final angle = delta * math.pi / 180;
                      final accuracy = snap.data?.accuracy;
                      final aligned =
                          valid &&
                          delta.abs() <= 5 &&
                          (accuracy == null ||
                              (accuracy >= 0 && accuracy <= 15));
                      return Column(
                        children: [
                          Container(
                            width: 240,
                            height: 240,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              border: Border.all(
                                color: Theme.of(context).colorScheme.primary,
                                width: 2,
                              ),
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                const Align(
                                  alignment: Alignment.topCenter,
                                  child: Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Text('↑'),
                                  ),
                                ),
                                Transform.rotate(
                                  angle: angle,
                                  child: Icon(
                                    valid
                                        ? Icons.navigation
                                        : Icons.explore_off,
                                    size: 120,
                                    color: aligned
                                        ? Colors.green
                                        : Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            !valid
                                ? 'حساس البوصلة غير متاح؛ استخدم زاوية القبلة من الشمال.'
                                : aligned
                                ? 'السهم بمحاذاة القبلة حسب قراءة الحساس'
                                : 'لف الهاتف حتى يشير السهم إلى الأعلى.',
                          ),
                        ],
                      );
                    },
                  ),
                  OutlinedButton.icon(
                    onPressed: busy ? null : locate,
                    icon: const Icon(Icons.my_location),
                    label: Text(busy ? 'جار تحديد الموقع' : 'تحديث الموقع GPS'),
                  ),
                  Text('تصحيح يدوي لقراءة البوصلة: ${correction.round()}°'),
                  Slider(
                    value: correction,
                    min: -30,
                    max: 30,
                    divisions: 60,
                    onChanged: (v) => setState(() => correction = v),
                  ),
                  const Text(
                    'اترك التصحيح صفرًا إلا إذا عرفت الفرق بين قراءة الحساس والشمال الحقيقي.',
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'أبعد الهاتف عن المعادن والمغناطيس وعاير البوصلة. '
                    'قد تتأثر قراءة الحساس بالانحراف المغناطيسي، فتحقق من اتجاه المسجد.',
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
