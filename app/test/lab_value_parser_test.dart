import 'package:flutter_test/flutter_test.dart';
import 'package:tahasync_medaix/features/reports/data/lab_value_parser.dart';
import 'package:tahasync_medaix/features/reports/data/report_models.dart';

void main() {
  group('parseLabValues', () {
    test('value above a printed range is High', () {
      final values = parseLabValues('HbA1c 6.4 % (4.0 - 6.0)');
      expect(values, hasLength(1));
      final v = values.single;
      expect(v.name, 'HbA1c');
      expect(v.value, '6.4 %');
      expect(v.status, ValueStatus.error);
      expect(v.statusText, 'High');
      expect(v.explanation, contains('Average blood sugar'));
      expect(v.explanation, contains('Normal is 4 to 6.'));
    });

    test('value inside the range is Normal', () {
      final v = parseLabValues('Creatinine 0.9 mg/dL (0.6 - 1.2)').single;
      expect(v.name, 'Creatinine');
      expect(v.value, '0.9 mg/dL');
      expect(v.status, ValueStatus.ok);
      expect(v.statusText, 'Normal');
      expect(v.explanation, contains('kidneys'));
    });

    test(
      'reads Pakistani CBC result column after reference range and unit',
      () {
        const text = '''
Haemoglobin 11.5 - 16.0 g/dl ↓ 10.5
WBC (TLC) 4 - 11 x10^3 /uL ↑ 13.0
Total RBC 4.0 - 5.5 x10^6 /uL 4.03
HCT (PVC) 36 - 46 % ↓ 35.0
MCV 76 - 96 fL 86.8
MCH 27 - 32 % ↓ 26.8
MCHC 30 - 35 % 30.9
Platelets 150 - 450 x10^3 /uL 331
Neutrophils 40 - 75 % 65
Lymphocytes 20 - 45 % 31
Monocytes 02 - 10 % 02
Eosinophils 01 - 06 % 02
''';

        final values = parseLabValues(text);

        expect(values, hasLength(12));
        expect(values[0].name, 'Haemoglobin');
        expect(values[0].value, '10.5 g/dL');
        expect(values[0].statusText, 'Low');
        expect(values[1].value, '13 ×10³/µL');
        expect(values[1].statusText, 'High');
        expect(values[2].value, '4.03 ×10⁶/µL');
        expect(values[3].value, '35 %');
        expect(values[4].value, '86.8 fL');
        expect(values[5].value, '26.8 pg');
        expect(values[6].value, '30.9 g/dL');
        expect(values[5].unitCorrected, isTrue);
        expect(values[6].unitCorrected, isTrue);
        expect(values[7].value, '331 ×10³/µL');
        expect(values[0].unitCorrected, isTrue);
        expect(values[1].unitCorrected, isTrue);
        expect(values[8].value, '65 %');
        expect(values[9].value, '31 %');
        expect(values[10].value, '2 %');
        expect(values[11].value, '2 %');
      },
    );

    test(
      'uses the current CBC result before historical comparison columns',
      () {
        const String text = '''
Hemoglobin (HB) 13.0 - 17.0 g/dl 13.4 15.4 14.0
Total RBCs 4.50 - 5.50 10^6luL 4.58 5.08 4.92
Platelet Count 150.0 - 450.0 10^9/L 315 237 148
WBC Count (TLC) 4.0 - 11.0 x10^9/l 5.5 2.6 2.3
''';

        final List<ReportValue> values = parseLabValues(text);

        expect(values.map((value) => value.value), <String>[
          '13.4 g/dL',
          '4.58 ×10⁶/µL',
          '315 ×10³/µL',
          '5.5 ×10³/µL',
        ]);
      },
    );

    test(
      'parses flattened TML CBC rows without mistaking unit exponents for results',
      () {
        const String text = '''
Hemoglobin (HB) 13.0 - 17.0 gidl 13.4 15.4 14.0
Total RBCs 4.50 - 5.50 10*6luL. 4.58 5.08 4.92
Platelet Count 150.0 - 450.0 10°9/L 315 237 148
WBC Count (TLC) 40 - 11.0 x1049/1 5.5 2.6 2.3
''';

        final List<ReportValue> values = parseLabValues(text);

        expect(values.map((value) => value.value), <String>[
          '13.4 g/dL',
          '4.58 ×10⁶/µL',
          '315 ×10³/µL',
          '5.5 ×10³/µL',
        ]);
        expect(values.map((value) => value.statusText), <String>[
          'Normal',
          'Normal',
          'Normal',
          'Normal',
        ]);
        expect(values.last.rangeLabel, 'Range 4.0–11.0');
      },
    );

    test('keeps CBC results when OCR replaces superscript unit markers', () {
      const String text = '''
Hemoglobin (HB) 13.0 - 17.0 g/dl 15.4 14.0
Total RBCs 4.50 - 5.50 10%6IuL. 5.08 4.92
Platelet Count 150.0 - 450.0 10�9/L 237 148
WBC Count (TLC) 40 - 11.0 x10�9 2.6 23 3.3
''';

      final List<ReportValue> values = parseLabValues(text);

      expect(values.map((value) => value.value), <String>[
        '15.4 g/dL',
        '5.08 ×10⁶/µL',
        '237 ×10³/µL',
        '2.6 ×10³/µL',
      ]);
      expect(values.every((value) => value.unitCorrected), isTrue);
    });

    test(
      'fills recognized CBC units when the scan OCR drops the unit column',
      () {
        const String text = '''
Hemoglobin (HB) 13.0 - 17.0 15.4
Total RBCs 4.50 - 5.50 5.08
Platelet Count 150.0 - 450.0 237
WBC Count (TLC) 4.0 - 11.0 2.6
''';

        final List<ReportValue> values = parseLabValues(text);

        expect(values.map((value) => value.value), <String>[
          '15.4 g/dL',
          '5.08 ×10⁶/µL',
          '237 ×10³/µL',
          '2.6 ×10³/µL',
        ]);
        expect(values.every((value) => value.unitCorrected), isTrue);
      },
    );

    test('does not treat a range-first row without its result as a value', () {
      expect(parseLabValues('Haemoglobin 11.5 - 16.0 g/dl'), isEmpty);
    });

    test('UAN footer phone numbers are not shown as report lab values', () {
      final List<ReportValue> values = parseLabValues(
        'Platelet Count 150 - 450 10^9/L 315\n'
        'WBC Count (TLC) 4.0 - 11.0 x10^9/L 5.5\n'
        'UAN # 03-363-444-786 Cell: 0320-8851886',
      );

      expect(values.map((value) => value.name), <String>[
        'Platelet Count',
        'WBC Count (TLC)',
      ]);
      expect(
        values.any((value) => value.name.toLowerCase().contains('uan')),
        isFalse,
      );
    });

    test('lab contact footer formats are excluded before parsing numbers', () {
      for (final String footer in <String>[
        'U.A.N. No: 03-363-444-786',
        'U A N # 03-363-444-786',
        'Mob: 0320-8851886',
        'WhatsApp: 0320-8851886',
        'Contact Number: 0320-8851886',
      ]) {
        final values = parseLabValues(
          'Platelet Count 150 - 450 10^9/L 315\n$footer',
        );
        expect(values.map((value) => value.name), <String>['Platelet Count']);
        expect(values.single.value, '315 ×10³/µL');
      }
    });

    test('strips OCR arrow artifacts attached to range-first units', () {
      final values = parseLabValues(
        'Haemoglobin 11.5 - 16.0 g/dl1 10.5\n'
        'WBC 4 - 11 x10^3/uLt 13.0',
      );
      expect(values.map((value) => value.value), ['10.5 g/dL', '13 ×10³/µL']);
    });

    test('just past the limit is Slightly high / Slightly low', () {
      expect(
        parseLabValues('Glucose 104 mg/dL (70 - 100)').single.statusText,
        'Slightly high',
      );
      expect(
        parseLabValues('Hemoglobin 12.6 g/dL (13 - 17)').single.statusText,
        'Slightly low',
      );
    });

    test('far past the limit is critical with error status', () {
      final high = parseLabValues('TSH 7.2 mIU/L (0.4 - 4.0)').single;
      expect(high.status, ValueStatus.error);
      expect(high.statusText, 'Critical');
      final low = parseLabValues('Ferritin 4 ng/mL (12 - 150)').single;
      expect(low.status, ValueStatus.error);
      expect(low.statusText, 'Critical');
    });

    test('"< limit" ranges', () {
      final ok = parseLabValues('LDL cholesterol 92 mg/dL (< 100)').single;
      expect(ok.status, ValueStatus.ok);
      expect(ok.explanation, contains('Normal is under 100.'));
      final high = parseLabValues('LDL cholesterol 130 mg/dL (< 100)').single;
      expect(high.statusText, 'High');
    });

    test('"> limit" ranges', () {
      final ok = parseLabValues('HDL 52 mg/dL (> 40)').single;
      expect(ok.status, ValueStatus.ok);
      expect(ok.explanation, contains('Normal is over 40.'));
      final low = parseLabValues('HDL 32 mg/dL (> 40)').single;
      expect(low.status, ValueStatus.error);
      expect(low.statusText, 'Low');
    });

    test('a line without a unit or a range is skipped', () {
      expect(parseLabValues('Patient age 45'), isEmpty);
      expect(parseLabValues('Total 200'), isEmpty);
      expect(parseLabValues('Date 12/03/2026'), isEmpty);
    });

    test('a unit without a range gives a neutral "No range"', () {
      final v = parseLabValues('Platelets 250 x10^3/uL').single;
      expect(v.status, ValueStatus.neutral);
      expect(v.statusText, 'No range');
      expect(v.explanation, contains('No range was printed.'));
    });

    test('parses several lines in order, keeps names tidy', () {
      final values = parseLabValues(
        'Lab results\n'
        'HbA1c 6.4 % (4.0 - 6.0)\n'
        'Fasting glucose: 118 mg/dL (70 - 100)\n'
        '\n'
        'Creatinine 0.9 mg/dL 0.6 - 1.2\n'
        'Vitamin D 25 ng/mL (30 - 100)\n'
        'Reported by Dr. Ahmed\n',
      );
      expect(values.map((v) => v.name), <String>[
        'HbA1c',
        'Fasting glucose',
        'Creatinine',
        'Vitamin D',
      ]);
      expect(values[1].statusText, 'High');
      expect(values[3].statusText, 'Low');
    });

    test('explanations match whole words, not fragments', () {
      // "HBsAg" must not borrow the haemoglobin sentence via "hb".
      final v = parseLabValues('HBsAg 0.3 IU/mL (< 1.0)').single;
      expect(v.explanation, startsWith('Compare with the range'));
    });

    test('returns at most 12 values', () {
      final text = List<String>.generate(
        20,
        (i) => 'Marker$i ${i + 1} mg/dL (0 - 100)',
      ).join('\n');
      expect(parseLabValues(text), hasLength(12));
    });
  });

  group('guessReportTitle', () {
    test('lipids win', () {
      expect(guessReportTitle('Total cholesterol 168 mg/dL'), 'Lipid profile');
    });

    test('thyroid', () {
      expect(guessReportTitle('TSH 2.1 mIU/L'), 'Thyroid test');
    });

    test('liver needs whole words, not "total" or "fasting"', () {
      expect(guessReportTitle('ALT 30 U/L\nAST 28 U/L'), 'Liver function test');
      expect(
        guessReportTitle('Fasting glucose 118 mg/dL\nTotal protein 7 g/dL'),
        'Blood sugar test',
      );
    });

    test('sugar before blood count so glycated hemoglobin is a sugar test', () {
      expect(
        guessReportTitle('Glycated hemoglobin (HbA1c) 6.4 %'),
        'Blood sugar test',
      );
      expect(guessReportTitle('Hemoglobin 13.5 g/dL'), 'Blood test');
    });

    test('falls back to Lab report', () {
      expect(guessReportTitle('Nothing recognisable here'), 'Lab report');
    });
  });

  group('leadSentences', () {
    test('takes the first two sentences and preserves report list layout', () {
      expect(
        leadSentences('One is here.\nTwo   is here! Three is here.'),
        'One is here.\nTwo is here!',
      );
    });

    test('keeps structured lab summary rows on separate lines', () {
      const String summary =
          'Readable values from the scan:\n'
          '- Ferritin - 53.0 ng/mL\n'
          '\n'
          'Check each entry against the original; this is not a diagnosis.';
      expect(leadSentences(summary), summary);
    });

    test('returns everything when there are fewer sentences', () {
      expect(leadSentences('Only one.'), 'Only one.');
      expect(leadSentences('No terminator at all'), 'No terminator at all');
    });

    test('does not split on decimals', () {
      expect(
        leadSentences('Your HbA1c is 6.4 %. Fine otherwise. Extra.'),
        'Your HbA1c is 6.4 %. Fine otherwise.',
      );
    });

    test('empty in, empty out', () {
      expect(leadSentences('   '), '');
    });
  });
}
