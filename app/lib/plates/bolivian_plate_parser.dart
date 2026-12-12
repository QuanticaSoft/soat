/// A plate found in OCR text, with how many characters had to be fixed
/// to fit the Bolivian format.
class PlateMatch {
  const PlateMatch(this.plate, this.corrections);

  final String plate;
  final int corrections;

  bool get isExact => corrections == 0;

  @override
  bool operator ==(Object other) =>
      other is PlateMatch &&
      other.plate == plate &&
      other.corrections == corrections;

  @override
  int get hashCode => Object.hash(plate, corrections);

  @override
  String toString() => 'PlateMatch($plate, corrections: $corrections)';
}

/// Extracts a Bolivian plate (3–4 digits followed by 3 letters, e.g.
/// `1234ABC`) from raw OCR text.
class BolivianPlateParser {
  const BolivianPlateParser();

  static final RegExp _platePattern = RegExp(r'^\d{3,4}[A-Z]{3}$');
  static final RegExp _nonAlphanumeric = RegExp(r'[^A-Z0-9]');
  static const int _letterCount = 3;

  // OCR engines confuse these shapes; the expected character class at each
  // position tells us which reading is the right one.
  static const Map<String, String> _letterToDigit = {
    'O': '0',
    'Q': '0',
    'D': '0',
    'I': '1',
    'L': '1',
    'Z': '2',
    'S': '5',
    'G': '6',
    'T': '7',
    'B': '8',
  };
  static const Map<String, String> _digitToLetter = {
    '0': 'O',
    '1': 'I',
    '2': 'Z',
    '4': 'A',
    '5': 'S',
    '6': 'G',
    '7': 'T',
    '8': 'B',
  };

  bool isValid(String plate) => _platePattern.hasMatch(normalize(plate));

  String normalize(String text) =>
      text.toUpperCase().replaceAll(_nonAlphanumeric, '');

  /// Returns the most plausible plate in [ocrText], or null if none fits.
  ///
  /// Prefers candidates that needed fewer corrections, then 4-digit plates
  /// over 3-digit ones (a 3-digit window inside a 4-digit plate would
  /// otherwise drop the first digit).
  PlateMatch? parse(String ocrText) {
    PlateMatch? best;
    for (final candidate in _candidateStrings(ocrText)) {
      for (final match in _matchesIn(candidate)) {
        if (best == null || _isBetter(match, best)) best = match;
      }
    }
    return best;
  }

  // Plates may be read as one line ("1234 ABC") or split across two lines
  // by the OCR engine, so consecutive lines are also tried joined.
  Iterable<String> _candidateStrings(String ocrText) sync* {
    final lines = ocrText
        .split('\n')
        .map(normalize)
        .where((line) => line.isNotEmpty)
        .toList();
    yield* lines;
    for (var i = 0; i + 1 < lines.length; i++) {
      yield lines[i] + lines[i + 1];
    }
  }

  Iterable<PlateMatch> _matchesIn(String text) sync* {
    for (final length in const [7, 6]) {
      for (var start = 0; start + length <= text.length; start++) {
        final match = _correct(text.substring(start, start + length));
        if (match != null) yield match;
      }
    }
  }

  PlateMatch? _correct(String window) {
    final digitCount = window.length - _letterCount;
    final buffer = StringBuffer();
    var corrections = 0;

    for (var i = 0; i < window.length; i++) {
      final char = window[i];
      final expectsDigit = i < digitCount;
      final isDigit = _isDigit(char);

      if (expectsDigit == isDigit) {
        buffer.write(char);
        continue;
      }
      final fixed = expectsDigit ? _letterToDigit[char] : _digitToLetter[char];
      if (fixed == null) return null;
      buffer.write(fixed);
      corrections++;
    }

    // Accepting a window that is mostly corrections would turn arbitrary
    // text (e.g. "BOLIVIA") into fake plates.
    if (corrections > 2) return null;
    return PlateMatch(buffer.toString(), corrections);
  }

  bool _isBetter(PlateMatch candidate, PlateMatch current) {
    if (candidate.corrections != current.corrections) {
      return candidate.corrections < current.corrections;
    }
    return candidate.plate.length > current.plate.length;
  }

  bool _isDigit(String char) => _digit.hasMatch(char);

  static final RegExp _digit = RegExp(r'\d');
}
