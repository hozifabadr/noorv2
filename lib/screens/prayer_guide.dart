import 'package:flutter/material.dart';

import '../data/prayer_guide.dart';

class PrayerGuideScreen extends StatelessWidget {
  const PrayerGuideScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('الصلاة'),
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: 'الأركان والشروط والواجبات'),
            Tab(text: 'الصلوات الخمس'),
            Tab(text: 'فضل الصلاة'),
            Tab(text: 'صلوات خاصة'),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          const _Basics(),
          const _Prayers(),
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'أحاديث في المحافظة على الصلاة',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              for (final hadith in PrayerGuide.virtues)
                _HadithCard(hadith: hadith),
            ],
          ),
          const _SpecialPrayers(),
        ],
      ),
    ),
  );
}

class _Basics extends StatelessWidget {
  const _Basics();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const _InfoCard(
        title: 'الشرط والركن والواجب والسنة',
        body:
            'الشرط: ما تتوقف عليه صحة الصلاة وليس جزءًا من أفعالها، كالوضوء. يتحقق قبل بدء الصلاة ويستمر ما يُشترط استمراره.\n\n'
            'الركن: جزء أساسي من الصلاة، كالركوع والسجود. لا تصح الصلاة بدونه، ولا يكفي سجود السهو وحده لجبر ركن متروك. إذا نسيه المصلي فعليه تداركه وفق أحكام السهو.\n\n'
            'الواجب في المذهب الحنبلي: يبطل تعمد تركه، أما نسيانه فيجبر بسجود السهو وفق أحكامه.\n\n'
            'السنة: ما يُثاب فاعله ولا تبطل الصلاة بمجرد تركه.',
      ),
      const _InfoCard(
        title: 'قبل أن تبدأ',
        body: 'تجب الصلوات على المسلم البالغ العاقل، ويُعلَّم الصغير الصلاة. لا تصلي الحائض والنفساء حتى تطهر. ثم راعِ شروط صحة الصلاة الآتية بحسب استطاعتك.',
      ),
      const _InfoCard(title: 'المنهج الفقهي', body: PrayerGuide.methodology),
      const SizedBox(height: 8),
      Text('شروط صحة الصلاة', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      for (final entry in PrayerGuide.conditions) _EntryCard(entry: entry),
      const SizedBox(height: 20),
      Text('أركان الصلاة', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      for (var i = 0; i < PrayerGuide.pillars.length; i++)
        _EntryCard(entry: PrayerGuide.pillars[i], number: i + 1),
      const SizedBox(height: 20),
      Text(
        'واجبات الصلاة الثمانية',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      for (var i = 0; i < PrayerGuide.obligations.length; i++)
        _EntryCard(entry: PrayerGuide.obligations[i], number: i + 1),
      const SizedBox(height: 12),
      Text(
        'المراجع: المقدمة الفقهية الصغرى على مذهب الإمام أحمد؛ الدروس المهمة لعامة الأمة؛ وحديث المسيء صلاته (البخاري 757، مسلم 397).',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, this.number});
  final PrayerEntry entry;
  final int? number;

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      title: Text(entry.title),
      leading: number == null
          ? const Icon(Icons.check_circle_outline)
          : SizedBox(width: 30, child: Center(child: Text('$number'))),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          entry.explanation,
          style: const TextStyle(fontSize: 15, height: 1.7),
        ),
      ],
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.body});
  final String title;
  final String body;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(body, style: const TextStyle(fontSize: 15, height: 1.7)),
        ],
      ),
    ),
  );
}

class _Prayers extends StatelessWidget {
  const _Prayers();
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const _InfoCard(
        title: 'السنن الرواتب',
        body: 'هذه الرواتب العشر على المشهور في المذهب الحنبلي. وورد أيضًا فضل اثنتي عشرة ركعة في حديث أم حبيبة بزيادة ركعتين قبل الظهر. اضغط على كل صلاة للتعرف على فضلها وسننها.',
      ),
      for (final p in PrayerGuide.prayers)
        Card(
          child: ExpansionTile(
            title: Text(
              'صلاة ${p.name}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text('${p.obligatory} ركعات فرض'),
            childrenPadding: const EdgeInsets.all(12),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Count(label: 'الراتبة قبل', value: p.before),
                  _Count(label: 'الفرض', value: p.obligatory),
                  _Count(label: 'الراتبة بعد', value: p.after),
                ],
              ),
              const SizedBox(height: 12),
              Text(p.note, style: const TextStyle(height: 1.7)),
              const SizedBox(height: 12),
              for (final h in p.hadiths) _HadithCard(hadith: h),
            ],
          ),
        ),
      const SizedBox(height: 12),
      const _HadithCard(hadith: PrayerGuide.rawatib),
    ],
  );
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value});
  final String label;
  final int value;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$value',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: colors.onSecondaryContainer),
          ),
          Text(label, style: TextStyle(color: colors.onSecondaryContainer)),
        ],
      ),
    );
  }
}

class _HadithCard extends StatelessWidget {
  const _HadithCard({required this.hadith});
  final PrayerHadith hadith;
  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '«${hadith.text}»',
            style: const TextStyle(fontSize: 18, height: 1.8),
          ),
          const SizedBox(height: 6),
          Text(
            hadith.source,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 12,
            ),
          ),
          const Divider(height: 20),
          Text(hadith.lesson, style: const TextStyle(height: 1.6)),
        ],
      ),
    ),
  );
}

class _SpecialPrayers extends StatelessWidget {
  const _SpecialPrayers();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      for (final prayer in SpecialPrayers.all)
        Card(
          child: ExpansionTile(
            leading: const CircleAvatar(child: Icon(Icons.mosque_outlined)),
            title: Text(
              prayer.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(prayer.description),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(),
              Text(
                'كيفية الصلاة',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < prayer.steps.length; i++)
                _EntryCard(entry: prayer.steps[i], number: i + 1),
              const SizedBox(height: 12),
              Text(
                'الدعاء المأثور',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final dua in prayer.duas) _HadithCard(hadith: dua),
              const SizedBox(height: 8),
              Text(
                prayer.references,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
    ],
  );
}
