import 'package:flutter_test/flutter_test.dart';
import 'package:noor/data/repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('المصحف كامل', () async {
    final quran = await Repository.quran;
    expect(quran.length, 114);
    expect(quran.fold<int>(0, (n, s) => n + s.verses.length), 6236);
  });

  test('باقي المحتوى يُقرأ', () async {
    expect((await Repository.nawawi).length, 42);
    expect(await Repository.adhkar, isNotEmpty);
    expect(await Repository.learn, isNotEmpty);
    await Repository.videos;
  });
}
