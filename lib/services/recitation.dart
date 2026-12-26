import '../data/recitation_spellings.dart';

const _h = r'[\u064B-\u065F\u06D6-\u06ED]*';
final _silentWaw =
    RegExp(r'(?<!\u0670)\u0648' '$_h' r'\u0670(?=' '$_h' r'[\u0627\u0629\u062A\u0647])');
final _dottedAlif = RegExp(r'\u0649' '$_h' r'\u0670(?=' '$_h' r'\u0640?' '$_h' r'[\u0621-\u064A])');
final _wawAlifEnd = RegExp(r'\u0624' '$_h' r'\u0627' '$_h' r'$');
final _marks =
    RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u0640\u06D6-\u06ED\u200C-\u200F]');

/// Folds a word to the letters that are compared: no vowels, no alif or hamza,
/// no doubled letters. So the Mushaf spelling meets the everyday spelling.
/// Empty for signs that are not words, such as ۞.
String recitationKey(String word) {
  final letters = word
      .replaceAll(_silentWaw, '\u0627')
      .replaceAll(_dottedAlif, '\u0627')
      .replaceAll(_wawAlifEnd, '\u0627')
      .replaceAll('\u06E7', '\u064A')
      .replaceAll('\u06E8', '\u0646')
      .replaceAll(_marks, '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll(RegExp('[ئء]'), '')
      .replaceAll(RegExp(r'[^\u0621-\u064A]'), '');
  final bare = letters.replaceAll('ا', '');
  return _single(bare.isEmpty ? letters : bare);
}

String _single(String letters) =>
    letters.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);

/// Opening letters (الٓمٓ and the like) are the only words written without
/// vowels. They are recited by name, which recognizers cannot write.
final _vowels =
    RegExp(r'[\u064B-\u0650\u0652\u0656\u0657\u065E\u06E1]');

/// Said before a surah or a passage, and not part of the verses shown.
final _openings = {
  for (final w in 'أعوذ بالله من الشيطان الرجيم بسم الله الرحمن الرحيم'.split(' '))
    recitationKey(w),
};

enum WordState { hidden, correct, wrong, skipped }

/// Follows a reciter through [words].
class Recitation {
  Recitation(this.words, {this.ayahStarts = const {0}, int from = 0})
      : keys = [for (final w in words) recitationKey(w)],
        states = List.filled(words.length, WordState.hidden),
        next = from {
    _passSigns();
  }

  Recitation._copy(Recitation o)
      : words = o.words,
        ayahStarts = o.ayahStarts,
        keys = o.keys,
        states = List.of(o.states),
        next = o.next,
        missed = o.missed;

  final List<String> words;
  final Set<int> ayahStarts;
  final List<String> keys;
  final List<WordState> states;

  /// Index of the word expected now.
  int next;

  /// Something else was said where [next] was expected.
  bool missed = false;

  Recitation copy() => Recitation._copy(this);

  bool get done => next >= words.length;
  int get mistakes => states
      .where((s) => s == WordState.wrong || s == WordState.skipped)
      .length;

  static bool _same(String expected, String heard) {
    if (expected == heard) return true;
    if (recitationSpellings[expected]?.contains(heard) ?? false) return true;
    // Allow the recognizer one letter in a long word.
    return expected.length >= 5 && _oneApart(expected, heard);
  }

  static bool _oneApart(String a, String b) {
    if ((a.length - b.length).abs() > 1) return false;
    var i = 0;
    while (i < a.length && i < b.length && a[i] == b[i]) {
      i++;
    }
    final skipA = a.length >= b.length ? 1 : 0;
    final skipB = b.length >= a.length ? 1 : 0;
    return a.substring(i + skipA) == b.substring(i + skipB);
  }

  bool _at(int i, String heard) => i < words.length && _same(keys[i], heard);

  void _reveal(WordState state) {
    states[next++] = state;
    missed = false;
    _passSigns();
  }

  void _passSigns() {
    while (next < words.length &&
        (keys[next].isEmpty ||
            (ayahStarts.contains(next) && !words[next].contains(_vowels)))) {
      states[next++] = WordState.correct;
    }
  }

  WordState get _result => missed ? WordState.wrong : WordState.correct;

  /// Reveals the expected word as help. It counts as a mistake.
  void hint() {
    if (!done) _reveal(WordState.skipped);
  }

  void hear(String text) {
    final heard = [
      for (final w in text.split(RegExp(r'\s+')))
        if (recitationKey(w).isNotEmpty) recitationKey(w),
    ];
    for (var i = 0; i < heard.length && !done; i++) {
      final word = heard[i];
      final after = i + 1 < heard.length ? heard[i + 1] : null;
      if (_at(next, word)) {
        _reveal(_result);
      } else if (after != null && _at(next, _single(word + after))) {
        // One written word heard as two, like يا أيها.
        _reveal(_result);
        i++;
      } else if (next + 1 < words.length &&
          _same(_single(keys[next] + keys[next + 1]), word)) {
        // Two words heard as one.
        _reveal(_result);
        if (!done) _reveal(WordState.correct);
      } else if (!_skipTo(word, after) && !_ignored(word)) {
        missed = true;
      }
    }
  }

  /// Up to three words were left out, if what follows agrees.
  bool _skipTo(String word, String? after) {
    for (var jump = 1; jump <= 3; jump++) {
      final at = next + jump;
      if (!_at(at, word)) continue;
      final confirmed = (after != null && _at(at + 1, after)) ||
          (jump == 1 && missed && word.length >= 3);
      if (!confirmed) continue;
      _reveal(missed ? WordState.wrong : WordState.skipped);
      while (next < at) {
        _reveal(WordState.skipped);
      }
      if (next == at) _reveal(WordState.correct);
      return true;
    }
    return false;
  }

  /// Opening formulas, and going back a few words to repeat them.
  bool _ignored(String word) {
    if (ayahStarts.contains(next) && _openings.contains(word)) return true;
    for (var back = 1; back <= 5 && next - back >= 0; back++) {
      if (_same(keys[next - back], word)) return true;
    }
    return false;
  }
}
