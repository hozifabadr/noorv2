import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../data/repository.dart';
import '../services/audio.dart';
import '../services/ayah_reciters.dart';
import '../services/settings.dart';

enum AyahAction { tafsir, listen }

/// Choose and persist a favourite for individual ayat without changing the
/// reciter selected in the full-surah listening section.
Future<void> chooseFavoriteAyahReciter(BuildContext context) async {
  final selected = await showModalBottomSheet<AyahReciter>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
              child: Text(
                'اختر القارئ المفضل',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Text('سيُحفظ اختيارك لتلاوة الآيات من المصحف.'),
            ),
            Expanded(
              child: ValueListenableBuilder<AyahReciter>(
                valueListenable: Settings.favoriteAyahReciter,
                builder: (context, favorite, _) => ListView.builder(
                  itemCount: AyahReciter.all.length,
                  itemBuilder: (context, i) {
                    final reciter = AyahReciter.all[i];
                    final checked = reciter.id == favorite.id;
                    return ListTile(
                      key: ValueKey('ayah-reciter-${reciter.id}'),
                      leading: Icon(
                        checked
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                      title: Text(reciter.name),
                      subtitle: Text(reciter.style),
                      trailing: checked ? const Icon(Icons.check) : null,
                      selected: checked,
                      onTap: () => Navigator.pop(context, reciter),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (selected != null) {
    try {
      await Settings.setFavoriteAyahReciter(selected);
    } catch (_) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر حفظ القارئ المفضل، حاول مرة أخرى.'),
          ),
        );
    }
  }
}

class AyahReciterButton extends StatelessWidget {
  const AyahReciterButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AyahReciter>(
    valueListenable: Settings.favoriteAyahReciter,
    builder: (context, favorite, _) => IconButton(
      tooltip: 'القارئ المفضل: ${favorite.name}',
      icon: const Icon(Icons.record_voice_over_outlined),
      onPressed: () => chooseFavoriteAyahReciter(context),
    ),
  );
}

/// Both the verse text and its numbered end marker open the same actions.
Future<AyahAction?> showAyahActions(
  BuildContext context,
  Surah surah,
  int ayah,
) => showModalBottomSheet<AyahAction>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheetContext) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text(
              'سورة ${surah.name} · الآية $ayah',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
          ),
          ListTile(
            key: const ValueKey('ayah-action-tafsir'),
            leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
            title: const Text('عرض التفسير'),
            subtitle: const Text('الميسر أو المحرر أو الطبري'),
            onTap: () => Navigator.pop(sheetContext, AyahAction.tafsir),
          ),
          const Divider(),
          ValueListenableBuilder<AyahReciter>(
            valueListenable: Settings.favoriteAyahReciter,
            builder: (context, favorite, _) => ListTile(
              key: const ValueKey('ayah-action-listen'),
              leading: const CircleAvatar(
                child: Icon(Icons.play_arrow_rounded),
              ),
              title: const Text('استماع'),
              subtitle: Text(favorite.label),
              onTap: () => Navigator.pop(sheetContext, AyahAction.listen),
              trailing: IconButton(
                key: const ValueKey('ayah-action-change-reciter'),
                tooltip: 'تغيير القارئ المفضل',
                icon: const Icon(Icons.settings_voice_outlined),
                onPressed: () => chooseFavoriteAyahReciter(sheetContext),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text('تلاوة الآية تحتاج اتصالًا بالإنترنت.'),
          ),
        ],
      ),
    ),
  ),
);

class AyahPlaybackSelection {
  const AyahPlaybackSelection(
    this.from,
    this.to,
    this.reciter,
    this.saveFavorite,
    this.repeat, this.groupRepeat, this.speed, this.waitSeconds,
  );
  final int from, to;
  final AyahReciter reciter;
  final bool saveFavorite;
  final int repeat, groupRepeat, waitSeconds;
  final double speed;
}

/// Defaults to the tapped verse and the persisted favorite, but allows
/// temporary reciter changes and an inclusive range in the same surah.
Future<AyahPlaybackSelection?> showAyahPlaybackSelection(
  BuildContext context,
  Surah surah,
  int ayah,
) {
  var from = ayah;
  var to = ayah;
  var reciter = Settings.favoriteAyahReciter.value;
  var saveFavorite = false;
  var repeat = 1, groupRepeat = 1, waitSeconds = 0;
  var speed = 1.0;
  return showModalBottomSheet<AyahPlaybackSelection>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'سماع آيات سورة ${surah.name}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'من الآية',
                        border: OutlineInputBorder(),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const ValueKey('ayah-range-from'),
                          isExpanded: true,
                          value: from,
                          items: [
                            for (var i = 1; i <= surah.verses.length; i++)
                              DropdownMenuItem(value: i, child: Text('$i')),
                          ],
                          onChanged: (value) {
                            if (value != null)
                              setState(() {
                                from = value;
                                if (to < from) to = from;
                              });
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'إلى الآية',
                        border: OutlineInputBorder(),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          key: const ValueKey('ayah-range-to'),
                          isExpanded: true,
                          value: to,
                          items: [
                            for (var i = from; i <= surah.verses.length; i++)
                              DropdownMenuItem(value: i, child: Text('$i')),
                          ],
                          onChanged: (value) {
                            if (value != null) setState(() => to = value);
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'القارئ',
                  border: OutlineInputBorder(),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<AyahReciter>(
                    key: const ValueKey('ayah-range-reciter'),
                    value: reciter,
                    isExpanded: true,
                    items: [
                      for (final item in AyahReciter.all)
                        DropdownMenuItem(
                          value: item,
                          child: Text(
                            item.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => reciter = value);
                    },
                  ),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('حفظ هذا القارئ كمفضل'),
                value: saveFavorite,
                onChanged: (value) =>
                    setState(() => saveFavorite = value ?? false),
              ),
              _CountRow(
                key: const ValueKey('ayah-repeat'),
                label: 'تكرار الآية الواحدة',
                value: repeat,
                onChanged: (v) => setState(() => repeat = v),
              ),
              _CountRow(
                key: const ValueKey('group-repeat'),
                label: 'تكرار الآيات كلها',
                value: groupRepeat,
                onChanged: (v) => setState(() => groupRepeat = v),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('تكرار الآيات كلها بلا توقف'),
                value: groupRepeat == 0,
                onChanged: (v) =>
                    setState(() => groupRepeat = v == true ? 0 : 1),
              ),
              const Text('سرعة التلاوة'),
              Wrap(spacing: 8, children: [
                for (final n in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                  ChoiceChip(label: Text('${n}×'), selected: speed == n,
                    onSelected: (_) => setState(() => speed = n)),
              ]),
              const Text('وقت الانتظار للترديد خلف الشيخ'),
              DropdownButton<int>(
                value: waitSeconds, isExpanded: true,
                items: [for (final n in [0, 2, 3, 5, 10])
                  DropdownMenuItem(value: n, child: Text(n == 0 ? 'بدون انتظار' : '$n ثانية'))],
                onChanged: (v) { if (v != null) setState(() => waitSeconds = v); },
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const ValueKey('ayah-range-play'),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('تشغيل الآيات'),
                onPressed: () => Navigator.pop(
                  sheet,
                  AyahPlaybackSelection(from, to, reciter, saveFavorite, repeat, groupRepeat, speed, waitSeconds),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A number of times, one to twenty. Zero stands for "without stopping".
class _CountRow extends StatelessWidget {
  const _CountRow(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged});
  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(label)),
        IconButton(
          tooltip: 'أقل',
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 36,
          child: Text(value == 0 ? '∞' : '$value',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          tooltip: 'أكثر',
          icon: const Icon(Icons.add_circle_outline),
          onPressed:
              value > 0 && value < 20 ? () => onChanged(value + 1) : null,
        ),
      ]);
}

Future<void> listenToAyah(BuildContext context, Surah surah, int ayah) async {
  final selection = await showAyahPlaybackSelection(context, surah, ayah);
  if (selection == null || !context.mounted) return;
  // Every repetition is one entry of the player's queue.
  final times = (selection.to - selection.from + 1) *
      selection.repeat *
      (selection.groupRepeat == 0 ? 1 : selection.groupRepeat);
  if (times > 3000) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('المقطع طويل جدًا مع هذا التكرار، قلّل الآيات أو التكرار.')));
    return;
  }
  if (selection.saveFavorite) {
    try {
      await Settings.setFavoriteAyahReciter(selection.reciter);
    } catch (_) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر حفظ القارئ المفضل.')),
        );
    }
  }
  try {
    await QuranAudio.playAyahRange(
      selection.reciter,
      surah,
      selection.from,
      selection.to,
      repeat: selection.repeat, groupRepeat: selection.groupRepeat,
      speed: selection.speed, waitSeconds: selection.waitSeconds,
    );
  } on PlayerInterruptedException {
    // Another selection or Stop superseded this request.
  } catch (_) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر سماع الآيات. تحقق من الإنترنت وحاول مرة أخرى.'),
        ),
      );
  }
}
