import 'package:flutter_test/flutter_test.dart';
import 'package:noor/data/ayah_marks.dart';
import 'package:noor/services/mushaf_images.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('أماكن الآيات كاملة في المصحفين', () async {
    for (final edition in MushafEdition.values) {
      final marks = await AyahMarks.load(edition);
      expect(marks.pages.length, 604);
      expect(marks.pages.fold<int>(0, (n, p) => n + p.length), 6236);
    }
  });

  test('الضغط على علامة الآية يختار نفس الآية', () async {
    for (final edition in MushafEdition.values) {
      final marks = await AyahMarks.load(edition);
      var position = 0;
      for (var page = 1; page <= 604; page++) {
        for (final (x, y) in marks.pages[page - 1]) {
          expect(
            marks.ayahAt(page, x / marks.width, y / marks.height),
            position++,
            reason: '${edition.name} صفحة $page',
          );
        }
      }
    }
  });
}
