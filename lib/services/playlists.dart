import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PlaylistEntry {
  const PlaylistEntry({required this.uri, required this.title, required this.subtitle});
  final String uri;
  final String title;
  final String subtitle;

  Map<String, dynamic> toJson() => {'uri': uri, 'title': title, 'subtitle': subtitle};
  factory PlaylistEntry.fromJson(Map<String, dynamic> json) => PlaylistEntry(
    uri: json['uri'] as String,
    title: json['title'] as String? ?? 'تسجيل صوتي',
    subtitle: json['subtitle'] as String? ?? '',
  );
}

class NoorPlaylist {
  const NoorPlaylist({required this.id, required this.name, required this.entries});
  final String id;
  final String name;
  final List<PlaylistEntry> entries;

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'entries': entries.map((e) => e.toJson()).toList(),
  };
  factory NoorPlaylist.fromJson(Map<String, dynamic> json) => NoorPlaylist(
    id: json['id'] as String,
    name: json['name'] as String,
    entries: (json['entries'] as List? ?? const [])
        .map((e) => PlaylistEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

/// User-created playlists are metadata only. Deleting a playlist never deletes
/// the downloaded audio files referenced by its entries.
class NoorPlaylists extends ChangeNotifier {
  NoorPlaylists._();
  static final instance = NoorPlaylists._();
  static const _storageKey = 'noor_audio_playlists_v1';
  final List<NoorPlaylist> _items = [];
  bool _ready = false;

  List<NoorPlaylist> get items => List.unmodifiable(_items);
  Future<void> init() async {
    if (_ready) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null) {
      try {
        final data = jsonDecode(raw) as List;
        _items
          ..clear()
          ..addAll(data.map((e) => NoorPlaylist.fromJson(Map<String, dynamic>.from(e as Map))));
      } catch (_) {
        _items.clear();
      }
    }
    _ready = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(_items.map((p) => p.toJson()).toList()));
    notifyListeners();
  }

  Future<String> create(String name) async {
    await init();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('اكتب اسم القائمة');
    final id = '${DateTime.now().microsecondsSinceEpoch}_${_items.length}';
    _items.add(NoorPlaylist(id: id, name: clean, entries: const []));
    await _save();
    return id;
  }

  Future<void> rename(String id, String name) async {
    await init();
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('اكتب اسم القائمة');
    final i = _items.indexWhere((p) => p.id == id);
    if (i < 0) return;
    final old = _items[i];
    _items[i] = NoorPlaylist(id: old.id, name: clean, entries: old.entries);
    await _save();
  }

  Future<void> delete(String id) async {
    await init();
    _items.removeWhere((p) => p.id == id);
    await _save();
  }

  Future<void> add(String id, PlaylistEntry entry) async {
    await init();
    final i = _items.indexWhere((p) => p.id == id);
    if (i < 0) return;
    final old = _items[i];
    if (old.entries.any((e) => e.uri == entry.uri)) return;
    _items[i] = NoorPlaylist(id: old.id, name: old.name, entries: [...old.entries, entry]);
    await _save();
  }

  Future<void> remove(String id, String uri) async {
    await init();
    final i = _items.indexWhere((p) => p.id == id);
    if (i < 0) return;
    final old = _items[i];
    _items[i] = NoorPlaylist(id: old.id, name: old.name,
      entries: old.entries.where((e) => e.uri != uri).toList());
    await _save();
  }

  Future<void> reorder(String id, int oldIndex, int newIndex) async {
    await init();
    final i = _items.indexWhere((p) => p.id == id);
    if (i < 0) return;
    final old = _items[i];
    final entries = [...old.entries];
    if (newIndex > oldIndex) newIndex--;
    final item = entries.removeAt(oldIndex);
    entries.insert(newIndex, item);
    _items[i] = NoorPlaylist(id: old.id, name: old.name, entries: entries);
    await _save();
  }
}
