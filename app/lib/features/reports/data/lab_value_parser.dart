/// Turns OCR text into [ReportValue]s so a real report can render the same
/// per-value cards as the mockup.
///
/// Deliberately conservative: a line only counts when it has a name, a
/// number, and either a unit or a printed reference range. Numbers are
/// never changed; the status comes purely from comparing the value with the
/// range printed on the report.
library;

import 'report_models.dart';

final RegExp _linePattern = RegExp(
  r'^\s*(?<name>[A-Za-z][A-Za-z0-9 ()/%.\-]{1,40}?)\s*[:\-]?\s+'
  r'(?<value>\d+(?:\.\d+)?)\s*'
  r'(?<unit>%|mg/d[lL]|g/d[lL]|mmol/[lL]|[mµu]?IU/m?[lL]|U/[lL]|fL|pg|'
  r'ng/m[lL]|pg/m[lL]|mm/hr|x?10\^?\d+\s*/?\s*[a-zA-Zµ]*|/cumm|/[uµ][lL]|'
  r'million/cumm|cells/cumm|mEq/[lL]|µmol/[lL]|umol/[lL])?\s*'
  r'(?<range>\(?\s*(?<low>\d+(?:\.\d+)?)\s*(?:-|–|to)\s*(?<high>\d+(?:\.\d+)?)\s*\)?'
  r'|\(?\s*<\s*(?<lt>\d+(?:\.\d+)?)\s*\)?|\(?\s*>\s*(?<gt>\d+(?:\.\d+)?)\s*\)?)?',
);

// Several Pakistani CBC layouts print the reference interval and unit before
// the rightmost RESULT column. Keep this separate from the usual
// result → unit → range form so range bounds can never be mistaken for values.
final RegExp _rangeFirstPattern = RegExp(
  r'^\s*(?<name>[A-Za-z][A-Za-z ()/%\.\-]{1,40}?)\s+'
  r'(?<low>\d+(?:\.\d+)?)\s*(?:-|–|to)\s*'
  r'(?<high>\d+(?:\.\d+)?)(?<tail>.*)$',
  caseSensitive: false,
);
final RegExp _firstResultPattern = RegExp(
  r'(?<![A-Za-z0-9.])(?<value>\d+(?:\.\d+)?)(?![A-Za-z0-9.])',
);
final RegExp _rangeFirstUnitPattern = RegExp(
  r'%|mg/d[lL]|g/d[lL]|g[i1]d[l1]|mmol/[lL]|[mµu]?IU/m?[lL]|U/[lL]|fL|pg|'
  r'ng/m[lL]|pg/m[lL]|mm/hr|x?10(?:\^|\*|%|°|º|⁰|¹|²|³|⁴|⁵|⁶|⁷|⁸|⁹|�)?\s*\d+\s*/?\s*[a-zA-Zµ1Il]*|/cumm|/[uµ][lL]|'
  r'million/cumm|cells/cumm|mEq/[lL]|µmol/[lL]|umol/[lL]',
  caseSensitive: false,
);
// Different labs label footer contacts as UAN, U.A.N., Cell, Mob, WhatsApp,
// etc. Exclude the whole labelled row before trying to interpret its phone
// digits as a result or a range-first CBC row.
final RegExp _contactFooterPattern = RegExp(
  r'\bu[\s._-]*a[\s._-]*n\b|'
  r'\b(?:mobile|mob|phone|tel|telephone|fax|whats?app|helpline|hotline)\b|'
  r'\bcell\s*[:#]\s*\+?\d|'
  r'\bcall\s*center\b|\bcontact\s*(?:no|number)\b',
  caseSensitive: false,
);

/// Plain-language one-liners for common markers. Anything else gets a
/// neutral sentence so we never invent medicine.
const Map<String, String> _explanations = <String, String>{
  'hba1c': 'Average blood sugar over 3 months.',
  'glucose': 'Sugar in your blood. Fasting normal is under 100.',
  'fasting glucose': 'Sugar after fasting. Normal is under 100.',
  'creatinine': 'Shows how well your kidneys filter.',
  'urea': 'A waste product your kidneys clear.',
  'ldl': 'The “bad” cholesterol. Lower is better.',
  'ldl cholesterol': 'The “bad” cholesterol. Lower is better.',
  'hdl': 'The “good” cholesterol. Higher is better.',
  'hdl cholesterol': 'The “good” cholesterol. Higher is better.',
  'cholesterol': 'All cholesterol added together. Under 200 is good.',
  'total cholesterol': 'All cholesterol added together. Under 200 is good.',
  'triglycerides': 'Fat in your blood. Rises with sugar and fried food.',
  'hemoglobin': 'Carries oxygen. Low can mean anaemia.',
  'haemoglobin': 'Carries oxygen. Low can mean anaemia.',
  'hb': 'Carries oxygen. Low can mean anaemia.',
  'wbc': 'White cells fight infection.',
  'tlc': 'White cells fight infection.',
  'platelets': 'Helps your blood clot.',
  'platelet count': 'Helps your blood clot.',
  'tsh': 'Thyroid signal. High usually means an underactive thyroid.',
  'alt': 'A liver enzyme. High can mean liver strain.',
  'sgpt': 'A liver enzyme. High can mean liver strain.',
  'ast': 'A liver enzyme. High can mean liver or muscle strain.',
  'sgot': 'A liver enzyme. High can mean liver or muscle strain.',
  'vitamin d': 'Needed for bones. Low is common and treatable.',
  'ferritin': 'Stored iron. Low means iron stores are running out.',
  'esr': 'Rises with inflammation anywhere in the body.',
  'uric acid': 'High can cause gout.',
};

const int _maxValues = 12;

/// Parses [text] line by line. Returns at most 12 values, in order.
List<ReportValue> parseLabValues(String text) {
  final List<ReportValue> out = <ReportValue>[];
  for (final String rawLine in text.split(RegExp(r'\r?\n'))) {
    final String line = rawLine.trim();
    if (line.isEmpty) continue;
    // Pakistani lab reports often include a UAN phone number in the footer.
    // It can resemble a range-first lab value (for example 03-363-444-786),
    // so exclude the labelled contact row before either numeric parser runs.
    if (_contactFooterPattern.hasMatch(line)) {
      continue;
    }

    final RegExpMatch? rangeFirst = _rangeFirstPattern.firstMatch(line);
    if (rangeFirst != null) {
      final String tail = rangeFirst.namedGroup('tail') ?? '';
      final RegExpMatch? unitMatch = _rangeFirstUnitPattern.firstMatch(tail);
      final String? rawUnit = unitMatch?.group(0);
      String resultText = unitMatch == null
          ? tail
          : tail.substring(unitMatch.end);
      if (unitMatch != null) {
        final String compactUnit = rawUnit!.toLowerCase().replaceAll(
          RegExp(r'\s+'),
          '',
        );
        // OCR occasionally glues an arrow artifact ("1" or "t") onto a
        // unit. Strip only an artifact immediately touching the unit, never
        // a separated numeric result.
        if (compactUnit.endsWith('/dl') && resultText.startsWith('1 ')) {
          resultText = resultText.substring(1);
        } else if (compactUnit.endsWith('/ul') && resultText.startsWith('t ')) {
          resultText = resultText.substring(1);
        }
      }
      final RegExpMatch? firstResult = _firstResultPattern.firstMatch(
        resultText,
      );
      if (firstResult != null) {
        final double value = double.parse(firstResult.namedGroup('value')!);
        double low = double.parse(rangeFirst.namedGroup('low')!);
        final double high = double.parse(rangeFirst.namedGroup('high')!);
        final String name = _cleanName(rangeFirst.namedGroup('name')!);
        String rawLow = rangeFirst.namedGroup('low')!;
        // Some CBC scans lose the decimal in the printed WBC lower limit
        // (4.0 becomes 40). Correct only this recognized inverted interval.
        if (_isWbcName(name) && low == 40 && high == 11) {
          low = 4;
          rawLow = '4.0';
        }
        final String? unit = _cleanOcrUnit(rawUnit, name);
        final (ValueStatus status, String statusText) = _judge(
          value,
          low: low,
          high: high,
        );
        out.add(
          ReportValue(
            name: name,
            value: unit == null ? _fmt(value) : '${_fmt(value)} $unit',
            status: status,
            statusText: statusText,
            explanation: _explain(name, status, low: low, high: high),
            rangeLabel: 'Range $rawLow–${rangeFirst.namedGroup('high')}',
            unitCorrected: _unitWasCorrected(rawUnit, unit),
          ),
        );
        if (out.length >= _maxValues) break;
        continue;
      }
      // A range-first row with no trailing result is not a patient value.
      continue;
    }

    final RegExpMatch? m = _linePattern.firstMatch(line);
    if (m == null) continue;
    final String? rawUnit = m.namedGroup('unit');
    final String? range = m.namedGroup('range');
    if (rawUnit == null && range == null) continue;

    final String name = _cleanName(m.namedGroup('name')!);
    final String? unit = _cleanOcrUnit(rawUnit, name);
    if (name.length < 2) continue;
    final double value = double.parse(m.namedGroup('value')!);

    final double? low = _num(m.namedGroup('low'));
    final double? high = _num(m.namedGroup('high')) ?? _num(m.namedGroup('lt'));
    final double? gt = _num(m.namedGroup('gt'));

    final (ValueStatus status, String statusText) = _judge(
      value,
      low: low,
      high: high,
      greaterThan: gt,
    );

    out.add(
      ReportValue(
        name: name,
        value: unit == null ? _fmt(value) : '${_fmt(value)} $unit',
        status: status,
        statusText: statusText,
        explanation: _explain(name, status, low: low, high: high, gt: gt),
        rangeLabel: _rangeLabel(m, low, high, gt),
        unitCorrected: _unitWasCorrected(rawUnit, unit),
      ),
    );
    if (out.length >= _maxValues) break;
  }
  return out;
}

double? _num(String? s) => s == null ? null : double.tryParse(s);

String? _rangeLabel(RegExpMatch match, double? low, double? high, double? gt) {
  if (low != null && high != null) {
    return 'Range ${match.namedGroup('low')}–${match.namedGroup('high')}';
  }
  if (match.namedGroup('lt') case final String value) {
    return 'Range under $value';
  }
  if (gt != null) return 'Range over ${match.namedGroup('gt')}';
  return null;
}

String? _cleanOcrUnit(String? unit, String marker) {
  final String key = marker.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  final String? defaultUnit = switch (key) {
    'hemoglobin' ||
    'hemoglobinhb' ||
    'haemoglobin' ||
    'haemoglobinhb' ||
    'hb' => 'g/dL',
    'rbc' || 'totalrbc' || 'totalrbcs' => '×10⁶/µL',
    'wbc' ||
    'wbctlc' ||
    'wbccounttlc' ||
    'tlc' ||
    'platelets' ||
    'plateletcount' => '×10³/µL',
    _ => null,
  };
  if (unit == null || unit.trim().isEmpty) return defaultUnit;
  String cleaned = unit;
  if (RegExp(r'^x?10%\d', caseSensitive: false).hasMatch(cleaned)) {
    cleaned = cleaned.replaceFirst('%', '^');
  }
  cleaned = cleaned.replaceAll('IuL', 'luL');
  cleaned = cleaned.replaceAll(RegExp(r'/1$'), '/l');
  if (cleaned.toLowerCase().endsWith('/dl1') ||
      cleaned.toLowerCase().endsWith('/ult')) {
    cleaned = cleaned.substring(0, cleaned.length - 1);
  }
  final String compact = cleaned
      .toLowerCase()
      .replaceAll('μ', 'µ')
      .replaceAll(RegExp(r'[°º�]'), '^')
      .replaceAll(' ', '');
  if (RegExp(r'^g[i1]d[l1]$').hasMatch(compact)) return 'g/dL';
  if (RegExp(r'^x?1049/[1l]$').hasMatch(compact) &&
      (key == 'wbc' ||
          key == 'wbctlc' ||
          key == 'wbccounttlc' ||
          key == 'tlc' ||
          key == 'platelets' ||
          key == 'plateletcount')) {
    return '×10³/µL';
  }
  if ((key == 'wbc' ||
          key == 'wbctlc' ||
          key == 'wbccounttlc' ||
          key == 'tlc' ||
          key == 'platelets' ||
          key == 'plateletcount') &&
      (RegExp(r'^x?10(?:\^|\*)?3/(?:u|µ)l$').hasMatch(compact) ||
          RegExp(r'^x?10(?:\^|\*)?9/l$').hasMatch(compact) ||
          RegExp(r'^x?10(?:\^|\*)?9$').hasMatch(compact))) {
    return '×10³/µL';
  }
  if ((key == 'rbc' || key == 'totalrbc' || key == 'totalrbcs') &&
      (RegExp(r'^x?10(?:\^|\*)?6/(?:u|µ)l$').hasMatch(compact) ||
          RegExp(r'^10(?:\^|\*)?6l?u?l$').hasMatch(compact) ||
          RegExp(r'^x?10(?:\^|\*)?12/l$').hasMatch(compact))) {
    return '×10⁶/µL';
  }
  if (defaultUnit != null && cleaned.contains('�')) {
    return defaultUnit;
  }
  if (key == 'mch' && cleaned == '%') return 'pg';
  if (key == 'mchc' && cleaned == '%') return 'g/dL';
  if (cleaned.toLowerCase() == 'g/dl') return 'g/dL';
  if (cleaned.toLowerCase() == 'mg/dl') return 'mg/dL';
  if (cleaned.toLowerCase() == 'fl') return 'fL';
  return cleaned;
}

bool _isWbcName(String name) => RegExp(
  r'\b(?:wbc|tlc)\b|white\s+blood\s+cells?',
  caseSensitive: false,
).hasMatch(name);

bool _unitWasCorrected(String? original, String? canonical) =>
    canonical != null && (original == null || original != canonical);

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

String _cleanName(String raw) {
  String n = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  n = n.replaceAll(RegExp(r'[:\-]+$'), '').trim();
  if (n.isEmpty) return n;
  // Keep acronyms, sentence-case the rest.
  final bool acronym = n.length <= 5 && n.toUpperCase() == n;
  if (acronym) return n;
  return n[0].toUpperCase() + n.substring(1);
}

/// "Slightly" covers the first 5 % past a limit (6.4 against 6.0 is already
/// "High", as on the mockup); 50 % past it is "Very".
const double _slightly = 0.05;
const double _far = 0.5;

(ValueStatus, String) _judge(
  double value, {
  double? low,
  double? high,
  double? greaterThan,
}) {
  if (greaterThan != null) {
    if (value >= greaterThan) return (ValueStatus.ok, 'Normal');
    return _below(value, greaterThan);
  }
  if (high != null && value > high) return _above(value, high);
  if (low != null && value < low) return _below(value, low);
  if (low == null && high == null) return (ValueStatus.neutral, 'No range');
  return (ValueStatus.ok, 'Normal');
}

(ValueStatus, String) _above(double value, double high) {
  if (value > high * (1 + _far)) return (ValueStatus.error, 'Critical');
  if (value <= high * (1 + _slightly)) {
    return (ValueStatus.warn, 'Slightly high');
  }
  return (ValueStatus.error, 'High');
}

(ValueStatus, String) _below(double value, double low) {
  if (value < low * (1 - _far)) return (ValueStatus.error, 'Critical');
  if (value >= low * (1 - _slightly)) return (ValueStatus.warn, 'Slightly low');
  return (ValueStatus.error, 'Low');
}

/// Looks a marker up by its whole name, then by any whole word in it, so
/// "HBsAg" never borrows the haemoglobin sentence via a stray "hb".
String? _lookupExplanation(String key) {
  final String? direct = _explanations[key];
  if (direct != null) return direct;
  final List<String> words = key.split(' ');
  for (final MapEntry<String, String> e in _explanations.entries) {
    final List<String> parts = e.key.split(' ');
    for (int i = 0; i + parts.length <= words.length; i++) {
      bool same = true;
      for (int j = 0; j < parts.length; j++) {
        if (words[i + j] != parts[j]) {
          same = false;
          break;
        }
      }
      if (same) return e.value;
    }
  }
  return null;
}

String _explain(
  String name,
  ValueStatus status, {
  double? low,
  double? high,
  double? gt,
}) {
  final String key = name
      .toLowerCase()
      .replaceAll(RegExp(r'\s*\(.*\)'), '')
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final String base =
      _lookupExplanation(key) ??
      'Compare with the range printed on your report.';
  if (status == ValueStatus.neutral) return '$base No range was printed.';
  if (low != null && high != null) {
    return '$base Normal is ${_fmt(low)} to ${_fmt(high)}.';
  }
  if (high != null) return '$base Normal is under ${_fmt(high)}.';
  if (gt != null) return '$base Normal is over ${_fmt(gt)}.';
  return base;
}

/// A short title for a report, guessed from the markers it contains.
///
/// Short marker names are matched as whole words: "alt" must not fire on
/// "total" or "health", and "ast" must not fire on "fasting".
String guessReportTitle(String text) {
  final String t = text.toLowerCase();
  bool word(String w) => RegExp('\\b$w\\b').hasMatch(t);

  if (t.contains('cholesterol') || t.contains('triglycerid')) {
    return 'Lipid profile';
  }
  if (word('tsh') || t.contains('thyroid')) return 'Thyroid test';
  if (t.contains('urine')) return 'Urine test';
  if (word('sgpt') || word('sgot') || (word('alt') && word('ast'))) {
    return 'Liver function test';
  }
  if (t.contains('glucose') || word('hba1c')) return 'Blood sugar test';
  if (t.contains('hemoglobin') ||
      t.contains('haemoglobin') ||
      t.contains('platelet')) {
    return 'Blood test';
  }
  return 'Lab report';
}

/// First one or two sentences of a plain-language text, for the summary
/// card. The full text stays available below it.
String leadSentences(String text, {int count = 2}) {
  final String formatted = text
      .split(RegExp(r'\r?\n'))
      .map((String line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .join('\n')
      .trim();
  if (formatted.isEmpty) return formatted;
  final Iterable<RegExpMatch> ends = RegExp(
    r'[.!?](\s|$)',
  ).allMatches(formatted);
  int taken = 0;
  for (final RegExpMatch m in ends) {
    taken++;
    if (taken == count) return formatted.substring(0, m.end).trim();
  }
  return formatted;
}
