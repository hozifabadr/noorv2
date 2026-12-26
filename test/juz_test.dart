import 'package:flutter_test/flutter_test.dart';
import 'package:noor/data/mushaf.dart';
import 'package:noor/data/repository.dart';
import 'package:noor/services/audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('تغطي الأجزاء الثلاثون كل الآيات دون تكرار', () async {
    final index = await MushafIndex.data;
    final quran = await Repository.quran;
    var total = 0;
    for (var juz = 1; juz <= 30; juz++) {
      total += QuranAudio.juzAyat(index, quran, juz, juz).length;
    }
    expect(total, 6236);
    final second = QuranAudio.juzAyat(index, quran, 2, 2);
    expect((second.first.$1.id, second.first.$2), (2, 142));
    expect(QuranAudio.juzAyat(index, quran, 30, 30).last.$1.id, 114);

    // Eight quarters make up each juz.
    for (var juz = 1; juz <= 30; juz++) {
      final byRub = QuranAudio.rubAyat(quran, (juz - 1) * 8 + 1, 8);
      expect(byRub.length, QuranAudio.juzAyat(index, quran, juz, juz).length);
    }
  });
}
