/// Wording and counting for the daily ward. A juz is 20 pages of the Madinah
/// Mushaf, so a quarter (rub') is two and a half.
library;

const pagesPerRub = 2.5;

/// How every reminder of the Quran ward begins; it has its own recording.
const quranWardText = 'بقي من وردك اليومي';

String _digits(int value) => '$value'
    .split('')
    .map((d) => '٠١٢٣٤٥٦٧٨٩'[int.parse(d)])
    .join();

String rubsLabel(int rubs) => switch (rubs) {
      1 => 'ربع واحد',
      2 => 'ربعان',
      >= 3 && <= 10 => '${_digits(rubs)} أرباع',
      _ => '${_digits(rubs)} ربعًا',
    };

String pagesLabel(int pages) => switch (pages) {
      1 => 'صفحة واحدة',
      2 => 'صفحتان',
      >= 3 && <= 10 => '${_digits(pages)} صفحات',
      _ => '${_digits(pages)} صفحة',
    };

String adhkarItemsLabel(int count) => switch (count) {
      1 => 'ذكر واحد',
      2 => 'ذكران',
      >= 3 && <= 10 => '${_digits(count)} أذكار',
      _ => '${_digits(count)} ذكرًا',
    };

/// The size of the whole ward, in the unit the user chose it in.
String wardSizeLabel(int goal, {required bool inRubs}) {
  if (!inRubs) return pagesLabel(goal);
  final rubs = (goal / pagesPerRub).round();
  return switch (rubs) {
    2 => 'نصف حزب',
    4 => 'حزب',
    8 => 'جزء',
    16 => 'جزءان',
    _ => rubsLabel(rubs),
  };
}

/// What is left of the Quran ward, or null when it is complete.
String? wardRemainingLabel(int done, int goal, {required bool inRubs}) {
  if (done >= goal) return null;
  if (!inRubs) return pagesLabel(goal - done);
  final left = (goal / pagesPerRub).round() - (done / pagesPerRub).floor();
  return rubsLabel(left < 1 ? 1 : left);
}

/// Today's progress, in the words the reminders use.
class WardStatus {
  const WardStatus({
    required this.date,
    required this.fullText,
    required this.afternoonFullText,
    this.todayText,
    this.afternoonText,
    this.resumeText,
    this.resumeAt,
  });

  /// The day the progress belongs to.
  final DateTime date;

  /// Used for the following days, when nothing has been read yet.
  final String fullText, afternoonFullText;

  /// What is left today; null when there is nothing left to remind about.
  final String? todayText, afternoonText, resumeText;

  /// When to remind after the reader was left in the middle.
  final DateTime? resumeAt;
}
