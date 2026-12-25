import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../services/playlists.dart';
import '../services/session.dart';
import '../services/audio.dart';
import 'listen.dart';

Future<void> showAddToPlaylist(BuildContext context, {
  required Uri uri, required String title, required String subtitle,
}) async {
  final store = NoorPlaylists.instance;
  await store.init();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => AnimatedBuilder(
      animation: store,
      builder: (context, _) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const ListTile(title: Text('إضافة إلى قائمة تشغيل', style: TextStyle(fontWeight: FontWeight.bold))),
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.add)),
              title: const Text('إنشاء قائمة جديدة'),
              onTap: () async {
                final name = await _askName(context, title: 'قائمة تشغيل جديدة');
                if (name == null || name.trim().isEmpty) return;
                final id = await store.create(name);
                await store.add(id, PlaylistEntry(uri: uri.toString(), title: title, subtitle: subtitle));
                if (sheetContext.mounted) Navigator.pop(sheetContext);
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء القائمة وإضافة التسجيل')));
              },
            ),
            if (store.items.isEmpty)
              const Padding(padding: EdgeInsets.all(12), child: Text('أنشئ قائمة لتبدأ في تجميع تسجيلاتك'))
            else
              ConstrainedBox(constraints: const BoxConstraints(maxHeight: 360), child: ListView(shrinkWrap: true, children: [
                for (final playlist in store.items)
                  ListTile(
                    leading: const Icon(Icons.queue_music),
                    title: Text(playlist.name),
                    subtitle: Text('${playlist.entries.length} تسجيل'),
                    trailing: playlist.entries.any((e) => e.uri == uri.toString())
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : const Icon(Icons.add),
                    onTap: () async {
                      await store.add(playlist.id, PlaylistEntry(uri: uri.toString(), title: title, subtitle: subtitle));
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت إضافة التسجيل إلى القائمة')));
                    },
                  ),
              ])),
          ]),
        ),
      ),
    ),
  );
}

Future<String?> _askName(BuildContext context, {required String title, String initial = ''}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(controller: controller, autofocus: true, maxLength: 40,
        decoration: const InputDecoration(hintText: 'مثال: المراجعة اليومية')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('حفظ')),
      ],
    ),
  );
  controller.dispose();
  return result;
}

class PlaylistsScreen extends StatefulWidget {
  const PlaylistsScreen({super.key});
  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  final store = NoorPlaylists.instance;
  @override
  void initState() {
    super.initState();
    store.init();
  }

  Future<void> _create() async {
    final name = await _askName(context, title: 'إنشاء قائمة تشغيل');
    if (name == null || name.trim().isEmpty) return;
    await store.create(name);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('قوائم التشغيل'), actions: [
      IconButton(tooltip: 'إنشاء قائمة', onPressed: _create, icon: const Icon(Icons.add)),
    ]),
    bottomNavigationBar: const SafeArea(child: MiniPlayer()),
    body: AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        if (store.items.isEmpty) return Center(child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.queue_music, size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            const Text('لم تنشئ قوائم تشغيل بعد', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            const SizedBox(height: 6),
            const Text('حمّل التسجيلات ثم أضفها إلى قوائمك المفضلة.'),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إنشاء أول قائمة')),
          ]),
        ));
        return ListView(padding: const EdgeInsets.all(12), children: [
          for (final playlist in store.items)
            Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.queue_music)),
              title: Text(playlist.name),
              subtitle: Text('${playlist.entries.length} تسجيل'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PlaylistDetailScreen(playlistId: playlist.id))),
              onLongPress: () => _playlistMenu(playlist.id, playlist.name),
            )),
        ]);
      },
    ),
    floatingActionButton: FloatingActionButton(onPressed: _create, child: const Icon(Icons.add)),
  );

  Future<void> _playlistMenu(String id, String name) async {
    final choice = await showModalBottomSheet<String>(context: context, builder: (context) => SafeArea(child: Wrap(children: [
      ListTile(leading: const Icon(Icons.edit), title: const Text('إعادة تسمية'), onTap: () => Navigator.pop(context, 'rename')),
      ListTile(leading: const Icon(Icons.delete_outline), title: const Text('حذف القائمة'), onTap: () => Navigator.pop(context, 'delete')),
    ])));
    if (choice == 'rename') {
      final next = await _askName(context, title: 'إعادة تسمية القائمة', initial: name);
      if (next != null && next.trim().isNotEmpty) await store.rename(id, next);
    } else if (choice == 'delete') {
      final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: const Text('حذف القائمة؟'),
        content: const Text('سيتم حذف القائمة فقط، ولن تُحذف التسجيلات المحمّلة من الهاتف.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف'))],
      ));
      if (ok == true) await store.delete(id);
    }
  }
}

class PlaylistDetailScreen extends StatefulWidget {
  const PlaylistDetailScreen({super.key, required this.playlistId});
  final String playlistId;
  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  final store = NoorPlaylists.instance;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: store,
    builder: (context, _) {
      final matches = store.items.where((p) => p.id == widget.playlistId).toList();
      if (matches.isEmpty) return const Scaffold(body: Center(child: Text('القائمة غير موجودة')));
      final current = matches.first;
      return Scaffold(
        appBar: AppBar(title: Text(current.name), actions: [
          IconButton(tooltip: 'إعادة تسمية', icon: const Icon(Icons.edit), onPressed: () async {
            final name = await _askName(context, title: 'إعادة تسمية القائمة', initial: current.name);
            if (name != null && name.trim().isNotEmpty) await store.rename(current.id, name);
          }),
        ]),
        bottomNavigationBar: const SafeArea(child: MiniPlayer()),
        body: current.entries.isEmpty
          ? const Center(child: Text('القائمة فارغة. أضف إليها تسجيلات من صفحة التحميلات.'))
          : Column(children: [
              Padding(padding: const EdgeInsets.all(12), child: SizedBox(width: double.infinity,
                child: FilledButton.icon(onPressed: () async {
                  try { await QuranAudio.playPlaylist(current.entries); }
                  catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', '')))); }
                }, icon: const Icon(Icons.play_arrow), label: const Text('تشغيل القائمة بالكامل')))),
              Expanded(child: ReorderableListView.builder(
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: current.entries.length,
                onReorder: (oldIndex, newIndex) => store.reorder(current.id, oldIndex, newIndex),
                itemBuilder: (context, index) {
                  final entry = current.entries[index];
                  return NowPlayingBuilder(
                    key: ValueKey('${entry.uri}_$index'),
                    id: entry.uri,
                    builder: (context, isCurrent, playing, loading) => ListTile(
                    selected: isCurrent,
                    leading: CircleAvatar(child: isCurrent
                      ? Icon(playing ? Icons.pause : Icons.play_arrow)
                      : Text('${index + 1}')),
                    title: Text(entry.title),
                    subtitle: Text(entry.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () async {
                      if (isCurrent) {
                        NowPlayingBuilder.toggle();
                        return;
                      }
                      try {
                        final session = PlaybackSession.instance;
                        final uri = Uri.tryParse(entry.uri);
                        if (uri != null && session.isSaved(uri) &&
                            QuranAudio.player.processingState == ProcessingState.idle) {
                          await session.resume();
                        } else {
                          await QuranAudio.playPlaylist(current.entries.skip(index).toList());
                        }
                      }
                      catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', '')))); }
                    },
                    trailing: IconButton(tooltip: 'إزالة من القائمة', icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => store.remove(current.id, entry.uri)),
                    ),
                  );
                },
              )),
            ]),
      );
    },
  );
}
