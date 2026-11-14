class MeterOcrCandidate {
  final String digits;
  final bool hasDecimal;
  final int valueTenths;
  final int score;
  final int confusionCorrections;
  final String rawSnippet;

  const MeterOcrCandidate({
    required this.digits,
    required this.hasDecimal,
    required this.valueTenths,
    required this.score,
    required this.confusionCorrections,
    required this.rawSnippet,
  });

  @override
  String toString() => 'MeterOcrCandidate($digits, val: $valueTenths, score: $score)';
}

class MeterOcrParser {
  static const Map<String, String> _charConfusions = {
    'O': '0', 'o': '0', 'Q': '0', 'D': '0',
    'I': '1', 'l': '1', '|': '1', 'i': '1', '!': '1',
    'Z': '2', 'z': '2',
    'S': '5', 's': '5',
    'B': '8',
    'b': '6',
    'g': '9', 'q': '9',
  };

  /// Parses raw OCR output into ranked meter reading candidates (4-7 digits).
  static List<MeterOcrCandidate> parse({
    required String rawText,
    int targetDigits = 5,
    bool hasRedDecimalDigit = false,
  }) {
    if (rawText.trim().isEmpty) return [];

    final candidates = <MeterOcrCandidate>[];
    final lines = rawText.split('\n');

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      // Evaluate both space-collapsed and original text
      final variants = <String>[line];
      final collapsed = line.replaceAll(RegExp(r'\s+'), '');
      if (collapsed != line) {
        variants.add(collapsed);
      }

      for (final text in variants) {
        // Pattern 1: Digits with explicit decimal separator (.,)
        final decimalMatches = RegExp(r'(\d{3,6})[.,](\d{1})\b').allMatches(text);
        for (final m in decimalMatches) {
          final intPart = m.group(1)!;
          final decPart = m.group(2)!;
          final fullDigits = '$intPart$decPart';
          final tenths = int.parse(intPart) * 10 + int.parse(decPart);
          candidates.add(MeterOcrCandidate(
            digits: fullDigits,
            hasDecimal: true,
            valueTenths: tenths,
            score: _calculateScore(
              digits: fullDigits,
              targetDigits: targetDigits,
              hasDecimal: true,
              hasRedDecimalDigit: hasRedDecimalDigit,
              confusionCorrections: 0,
            ),
            confusionCorrections: 0,
            rawSnippet: m.group(0)!,
          ));
        }

        // Pattern 2: Clean 4-7 digit sequences
        final digitMatches = RegExp(r'\b\d{4,7}\b').allMatches(text);
        for (final m in digitMatches) {
          final digits = m.group(0)!;
          final tenths = _computeTenths(digits, hasRedDecimalDigit, targetDigits);
          candidates.add(MeterOcrCandidate(
            digits: digits,
            hasDecimal: false,
            valueTenths: tenths,
            score: _calculateScore(
              digits: digits,
              targetDigits: targetDigits,
              hasDecimal: false,
              hasRedDecimalDigit: hasRedDecimalDigit,
              confusionCorrections: 0,
            ),
            confusionCorrections: 0,
            rawSnippet: digits,
          ));
        }

        // Pattern 3: Confusion recovery on alphanumeric tokens
        final wordMatches = RegExp(r'\b[A-Za-z0-9|!.,]{4,8}\b').allMatches(text);
        for (final m in wordMatches) {
          final rawWord = m.group(0)!;
          if (RegExp(r'^\d+$').hasMatch(rawWord)) continue; // Already processed by Pattern 2

          var corrected = '';
          var corrections = 0;
          for (var i = 0; i < rawWord.length; i++) {
            final ch = rawWord[i];
            if (RegExp(r'\d').hasMatch(ch) || ch == '.' || ch == ',') {
              corrected += ch;
            } else if (_charConfusions.containsKey(ch)) {
              corrected += _charConfusions[ch]!;
              corrections++;
            } else {
              corrected += ch;
            }
          }

          if (corrections == 0) continue; // No confusions resolved

          final decMatch = RegExp(r'^(\d{3,6})[.,](\d{1})$').firstMatch(corrected);
          if (decMatch != null) {
            final intPart = decMatch.group(1)!;
            final decPart = decMatch.group(2)!;
            final fullDigits = '$intPart$decPart';
            candidates.add(MeterOcrCandidate(
              digits: fullDigits,
              hasDecimal: true,
              valueTenths: int.parse(intPart) * 10 + int.parse(decPart),
              score: _calculateScore(
                digits: fullDigits,
                targetDigits: targetDigits,
                hasDecimal: true,
                hasRedDecimalDigit: hasRedDecimalDigit,
                confusionCorrections: corrections,
              ),
              confusionCorrections: corrections,
              rawSnippet: rawWord,
            ));
          } else if (RegExp(r'^\d{4,7}$').hasMatch(corrected)) {
            candidates.add(MeterOcrCandidate(
              digits: corrected,
              hasDecimal: false,
              valueTenths: _computeTenths(corrected, hasRedDecimalDigit, targetDigits),
              score: _calculateScore(
                digits: corrected,
                targetDigits: targetDigits,
                hasDecimal: false,
                hasRedDecimalDigit: hasRedDecimalDigit,
                confusionCorrections: corrections,
              ),
              confusionCorrections: corrections,
              rawSnippet: rawWord,
            ));
          }
        }
      }
    }

    // Deduplicate candidates by digits & valueTenths, preserving highest score
    final unique = <String, MeterOcrCandidate>{};
    for (final c in candidates) {
      final key = '${c.digits}_${c.valueTenths}';
      if (!unique.containsKey(key) || c.score > unique[key]!.score) {
        unique[key] = c;
      }
    }

    final result = unique.values.toList()
      ..sort((a, b) {
        final cmp = b.score.compareTo(a.score);
        if (cmp != 0) return cmp;
        return a.confusionCorrections.compareTo(b.confusionCorrections);
      });

    return result;
  }

  static int _computeTenths(String digits, bool hasRedDecimalDigit, int targetDigits) {
    final val = int.tryParse(digits) ?? 0;
    if (hasRedDecimalDigit && digits.length > targetDigits) {
      return val; // Last digit is tenths
    }
    return val * 10;
  }

  static int _calculateScore({
    required String digits,
    required int targetDigits,
    required bool hasDecimal,
    required bool hasRedDecimalDigit,
    required int confusionCorrections,
  }) {
    var score = 100;
    final lenDiff = (digits.length - targetDigits).abs();
    score -= lenDiff * 25;
    score -= confusionCorrections * 8;
    if (digits.startsWith('0')) score += 15;
    if (hasDecimal && hasRedDecimalDigit) score += 25;
    return score;
  }
}
