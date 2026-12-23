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
              child: Text('اختر القارئ المفضل',
                  style: Theme.of(context).textTheme.titleLarge),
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
                      leading: Icon(checked ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked),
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
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر حفظ القارئ المفضل، حاول مرة أخرى.')),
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
  BuildContext context, Surah surah, int ayah,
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
            child: Text('سورة ${surah.name} · الآية $ayah',
                  style: Theme.of(sheetContext).textTheme.titleLarge),
          ),
          ListTile(
            key: const ValueKey('ayah-action-tafsir'),
            leading: const CircleAvatar(child: Icon(Icons.menu_book_outlined)),
            title: const Text('عرض التفسير'),
            subtitle: const Text('التفسير الميسر'),
            onTap: () => Navigator.pop(sheetContext, AyahAction.tafsir),
          ),
          const Divider(),
          ValueListenableBuilder<AyahReciter>(
            valueListenable: Settings.favoriteAyahReciter,
            builder: (context, favorite, _) => ListTile(
              key: const ValueKey('ayah-action-listen'),
              leading: const CircleAvatar(child: Icon(Icons.play_arrow_rounded)),
              title: const Text('سماع الآية'),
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

Future<void> listenToAyah(BuildContext context, Surah surah, int ayah) async {
  try {
    await QuranAudio.playAyah(Settings.favoriteAyahReciter.value, surah, ayah);
  } on PlayerInterruptedException {
    // Another selection or Stop superseded the current request.
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تعذر سماع الآية. تحقق من الإنترنت وحاول مرة أخرى.')),
    );
  }
}
