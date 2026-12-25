import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Colour-coded tajweed pages of the Madinah Mushaf (KFGQPC V4), rendered by
/// SakinaDevGroup. Each page is downloaded once and kept on the phone.
class MushafImages extends ChangeNotifier {
  MushafImages._();
  static final instance = MushafImages._();

  // A fixed commit, so the pages cannot change underneath the app.
  static const _commit = '3980ea94c03db158c3f18c80ecbc08e64f699abf';
  static const _repo = 'SakinaDevGroup/mushaf-tajweed-cdn';
  static const pageCount = 604;

  final Map<String, Future<File>> _jobs = {};
  bool downloadingAll = false;
  int downloaded = 0;

  static List<Uri> urls(int page, bool dark) {
    final path = '${dark ? 'dark' : 'light'}/p$page.png';
    return [
      Uri.parse('https://raw.githubusercontent.com/$_repo/$_commit/$path'),
      Uri.parse('https://cdn.jsdelivr.net/gh/$_repo@$_commit/$path'),
    ];
  }

  Future<File> page(int page, {required bool dark}) {
    final key = '${dark ? 'dark' : 'light'}_$page';
    return _jobs[key] ??= _fetch(page, dark, key).whenComplete(() {
      _jobs.remove(key);
    });
  }

  Future<File> _fetch(int page, bool dark, String key) async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/mushaf_tajweed');
    await directory.create(recursive: true);
    final target = File('${directory.path}/$key.png');
    if (await target.exists()) return target;
    for (final url in urls(page, dark)) {
      try {
        final response =
            await http.get(url).timeout(const Duration(seconds: 20));
        final bytes = response.bodyBytes;
        // Accept only a complete PNG, never an error page.
        if (response.statusCode != 200 ||
            bytes.length < 5000 ||
            bytes[1] != 0x50 || bytes[2] != 0x4E || bytes[3] != 0x47) {
          continue;
        }
        final part = File('${target.path}.part');
        await part.writeAsBytes(bytes, flush: true);
        return part.rename(target.path);
      } catch (error) {
        debugPrint('Mushaf page $page: $error');
      }
    }
    throw const HttpException('Mushaf page unavailable');
  }

  /// Saves every page for offline reading. Saved pages are skipped, so a
  /// stopped download continues where it left off.
  Future<void> downloadAll({required bool dark}) async {
    if (downloadingAll) return;
    downloadingAll = true;
    downloaded = 0;
    notifyListeners();
    try {
      for (var p = 1; p <= pageCount && downloadingAll; p++) {
        await this.page(p, dark: dark);
        downloaded = p;
        notifyListeners();
      }
    } finally {
      downloadingAll = false;
      notifyListeners();
    }
  }

  void stop() {
    downloadingAll = false;
    notifyListeners();
  }
}
