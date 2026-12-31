/// Exact land area converter supporting Nepal Hilly (Ropani-Aana-Paisa-Dam),
/// Nepal Terai (Bigha-Kattha-Dhur), Metric (m², ha, km², cm², mm²), and
/// Imperial (sq. ft., sq. yd., sq. in., acre, sq. mi.) units.
///
/// All conversions route through canonical square meters (m²) using exact
/// NIST / Nepal Department of Survey definitions (1 ft = 0.3048 m).
library;

enum LandAreaGroup {
  nepalHilly('Nepal Hilly (R–A–P–D)'),
  nepalTerai('Nepal Terai (B–K–D)'),
  metric('Metric'),
  imperial('Imperial / US');

  const LandAreaGroup(this.label);
  final String label;
}

enum LandAreaUnit {
  // Nepal Hilly system (1 Ropani = 5476 ft² = 16 Aana = 64 Paisa = 256 Dam)
  ropani('Ropani', 'Ropani', LandAreaGroup.nepalHilly, 5476.0 * _m2PerFt2),
  aana('Aana', 'Aana', LandAreaGroup.nepalHilly, 342.25 * _m2PerFt2),
  paisa('Paisa', 'Paisa', LandAreaGroup.nepalHilly, 85.5625 * _m2PerFt2),
  dam('Dam', 'Dam', LandAreaGroup.nepalHilly, 21.390625 * _m2PerFt2),

  // Nepal Terai system (1 Bigha = 72900 ft² = 20 Kattha = 400 Dhur)
  bigha('Bigha', 'Bigha', LandAreaGroup.nepalTerai, 72900.0 * _m2PerFt2),
  kattha('Kattha', 'Kattha', LandAreaGroup.nepalTerai, 3645.0 * _m2PerFt2),
  dhur('Dhur', 'Dhur', LandAreaGroup.nepalTerai, 182.25 * _m2PerFt2),

  // Metric
  sqMeter('Square Meter', 'm²', LandAreaGroup.metric, 1.0),
  hectare('Hectare', 'ha', LandAreaGroup.metric, 10000.0),
  sqKm('Square Kilometer', 'km²', LandAreaGroup.metric, 1000000.0),
  sqCm('Square Centimeter', 'cm²', LandAreaGroup.metric, 1e-4),
  sqMm('Square Millimeter', 'mm²', LandAreaGroup.metric, 1e-6),

  // Imperial
  sqFoot('Square Foot', 'ft²', LandAreaGroup.imperial, _m2PerFt2),
  sqYard('Square Yard', 'yd²', LandAreaGroup.imperial, _m2PerYd2),
  sqInch('Square Inch', 'in²', LandAreaGroup.imperial, _m2PerIn2),
  acre('Acre', 'ac', LandAreaGroup.imperial, 43560.0 * _m2PerFt2),
  sqMile('Square Mile', 'mi²', LandAreaGroup.imperial, 27878400.0 * _m2PerFt2);

  const LandAreaUnit(this.label, this.symbol, this.group, this.toSqMeters);

  final String label;
  final String symbol;
  final LandAreaGroup group;
  final double toSqMeters;

  static const double _m2PerFt2 = 0.3048 * 0.3048; // 0.09290304 exact
  static const double _m2PerYd2 = 0.9144 * 0.9144; // 0.83612736 exact
  static const double _m2PerIn2 = 0.0254 * 0.0254; // 0.00064516 exact

  double convertToSqMeters(double value) => value * toSqMeters;
  double fromSqMeters(double sqMeters) => sqMeters / toSqMeters;
}

class RapdBreakdown {
  const RapdBreakdown({
    required this.ropani,
    required this.aana,
    required this.paisa,
    required this.dam,
  });

  final int ropani;
  final int aana;
  final int paisa;
  final double dam;

  String formatted() {
    final damStr = dam < 1e-6
        ? '0'
        : (dam - dam.round()).abs() < 1e-4
            ? '${dam.round()}'
            : dam.toStringAsFixed(2);
    return '$ropani-$aana-$paisa-$damStr';
  }

  String verbose() =>
      '$ropani Ropani, $aana Aana, $paisa Paisa, ${dam.toStringAsFixed(2)} Dam';
}

class BkdBreakdown {
  const BkdBreakdown({
    required this.bigha,
    required this.kattha,
    required this.dhur,
  });

  final int bigha;
  final int kattha;
  final double dhur;

  String formatted() {
    final dhurStr = dhur < 1e-6
        ? '0'
        : (dhur - dhur.round()).abs() < 1e-4
            ? '${dhur.round()}'
            : dhur.toStringAsFixed(2);
    return '$bigha-$kattha-$dhurStr';
  }

  String verbose() =>
      '$bigha Bigha, $kattha Kattha, ${dhur.toStringAsFixed(2)} Dhur';
}

class LandAreaConverter {
  const LandAreaConverter._();

  static double fromRapd({
    double ropani = 0,
    double aana = 0,
    double paisa = 0,
    double dam = 0,
  }) =>
      LandAreaUnit.ropani.convertToSqMeters(ropani) +
      LandAreaUnit.aana.convertToSqMeters(aana) +
      LandAreaUnit.paisa.convertToSqMeters(paisa) +
      LandAreaUnit.dam.convertToSqMeters(dam);

  static double fromBkd({
    double bigha = 0,
    double kattha = 0,
    double dhur = 0,
  }) =>
      LandAreaUnit.bigha.convertToSqMeters(bigha) +
      LandAreaUnit.kattha.convertToSqMeters(kattha) +
      LandAreaUnit.dhur.convertToSqMeters(dhur);

  static RapdBreakdown toRapd(double sqMeters) {
    final totalDam = (sqMeters.abs() / LandAreaUnit.dam.toSqMeters);
    var rem = totalDam;
    final ropani = (rem / 256.0 + 1e-9).floor();
    rem = (rem - ropani * 256.0).clamp(0.0, double.infinity);
    final aana = (rem / 16.0 + 1e-9).floor();
    rem = (rem - aana * 16.0).clamp(0.0, double.infinity);
    final paisa = (rem / 4.0 + 1e-9).floor();
    rem = (rem - paisa * 4.0).clamp(0.0, double.infinity);
    final dam = rem < 1e-6 ? 0.0 : rem;
    return RapdBreakdown(ropani: ropani, aana: aana, paisa: paisa, dam: dam);
  }

  static BkdBreakdown toBkd(double sqMeters) {
    final totalDhur = (sqMeters.abs() / LandAreaUnit.dhur.toSqMeters);
    var rem = totalDhur;
    final bigha = (rem / 400.0 + 1e-9).floor();
    rem = (rem - bigha * 400.0).clamp(0.0, double.infinity);
    final kattha = (rem / 20.0 + 1e-9).floor();
    rem = (rem - kattha * 20.0).clamp(0.0, double.infinity);
    final dhur = rem < 1e-6 ? 0.0 : rem;
    return BkdBreakdown(bigha: bigha, kattha: kattha, dhur: dhur);
  }

  static String formatArea(double value) {
    if (value == 0 || value.abs() < 1e-12) return '0';
    final absVal = value.abs();
    if (absVal >= 1e9 || absVal < 1e-4) {
      return value.toStringAsExponential(4);
    }
    if (absVal >= 1000) return value.toStringAsFixed(2);
    if (absVal >= 1) return value.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
    return value.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static String formatCurrency(double amount) {
    final rounded = amount.toStringAsFixed(2);
    final parts = rounded.split('.');
    final whole = parts[0];
    final buf = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      final pos = whole.length - i;
      buf.write(whole[i]);
      if (pos > 1 && pos % 3 == 1) buf.write(',');
    }
    return parts[1] == '00' ? buf.toString() : '$buf.${parts[1]}';
  }
}
