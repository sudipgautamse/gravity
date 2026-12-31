/// Unit system conversion utilities.
///
/// Internally StructLab stores every physical quantity in canonical SI base
/// units (N, m, Pa, m², m⁴, rad, N·m, N/m). Switching between SI Metric and
/// US Customary never mutates the underlying model, so there is zero rounding
/// drift across repeated toggles.
library;

enum UnitSystem {
  si('SI Metric', 'kN, m, MPa'),
  us('US Customary', 'kip, ft, ksi');

  const UnitSystem(this.label, this.summary);
  final String label;
  final String summary;
}

class UnitConverter {
  const UnitConverter(this.system);
  final UnitSystem system;

  // Exact NIST conversion constants to SI base units.
  static const double _mPerFt = 0.3048;
  static const double _mPerIn = 0.0254;
  static const double _nPerKip = 4448.2216152605;
  static const double _paPerKsi = 6.894757293168361e6;
  static const double _m2PerIn2 = _mPerIn * _mPerIn;
  static const double _m4PerIn4 = _mPerIn * _mPerIn * _mPerIn * _mPerIn;
  static const double _nmPerKipFt = _nPerKip * _mPerFt;
  static const double _nPerMPerKipPerFt = _nPerKip / _mPerFt;

  bool get isSI => system == UnitSystem.si;

  // Unit labels
  String get lengthUnit => isSI ? 'm' : 'ft';
  String get displacementUnit => isSI ? 'mm' : 'in';
  String get forceUnit => isSI ? 'kN' : 'kip';
  String get momentUnit => isSI ? 'kN·m' : 'kip·ft';
  String get distributedLoadUnit => isSI ? 'kN/m' : 'kip/ft';
  String get modulusUnit => isSI ? 'GPa' : 'ksi';
  String get areaUnit => isSI ? 'cm²' : 'in²';
  String get inertiaUnit => isSI ? 'cm⁴' : 'in⁴';
  String get stiffnessAxialUnit => isSI ? 'kN/m' : 'kip/ft';
  String get stiffnessFlexUnit => isSI ? 'kN·m' : 'kip·ft';
  String get rotationUnit => 'rad';

  // SI base -> display value
  double lengthFromSI(double m) => isSI ? m : m / _mPerFt;
  double displacementFromSI(double m) => isSI ? m * 1e3 : m / _mPerIn;
  double forceFromSI(double n) => isSI ? n / 1e3 : n / _nPerKip;
  double momentFromSI(double nm) => isSI ? nm / 1e3 : nm / _nmPerKipFt;
  double distributedLoadFromSI(double npm) =>
      isSI ? npm / 1e3 : npm / _nPerMPerKipPerFt;
  double modulusFromSI(double pa) => isSI ? pa / 1e9 : pa / _paPerKsi;
  double areaFromSI(double m2) => isSI ? m2 * 1e4 : m2 / _m2PerIn2;
  double inertiaFromSI(double m4) => isSI ? m4 * 1e8 : m4 / _m4PerIn4;

  // Display value -> SI base
  double lengthToSI(double v) => isSI ? v : v * _mPerFt;
  double displacementToSI(double v) => isSI ? v / 1e3 : v * _mPerIn;
  double forceToSI(double v) => isSI ? v * 1e3 : v * _nPerKip;
  double momentToSI(double v) => isSI ? v * 1e3 : v * _nmPerKipFt;
  double distributedLoadToSI(double v) =>
      isSI ? v * 1e3 : v * _nPerMPerKipPerFt;
  double modulusToSI(double v) => isSI ? v * 1e9 : v * _paPerKsi;
  double areaToSI(double v) => isSI ? v / 1e4 : v * _m2PerIn2;
  double inertiaToSI(double v) => isSI ? v / 1e8 : v * _m4PerIn4;

  // Formatted strings with crisp zero-cleaning
  String formatNum(double value, {int decimals = 2}) {
    final absVal = value.abs();
    final threshold = 0.5e-10;
    final clean = absVal < threshold ? 0.0 : value;
    final fixed = clean.toStringAsFixed(decimals);
    if (fixed == '-0.${'0' * decimals}' || fixed == '-0') {
      return fixed.substring(1);
    }
    return fixed;
  }

  String formatCompact(double value, {int sig = 4}) {
    if (value == 0 || value.abs() < 1e-12) return '0';
    final absVal = value.abs();
    if (absVal >= 1e5 || (absVal < 1e-3 && absVal > 0)) {
      return value.toStringAsExponential(sig - 1);
    }
    if (absVal >= 100) return formatNum(value, decimals: 1);
    if (absVal >= 10) return formatNum(value, decimals: 2);
    return formatNum(value, decimals: 3);
  }

  String formatLength(double m, {int decimals = 2}) =>
      '${formatNum(lengthFromSI(m), decimals: decimals)} $lengthUnit';

  String formatDisplacement(double m, {int decimals = 3}) =>
      '${formatNum(displacementFromSI(m), decimals: decimals)} $displacementUnit';

  String formatForce(double n, {int decimals = 2}) =>
      '${formatNum(forceFromSI(n), decimals: decimals)} $forceUnit';

  String formatMoment(double nm, {int decimals = 2}) =>
      '${formatNum(momentFromSI(nm), decimals: decimals)} $momentUnit';

  String formatDistributedLoad(double npm, {int decimals = 2}) =>
      '${formatNum(distributedLoadFromSI(npm), decimals: decimals)} $distributedLoadUnit';

  String formatModulus(double pa, {int decimals = 1}) =>
      '${formatNum(modulusFromSI(pa), decimals: decimals)} $modulusUnit';

  String formatArea(double m2, {int decimals = 2}) =>
      '${formatNum(areaFromSI(m2), decimals: decimals)} $areaUnit';

  String formatInertia(double m4, {int decimals = 1}) =>
      '${formatNum(inertiaFromSI(m4), decimals: decimals)} $inertiaUnit';

  String formatRotation(double rad, {int decimals = 4}) {
    final clean = rad.abs() < 1e-10 ? 0.0 : rad;
    return '${clean.toStringAsFixed(decimals)} rad';
  }
}
