import 'package:flutter_test/flutter_test.dart';
import 'package:soat/plates/bolivian_plate_parser.dart';

void main() {
  const parser = BolivianPlateParser();

  group('parse', () {
    test('reads a clean 4-digit plate', () {
      expect(parser.parse('1234ABC'), const PlateMatch('1234ABC', 0));
    });

    test('reads a 3-digit plate', () {
      expect(parser.parse('123ABC'), const PlateMatch('123ABC', 0));
    });

    test('ignores spaces, hyphens and lowercase', () {
      expect(parser.parse('1234 - abc'), const PlateMatch('1234ABC', 0));
    });

    test('ignores the country label and other frame text', () {
      const ocr = 'BOLIVIA\n2468 KLM\nAUTOMOTORES SANTA CRUZ';
      expect(parser.parse(ocr)?.plate, '2468KLM');
    });

    test('joins digits and letters split across two lines', () {
      expect(parser.parse('BOLIVIA\n1234\nABC')?.plate, '1234ABC');
    });

    test('fixes letters read in digit positions', () {
      expect(parser.parse('12O4ABC'), const PlateMatch('1204ABC', 1));
    });

    test('fixes digits read in letter positions', () {
      expect(parser.parse('1234A8C'), const PlateMatch('1234ABC', 1));
    });

    test('prefers an exact match over a corrected one', () {
      expect(parser.parse('O123ABC'), const PlateMatch('123ABC', 0));
    });

    test('returns null when nothing looks like a plate', () {
      expect(parser.parse('BOLIVIA'), isNull);
      expect(parser.parse(''), isNull);
    });

    test('rejects windows that need too many corrections', () {
      expect(parser.parse('OOOOABC'), isNull);
    });
  });

  group('isValid', () {
    test('accepts valid plates in any presentation', () {
      expect(parser.isValid('1234ABC'), isTrue);
      expect(parser.isValid('123 abc'), isTrue);
    });

    test('rejects invalid plates', () {
      expect(parser.isValid('12ABC'), isFalse);
      expect(parser.isValid('ABC1234'), isFalse);
      expect(parser.isValid('12345ABC'), isFalse);
    });
  });
}
