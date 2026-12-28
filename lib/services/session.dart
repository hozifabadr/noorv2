import 'dart:async';
import 'dart:convert';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio.dart';
import 'downloads.dart';
import 'reminders.dart';

class SavedTrack {
  const SavedTrack(this.uri, this.item, {this.start, this.end});
  final Uri uri;
  final MediaItem item;

  /// Set for a part cut out of a longer recording.
  final Duration? start, end;

  Map<String, Object?> toJson() => {
    'u': uri.toString(),
    'id': item.id,
    't': item.title,
    'al': item.album,
    'ar': item.artist,
    'x': item.extras,
    if (start != null) 'cs': start!.inMilliseconds,
    if (end != null) 'ce': end!.inMilliseconds,
  };

  factory SavedTrack.fromJson(Map<String, dynamic> data) => SavedTrack(
    Uri.parse(data['u'] as String),
    MediaItem(
      id: data['id'] as String,
      title: data['t'] as String,
      album: data['al'] as String?,
      artist: data['ar'] as String?,
      artUri: QuranAudio.artwork,
      extras: (data['x'] as Map?)?.cast<String, dynamic>(),
    ),
    start: data['cs'] == null ? null : Duration(milliseconds: data['cs'] as int),
    end: data['ce'] == null ? null : Duration(milliseconds: data['ce'] as int),
  );

  bool get remote => uri.scheme == 'http' || uri.scheme == 'https';
}

/// Remembers the last recitation and its position, across app restarts, and
/// continues it from the same place after the internet connection drops.
class PlaybackSession extends ChangeNotifier {
  PlaybackSession._();
  static final instance = PlaybackSession._();

  static const _queueKey = 'resumeQueue';
  static const _positionKey = 'resumePosition';
  static const _maxSaved = 6236;
  static const _stallSeconds = 40;
  static const _giveUpAfter = Duration(minutes: 30);

  SharedPreferences? _prefs;
  List<SavedTrack> _items = const [];
  int _index = 0;
  Duration _position = Duration.zero;
  double _speed = 1.0;
  LoopMode _loop = LoopMode.off;
  bool _hidden = false;

  /// Queue that has actually played; only that one is retried automatically.
  String? _readySignature;
  String? _storedSignature;
  DateTime _lastWrite = DateTime.fromMillisecondsSinceEpoch(0);
  bool _reconnecting = false;
  bool _loading = false;
  int _generation = 0;
  String? _retryQueue;
  String? _pending;
  DateTime _pendingSince = DateTime.fromMillisecondsSinceEpoch(0);
  int _stalled = 0;
  Duration _stalledAt = Duration.zero;

  bool get reconnecting => _reconnecting;
  Duration get position => _position;
  MediaItem? get saved =>
      _items.isEmpty ? null : _items[_index.clamp(0, _items.length - 1).toInt()].item;

  /// The player dropped out although the user did not pause or stop it.
  bool get holding {
    if (_reconnecting) return true;
    final player = QuranAudio.player;
    return player.processingState == ProcessingState.idle && _canRecover;
  }

  bool get _canRecover =>
      QuranAudio.player.playing &&
      _readySignature != null &&
      _signature() == _readySignature &&
      _index < _items.length &&
      _items[_index].remote;

  bool get showSaved => saved != null && !_hidden;
  bool isSaved(Uri uri) => saved?.id == uri.toString();

  Future<void> init() async {
    final player = QuranAudio.player;
    try {
      _prefs = await SharedPreferences.getInstance();
      final queue = _prefs!.getString(_queueKey);
      final where = _prefs!.getString(_positionKey);
      if (queue != null && where != null) {
        _items = [
          for (final row in jsonDecode(queue) as List)
            SavedTrack.fromJson(row as Map<String, dynamic>),
        ];
        final data = jsonDecode(where) as Map<String, dynamic>;
        _index = (data['i'] as int).clamp(0, _items.isEmpty ? 0 : _items.length - 1).toInt();
        _position = Duration(milliseconds: data['p'] as int);
        _speed = (data['s'] as num).toDouble();
        _loop = LoopMode.values[data['l'] as int];
        _hidden = data['h'] as bool;
        // A queue of ibtihalat saved by an earlier version points at links
        // that are no longer used: forget it.
        if (_items.any((t) => t.item.id.startsWith('https://archive.org/'))) {
          _items = const [];
        }
      }
    } catch (error) {
      debugPrint('Resume state: $error');
      _items = const [];
    }
    player.positionStream.listen((_) => _capture());
    player.playerStateStream.listen((_) => _capture(now: true));
    player.errorStream.listen((error) {
      debugPrint('Playback error: ${error.message}');
      if (_canRecover) _reconnect();
    });
    Timer.periodic(const Duration(seconds: 1), (_) => _watch());
    notifyListeners();
  }

  String? _signature() {
    final tags = QuranAudio.player.sequence.map((s) => s.tag);
    final ids = [for (final tag in tags) if (tag is MediaItem) tag.id];
    return ids.isEmpty ? null : '${ids.length}:${Object.hashAll(ids)}';
  }

  void _capture({bool now = false}) {
    if (_reconnecting) return;
    final player = QuranAudio.player;
    final state = player.processingState;
    if (state != ProcessingState.ready && state != ProcessingState.completed) {
      return;
    }
    final index = player.currentIndex;
    final signature = _signature();
    if (index == null || signature == null) return;
    final changed = signature != _readySignature;
    if (changed) {
      // The player announces a new queue while still reporting the previous
      // one as ready, so wait until it settles before saving it.
      if (signature != _pending) {
        _pending = signature;
        _pendingSince = DateTime.now();
        return;
      }
      if (DateTime.now().difference(_pendingSince) < const Duration(seconds: 1)) {
        return;
      }
      final sources = player.sequence;
      if (!sources.every((s) =>
          (s is UriAudioSource && s.tag is MediaItem) ||
          (s is ClippingAudioSource && s.tag is MediaItem))) {
        return;
      }
      _items = [
        for (final s in sources)
          if (s is ClippingAudioSource)
            SavedTrack(s.child.uri, s.tag as MediaItem,
                start: s.start ?? Duration.zero, end: s.end)
          else
            SavedTrack((s as UriAudioSource).uri, (s as UriAudioSource).tag as MediaItem),
      ];
      _readySignature = signature;
    }
    final moved = index != _index;
    _index = index;
    _position = state == ProcessingState.completed ? Duration.zero : player.position;
    _speed = player.speed;
    _loop = player.loopMode;
    final shown = _hidden;
    _hidden = false;
    final due = DateTime.now().difference(_lastWrite) >= const Duration(seconds: 3);
    if (changed || moved || now || due) _write();
    if (changed || moved || shown) notifyListeners();
  }

  void _write() {
    final prefs = _prefs;
    if (prefs == null || _items.isEmpty) return;
    _lastWrite = DateTime.now();
    // Long ayah repetitions are trimmed to a window around the current item.
    var start = 0;
    if (_items.length > _maxSaved) {
      start = (_index - _maxSaved ~/ 2).clamp(0, _items.length - _maxSaved).toInt();
    }
    final signature = '$_readySignature@$start';
    if (signature != _storedSignature) {
      _storedSignature = signature;
      prefs.setString(_queueKey,
          jsonEncode(_items.skip(start).take(_maxSaved).map((t) => t.toJson()).toList()));
    }
    prefs.setString(_positionKey, jsonEncode({
      'i': _index - start,
      'p': _position.inMilliseconds,
      's': _speed,
      'l': _loop.index,
      'h': _hidden,
    }));
  }

  /// A downloaded copy is preferred, so it continues without a connection.
  List<AudioSource> _sources() {
    final downloads = QuranDownloads.instance;
    return [
      for (final track in _items)
        if (track.start == null)
          AudioSource.uri(_resolve(downloads, track), tag: track.item)
        else
          ClippingAudioSource(
            child: AudioSource.uri(_resolve(downloads, track), tag: track.item),
            start: track.start,
            end: track.end,
            tag: track.item,
          ),
    ];
  }

  Uri _resolve(QuranDownloads downloads, SavedTrack track) {
    // Bundled recordings and silent gaps stay as they are. Ibtihalat saved by
    // older versions point to files that are no longer bundled.
    if (track.uri.scheme == 'asset' &&
        !track.uri.path.contains('devotional/')) {
      return track.uri;
    }
    // A part of a surah marks its id with a fragment.
    final original = Uri.tryParse(track.item.id.split('#').first);
    if (original == null) return track.uri;
    final file = downloads.localFile(original);
    if (file != null) return Uri.file(file.path);
    return original.scheme == 'https' || original.scheme == 'http'
        ? original
        : track.uri;
  }

  Future<void> _load() async {
    final player = QuranAudio.player;
    await player.setSpeed(_speed);
    await player.setLoopMode(_loop);
    await player
        .setAudioSources(_sources(), initialIndex: _index, initialPosition: _position)
        .timeout(const Duration(seconds: 25));
  }

  /// Play the saved recitation from where it stopped.
  Future<void> resume() async {
    if (saved == null) return;
    _finishRetry();
    _readySignature = null;
    await QuranDownloads.instance.init();
    await Reminders.instance.requestMediaPermissionOnce();
    await QuranAudio.player.pause();
    await _load();
    // play() completes only when playback ends, so it is not awaited.
    unawaited(QuranAudio.player.play());
  }

  void cancelReconnect() {
    if (!_reconnecting) return;
    _finishRetry();
    _readySignature = null;
    notifyListeners();
  }

  void _finishRetry() {
    _reconnecting = false;
    _generation++;
  }

  /// Save the exact position before the player is paused or stopped.
  void remember() {
    if (QuranAudio.player.processingState == ProcessingState.ready) {
      _capture(now: true);
    }
  }

  /// Close the mini player; the position is still kept for that recording.
  void dismiss() {
    cancelReconnect();
    _hidden = true;
    _write();
    notifyListeners();
  }

  void _watch() {
    final player = QuranAudio.player;
    if (_reconnecting) {
      // Playback recovered by itself, or the user moved on to something else.
      final recovered =
          !_loading && player.processingState == ProcessingState.ready;
      if (recovered || !player.playing || _signature() != _retryQueue) {
        _finishRetry();
        notifyListeners();
        QuranAudio.handler.refreshState();
      }
      return;
    }
    _capture();
    if (holding) {
      _reconnect();
      return;
    }
    // Some phones keep buffering forever instead of reporting an error.
    final stuck = player.processingState == ProcessingState.buffering &&
        _canRecover &&
        player.position == _stalledAt;
    _stalledAt = player.position;
    _stalled = stuck ? _stalled + 1 : 0;
    if (_stalled >= _stallSeconds) _reconnect();
  }

  Future<void> _reconnect() async {
    if (_reconnecting) return;
    _reconnecting = true;
    _stalled = 0;
    final generation = ++_generation;
    final began = DateTime.now();
    final player = QuranAudio.player;
    final queue = _retryQueue = _readySignature;
    notifyListeners();
    QuranAudio.handler.refreshState();
    bool wanted() => generation == _generation &&
        player.playing && _signature() == queue;
    var attempt = 0;
    while (wanted() && DateTime.now().difference(began) < _giveUpAfter) {
      await Future<void>.delayed(Duration(seconds: attempt++ < 12 ? 5 : 15));
      if (!wanted()) break;
      _loading = true;
      try {
        await _load();
        break;
      } catch (error) {
        debugPrint('Reconnect: $error');
      } finally {
        _loading = false;
      }
    }
    if (generation != _generation) return;
    _finishRetry();
    if (player.processingState == ProcessingState.idle && _signature() == queue) {
      // Gave up: keep the position and offer it in the mini player.
      _readySignature = null;
      await player.pause();
    }
    notifyListeners();
    QuranAudio.handler.refreshState();
  }
}
