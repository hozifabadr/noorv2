import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Private, persistent storage for individual recitations. A recording is
/// identified by its complete source URL, so different narrations never clash.
class QuranDownloads extends ChangeNotifier {
  QuranDownloads._();
  static final instance = QuranDownloads._();
  static const _limit = 512 * 1024 * 1024;
  Directory? _directory;
  final Set<String> _saved = {};
  final Map<String, DownloadJob> _jobs = {};
  Future<void>? _initializing;

  static final _keyCache = <Uri, String>{};
  static String keyFor(Uri uri) => _keyCache.putIfAbsent(
      uri, () => sha256.convert(utf8.encode(uri.toString())).toString());

  Future<void> init() => _initializing ??= _load();

  Future<void> _load() async {
    try {
      final support = await getApplicationSupportDirectory();
      final directory = Directory('${support.path}/noor_recitations');
      await directory.create(recursive: true);
      _directory = directory;
      await for (final entity in directory.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name.endsWith('.part')) {
          // Discard interrupted transfers, never present them as playable.
          try { await entity.delete(); } catch (_) {}
        } else if (name.endsWith('.mp3') && await entity.length() >= 256) {
          _saved.add(name.substring(0, name.length - 4));
        }
      }
    } catch (error) {
      debugPrint('Download storage: $error');
    }
    notifyListeners();
  }

  File? localFile(Uri uri) {
    final dir = _directory;
    final key = keyFor(uri);
    if (dir == null || !_saved.contains(key)) return null;
    return File('${dir.path}/$key.mp3');
  }

  bool isDownloaded(Uri uri) => localFile(uri) != null;
  int get count => _saved.length;
  DownloadJob? job(Uri uri) => _jobs[keyFor(uri)];

  Future<void> download(Uri uri, {String? assetPath}) async {
    await init();
    final dir = _directory;
    if (dir == null) throw StateError('تعذر استخدام مساحة التخزين');
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw StateError('رابط التلاوة غير صالح');
    }
    final key = keyFor(uri);
    if (_saved.contains(key) || _jobs.containsKey(key)) return;
    if (_jobs.length >= 3) throw StateError('انتظر انتهاء أحد التحميلات الثلاثة');
    final task = DownloadJob();
    _jobs[key] = task;
    final target = File('${dir.path}/$key.mp3');
    final part = File('${dir.path}/$key.part');
    IOSink? writer;
    notifyListeners();
    try {
      if (assetPath != null) {
        // Copy the bundled file on request so the shared Downloads screen
        // remains useful; playback itself never needs a network connection.
        final bytes = await rootBundle.load(assetPath);
        if (task.cancelled) throw const DownloadCancelled();
        if (bytes.lengthInBytes > _limit) throw StateError('حجم التسجيل كبير جدًا');
        await part.writeAsBytes(bytes.buffer.asUint8List(
          bytes.offsetInBytes, bytes.lengthInBytes), flush: true);
        if (task.cancelled) throw const DownloadCancelled();
        await part.rename(target.path);
        _saved.add(key);
        return;
      }
      final request = http.Request('GET', uri)
        ..headers['Accept'] = 'audio/mpeg, audio/*, */*'
        ..headers['Accept-Encoding'] = 'identity';
      final response = await task.client.send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      task.total = response.contentLength;
      if ((task.total ?? 0) > _limit) throw StateError('حجم التلاوة كبير جدًا');
      final type = response.headers['content-type'] ?? '';
      if (type.contains('text/') || type.contains('application/json')) {
        throw StateError('الخادم لم يرسل ملفًا صوتيًا');
      }
      final output = part.openWrite();
      writer = output;
      final clock = Stopwatch()..start();
      await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
        if (task.cancelled) throw const DownloadCancelled();
        task.received += chunk.length;
        if (task.received > _limit) throw StateError('حجم التلاوة كبير جدًا');
        output.add(chunk);
        if (clock.elapsedMilliseconds >= 200) {
          clock.reset();
          notifyListeners();
        }
      }
      await output.flush();
      await output.close();
      writer = null;
      if (task.cancelled) throw const DownloadCancelled();
      if (task.received < 256 || (task.total != null && task.total != task.received)) {
        throw StateError('ملف التحميل غير مكتمل');
      }
      // Reject common HTTP error pages, even if the server mislabeled them.
      final header = await part.openRead(0, 3).first;
      final id3 = header.length >= 3 && header[0] == 73 && header[1] == 68 && header[2] == 51;
      final mpeg = header.length >= 2 && header[0] == 255 && (header[1] & 224) == 224;
      if (!id3 && !mpeg) throw StateError('الملف المستلم ليس MP3 صالحًا');
      await part.rename(target.path);
      _saved.add(key);
    } catch (error) {
      if (task.cancelled) throw const DownloadCancelled();
      rethrow;
    } finally {
      task.client.close();
      try { await writer?.close(); } catch (_) {}
      try { if (await part.exists()) await part.delete(); } catch (_) {}
      _jobs.remove(key);
      notifyListeners();
    }
  }

  void cancel(Uri uri) {
    final task = job(uri);
    if (task == null) return;
    task.cancelled = true;
    task.client.close();
    notifyListeners();
  }

  Future<void> remove(Uri uri) async {
    final file = localFile(uri);
    if (file == null) return;
    if (await file.exists()) await file.delete();
    _saved.remove(keyFor(uri));
    notifyListeners();
  }
}

class DownloadJob {
  final http.Client client = http.Client();
  int received = 0;
  int? total;
  bool cancelled = false;
  double? get progress => total != null && total! > 0
      ? (received / total!).clamp(0.0, 1.0).toDouble() : null;
}

class DownloadCancelled implements Exception {
  const DownloadCancelled();
}
