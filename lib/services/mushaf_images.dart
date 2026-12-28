import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// The two page sets of the Madinah Mushaf the reader can switch between.
enum MushafEdition {
  /// Colour-coded tajweed pages (KFGQPC V4), rendered by SakinaDevGroup.
  tajweed(
    repo: 'SakinaDevGroup/mushaf-tajweed-cdn',
    commit: '3980ea94c03db158c3f18c80ecbc08e64f699abf',
    folder: 'mushaf_tajweed',
    suffix: 'png',
    megabytes: '١٢٠',
  ),

  /// The plain printed Madinah Mushaf: black ink on a transparent page, so
  /// one download serves both the day and the night theme.
  madinah(
    repo: 'Miftah-Fentaw/Quran-Images',
    commit: 'cca352724b9f29e326e077ce142172ddd9006368',
    folder: 'mushaf_madinah',
    suffix: 'webp',
    megabytes: '١٩٠',
  );

  const MushafEdition({
    required this.repo,
    required this.commit,
    required this.folder,
    required this.suffix,
    required this.megabytes,
  });

  final String repo;
  // A fixed commit, so the pages cannot change underneath the app.
  final String commit;
  final String folder;
  final String suffix;
  final String megabytes;

  String path(int page, bool dark) => switch (this) {
        tajweed => '${dark ? 'dark' : 'light'}/p$page.png',
        madinah => 'webp/${'$page'.padLeft(3, '0')}.webp',
      };

  String fileName(int page, bool dark) => switch (this) {
        tajweed => '${dark ? 'dark' : 'light'}_$page.$suffix',
        madinah => 'p_$page.$suffix',
      };

  /// Accepts only an image of the expected type, never an error page.
  bool accepts(List<int> bytes) {
    if (bytes.length < 5000) return false;
    bool has(int at, String text) =>
        String.fromCharCodes(bytes, at, at + text.length) == text;
    return switch (this) {
      tajweed => has(1, 'PNG'),
      madinah => has(0, 'RIFF') && has(8, 'WEBP'),
    };
  }
}

/// Mushaf page images. Each page is downloaded once and kept on the phone.
class MushafImages extends ChangeNotifier {
  MushafImages._();
  static final instance = MushafImages._();

  static const pageCount = 604;

  final Map<String, Future<File>> _jobs = {};
  final Set<MushafEdition> _complete = {};
  MushafEdition? downloadingEdition;
  int downloaded = 0;

  bool get downloadingAll => downloadingEdition != null;
  bool isComplete(MushafEdition edition) => _complete.contains(edition);

  static List<Uri> urls(MushafEdition edition, int page, bool dark) {
    final path = edition.path(page, dark);
    return [
      Uri.parse(
          'https://raw.githubusercontent.com/${edition.repo}/${edition.commit}/$path'),
      Uri.parse(
          'https://cdn.jsdelivr.net/gh/${edition.repo}@${edition.commit}/$path'),
    ];
  }

  Future<File> page(MushafEdition edition, int page, {required bool dark}) {
    final key = '${edition.folder}/${edition.fileName(page, dark)}';
    return _jobs[key] ??= _fetch(edition, page, dark).whenComplete(() {
      _jobs.remove(key);
    });
  }

  Future<File> _fetch(MushafEdition edition, int page, bool dark) async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}/${edition.folder}');
    await directory.create(recursive: true);
    final target = File('${directory.path}/${edition.fileName(page, dark)}');
    if (await target.exists()) return target;
    for (final url in urls(edition, page, dark)) {
      try {
        final response =
            await http.get(url).timeout(const Duration(seconds: 20));
        final bytes = response.bodyBytes;
        if (response.statusCode != 200 || !edition.accepts(bytes)) continue;
        final part = File('${target.path}.part');
        await part.writeAsBytes(bytes, flush: true);
        return await part.rename(target.path);
      } catch (error) {
        debugPrint('Mushaf page $page: $error');
      }
    }
    throw const HttpException('Mushaf page unavailable');
  }

  /// Saves every page for offline reading. Saved pages are skipped, so a
  /// stopped download continues where it left off.
  Future<void> downloadAll(MushafEdition edition, {required bool dark}) async {
    if (downloadingAll) return;
    downloadingEdition = edition;
    downloaded = 0;
    notifyListeners();
    try {
      for (var p = 1;
          p <= pageCount && downloadingEdition == edition;
          p++) {
        await page(edition, p, dark: dark);
        downloaded = p;
        notifyListeners();
      }
      if (downloaded == pageCount) _complete.add(edition);
    } finally {
      downloadingEdition = null;
      notifyListeners();
    }
  }

  void stop() {
    downloadingEdition = null;
    notifyListeners();
  }
}
