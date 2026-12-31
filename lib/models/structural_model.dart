/// Core structural modeling entities stored in canonical SI base units
/// (N, m, Pa, m², m⁴, N·m, N/m).
library;

import 'dart:math' as math;

enum AnalysisMode {
  frame('2D Frame', 'Rigid joints · Axial, Shear & Moment (3 DOF/node)'),
  truss('2D Truss', 'Pinned joints · Axial only (2 DOF/node)');

  const AnalysisMode(this.label, this.subtitle);
  final String label;
  final String subtitle;

  int get dofsPerNode => this == AnalysisMode.frame ? 3 : 2;
}

enum SupportType {
  none('Free', false, false, false),
  pinned('Pinned', true, true, false),
  rollerX('Roller (H)', false, true, false), // free in X, restrained in Y
  rollerY('Roller (V)', true, false, false), // restrained in X, free in Y
  fixed('Fixed', true, true, true);

  const SupportType(
    this.label,
    this.restrainX,
    this.restrainY,
    this.restrainRz,
  );

  final String label;
  final bool restrainX;
  final bool restrainY;
  final bool restrainRz;

  bool isRestrainedFor(AnalysisMode mode) =>
      restrainX || restrainY || (mode == AnalysisMode.frame && restrainRz);
}

class StructuralNode {
  const StructuralNode({
    required this.id,
    required this.x,
    required this.y,
    this.support = SupportType.none,
    this.fx = 0.0,
    this.fy = 0.0,
    this.mz = 0.0,
  });

  final int id;
  final double x; // m
  final double y; // m
  final SupportType support;
  final double fx; // N (+ right)
  final double fy; // N (+ up)
  final double mz; // N·m (+ CCW)

  bool get hasLoad => fx.abs() > 1e-9 || fy.abs() > 1e-9 || mz.abs() > 1e-9;

  StructuralNode copyWith({
    int? id,
    double? x,
    double? y,
    SupportType? support,
    double? fx,
    double? fy,
    double? mz,
  }) {
    return StructuralNode(
      id: id ?? this.id,
      x: x ?? this.x,
      y: y ?? this.y,
      support: support ?? this.support,
      fx: fx ?? this.fx,
      fy: fy ?? this.fy,
      mz: mz ?? this.mz,
    );
  }
}

enum DistributedLoadKind {
  udl('UDL'),
  linearUvl('UVL Linear'),
  parabolicUvl('UVL 2nd°');

  const DistributedLoadKind(this.label);
  final String label;
}

/// Distributed load acting along the full length `[0, L]` of a frame member,
/// expressed in the member's **local** axes (`+x'` along member, `+y'` 90° CCW):
/// - `wx`: uniform axial intensity along `+x'`, N/m
/// - `kind == udl`: constant transverse load `wy`, N/m
/// - `kind == linearUvl`: linear variation from `wy` at `x=0` to `wyEnd` at `x=L`, N/m
/// - `kind == parabolicUvl`: 2nd-degree function `w(x) = quadA·x² + quadB·x + quadC`,
///   where `x` is in meters from start node and `w(x)` is in N/m.
class MemberDistributedLoad {
  const MemberDistributedLoad({
    this.wx = 0.0,
    this.wy = 0.0,
    this.kind = DistributedLoadKind.udl,
    this.wyEnd = 0.0,
    this.quadA = 0.0,
    this.quadB = 0.0,
    this.quadC = 0.0,
  });

  final double wx;
  final double wy;
  final DistributedLoadKind kind;
  final double wyEnd;
  final double quadA; // N/m³
  final double quadB; // N/m²
  final double quadC; // N/m

  bool get isTransverseZero {
    switch (kind) {
      case DistributedLoadKind.udl:
        return wy.abs() < 1e-9;
      case DistributedLoadKind.linearUvl:
        return wy.abs() < 1e-9 && wyEnd.abs() < 1e-9;
      case DistributedLoadKind.parabolicUvl:
        return quadA.abs() < 1e-12 &&
            quadB.abs() < 1e-12 &&
            quadC.abs() < 1e-9;
    }
  }

  bool get isZero => wx.abs() < 1e-9 && isTransverseZero;

  /// Returns `[c, b, a]` such that `w(x) = c + b*x + a*x^2` (N/m, `x` in m).
  List<double> polyCoeffs(double length) {
    switch (kind) {
      case DistributedLoadKind.udl:
        return [wy, 0.0, 0.0];
      case DistributedLoadKind.linearUvl:
        final slope = length > 1e-12 ? (wyEnd - wy) / length : 0.0;
        return [wy, slope, 0.0];
      case DistributedLoadKind.parabolicUvl:
        return [quadC, quadB, quadA];
    }
  }

  double intensityAt(double x, double length) {
    final p = polyCoeffs(length);
    return p[0] + p[1] * x + p[2] * x * x;
  }

  /// Exact `∫_0^x w(t) dt` (N).
  double shearContribution(double x, double length) {
    final p = polyCoeffs(length);
    return p[0] * x + 0.5 * p[1] * x * x + (p[2] * x * x * x) / 3.0;
  }

  /// Exact `∫_0^x (x - t) w(t) dt` (N·m).
  double momentContribution(double x, double length) {
    final p = polyCoeffs(length);
    final x2 = x * x;
    return 0.5 * p[0] * x2 +
        (p[1] * x2 * x) / 6.0 +
        (p[2] * x2 * x2) / 12.0;
  }

  /// Exact total transverse force `∫_0^L w(t) dt` (N).
  double totalTransverseForce(double length) =>
      shearContribution(length, length);

  /// Exact centroid `x_bar` of transverse load along `[0, L]` (m).
  double centroidX(double length) {
    final total = totalTransverseForce(length);
    if (total.abs() < 1e-12) return length * 0.5;
    final p = polyCoeffs(length);
    final l2 = length * length;
    final firstMom = 0.5 * p[0] * l2 +
        (p[1] * l2 * length) / 3.0 +
        (p[2] * l2 * l2) / 4.0;
    return firstMom / total;
  }

  /// Exact fixed-end force vector `[qf1(V1), qf2(M1), qf4(V2), qf5(M2)]`
  /// via 5-point Gauss-Legendre quadrature (exact up to degree 9 polynomials;
  /// integrand `N_i(ξ)·w(x)` is at most degree 5).
  List<double> fixedEndTransverse(double length) {
    if (isTransverseZero || length <= 1e-12) {
      return const [0.0, 0.0, 0.0, 0.0];
    }
    const pts = <double>[
      -0.9061798459386640,
      -0.5384693101056831,
      0.0,
      0.5384693101056831,
      0.9061798459386640,
    ];
    const wts = <double>[
      0.2369268850561891,
      0.4786286704993665,
      0.5688888888888889,
      0.4786286704993665,
      0.2369268850561891,
    ];

    var f1 = 0.0;
    var m1 = 0.0;
    var f2 = 0.0;
    var m2 = 0.0;
    final halfL = 0.5 * length;

    for (var i = 0; i < pts.length; i++) {
      final xi = 0.5 * (pts[i] + 1.0); // map [-1, 1] -> [0, 1]
      final x = xi * length;
      final w = intensityAt(x, length);
      final jacW = wts[i] * halfL * w;

      final xi2 = xi * xi;
      final xi3 = xi2 * xi;
      final n1 = 1.0 - 3.0 * xi2 + 2.0 * xi3;
      final n2 = length * (xi - 2.0 * xi2 + xi3);
      final n3 = 3.0 * xi2 - 2.0 * xi3;
      final n4 = length * (-xi2 + xi3);

      // Fixed-end reaction opposes applied load w(x).
      f1 -= n1 * jacW;
      m1 -= n2 * jacW;
      f2 -= n3 * jacW;
      m2 -= n4 * jacW;
    }

    return [f1, m1, f2, m2];
  }

  /// Exact clamped-clamped particular `EI·v_p(x)` for `[c, b, a]` load.
  double particularDeflectionEI(double x, double length) {
    if (isTransverseZero || length <= 1e-12) return 0.0;
    final p = polyCoeffs(length);
    final fe = fixedEndTransverse(length);
    // Reaction at x=0 on member cut: V1 = fe[0], M(0) = -fe[1].
    final rV1 = fe[0];
    final rM1 = -fe[1];
    final x2 = x * x;
    final x3 = x2 * x;
    final x4 = x2 * x2;
    return 0.5 * rM1 * x2 +
        (rV1 * x3) / 6.0 +
        (p[0] * x4) / 24.0 +
        (p[1] * x4 * x) / 120.0 +
        (p[2] * x4 * x2) / 360.0;
  }
}

/// Point load acting on a frame member at distance ratio `aRatio` (0..1)
/// from the start node, expressed in the member's **local** axes:
/// - `px`: axial force along +x', N
/// - `py`: transverse force along +y', N
class MemberPointLoad {
  const MemberPointLoad({
    required this.aRatio,
    this.px = 0.0,
    this.py = 0.0,
  });

  final double aRatio; // 0.0 .. 1.0 of member length
  final double px;
  final double py;

  bool get isZero => px.abs() < 1e-9 && py.abs() < 1e-9;

  MemberPointLoad copyWith({double? aRatio, double? px, double? py}) =>
      MemberPointLoad(
        aRatio: (aRatio ?? this.aRatio).clamp(0.01, 0.99),
        px: px ?? this.px,
        py: py ?? this.py,
      );
}

class MaterialPreset {
  const MaterialPreset({
    required this.name,
    required this.shortName,
    required this.modulusE,
    required this.areaA,
    required this.inertiaI,
  });

  final String name;
  final String shortName;
  final double modulusE; // Pa
  final double areaA; // m²
  final double inertiaI; // m⁴

  static const steelBeam = MaterialPreset(
    name: 'Steel IPE 300 / W12×26',
    shortName: 'Steel W12×26',
    modulusE: 200e9,
    areaA: 53.8e-4, // 53.8 cm²
    inertiaI: 8356e-8, // 8356 cm⁴
  );

  static const steelColumn = MaterialPreset(
    name: 'Steel HEB 240 / W10×49',
    shortName: 'Steel W10×49',
    modulusE: 200e9,
    areaA: 106e-4, // 106 cm²
    inertiaI: 11260e-8, // 11260 cm⁴
  );

  static const steelTrussAngle = MaterialPreset(
    name: 'Steel HSS / Angle (Truss)',
    shortName: 'Steel Truss',
    modulusE: 200e9,
    areaA: 25e-4, // 25 cm²
    inertiaI: 500e-8,
  );

  static const concreteBeam = MaterialPreset(
    name: 'RC 300×500 mm (C30)',
    shortName: 'RC 300×500',
    modulusE: 30e9,
    areaA: 0.15, // 1500 cm²
    inertiaI: 0.003125, // 312,500 cm⁴
  );

  static const concreteColumn = MaterialPreset(
    name: 'RC 400×400 mm (C30)',
    shortName: 'RC 400×400',
    modulusE: 30e9,
    areaA: 0.16, // 1600 cm²
    inertiaI: 0.002133, // 213,333 cm⁴
  );

  static const all = <MaterialPreset>[
    steelBeam,
    steelColumn,
    steelTrussAngle,
    concreteBeam,
    concreteColumn,
  ];
}

class StructuralMember {
  const StructuralMember({
    required this.id,
    required this.startNodeId,
    required this.endNodeId,
    this.modulusE = 200e9, // Pa
    this.areaA = 53.8e-4, // m²
    this.inertiaI = 8356e-8, // m⁴
    this.udl = const MemberDistributedLoad(),
    this.pointLoad,
    this.releaseStartMoment = false,
    this.releaseEndMoment = false,
    this.label,
  });

  final int id;
  final int startNodeId;
  final int endNodeId;
  final double modulusE; // Pa
  final double areaA; // m²
  final double inertiaI; // m⁴
  final MemberDistributedLoad udl; // local axes
  final MemberPointLoad? pointLoad; // local axes
  final bool releaseStartMoment; // internal pin hinge at start node
  final bool releaseEndMoment; // internal pin hinge at end node
  final String? label;

  String get displayLabel => label ?? 'M$id';

  bool get hasMemberLoad =>
      !udl.isZero || (pointLoad != null && !pointLoad!.isZero);

  StructuralMember copyWith({
    int? id,
    int? startNodeId,
    int? endNodeId,
    double? modulusE,
    double? areaA,
    double? inertiaI,
    MemberDistributedLoad? udl,
    MemberPointLoad? pointLoad,
    bool clearPointLoad = false,
    bool? releaseStartMoment,
    bool? releaseEndMoment,
    String? label,
  }) {
    return StructuralMember(
      id: id ?? this.id,
      startNodeId: startNodeId ?? this.startNodeId,
      endNodeId: endNodeId ?? this.endNodeId,
      modulusE: modulusE ?? this.modulusE,
      areaA: areaA ?? this.areaA,
      inertiaI: inertiaI ?? this.inertiaI,
      udl: udl ?? this.udl,
      pointLoad: clearPointLoad ? null : (pointLoad ?? this.pointLoad),
      releaseStartMoment: releaseStartMoment ?? this.releaseStartMoment,
      releaseEndMoment: releaseEndMoment ?? this.releaseEndMoment,
      label: label ?? this.label,
    );
  }

  /// Helper to convert a vertical gravity UDL (global -Y, magnitude w >= 0 N/m)
  /// into equivalent local `(wx, wy)` components for a member from n1 to n2.
  static MemberDistributedLoad gravityUDL({
    required StructuralNode n1,
    required StructuralNode n2,
    required double wDownward,
  }) {
    final dx = n2.x - n1.x;
    final dy = n2.y - n1.y;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-12) return const MemberDistributedLoad();
    final c = dx / len;
    final s = dy / len;
    // Global vector (0, -w) projected onto local x'=(c,s), y'=(-s,c)
    return MemberDistributedLoad(
      wx: -wDownward * s,
      wy: -wDownward * c,
    );
  }
}

class StructuralModel {
  const StructuralModel({
    required this.name,
    required this.mode,
    required this.nodes,
    required this.members,
    this.description = '',
  });

  final String name;
  final String description;
  final AnalysisMode mode;
  final List<StructuralNode> nodes;
  final List<StructuralMember> members;

  StructuralNode? nodeById(int id) {
    for (final n in nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  StructuralMember? memberById(int id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  int nextNodeId() =>
      nodes.isEmpty ? 1 : nodes.map((n) => n.id).reduce(math.max) + 1;

  int nextMemberId() =>
      members.isEmpty ? 1 : members.map((m) => m.id).reduce(math.max) + 1;

  bool hasMemberBetween(int a, int b) => members.any(
        (m) =>
            (m.startNodeId == a && m.endNodeId == b) ||
            (m.startNodeId == b && m.endNodeId == a),
      );

  /// Number of independent internal moment releases (e.g. crown hinge on a 3-hinged arch).
  int get releaseCount {
    if (mode != AnalysisMode.frame) return 0;
    var c = 0;
    for (final m in members) {
      if (m.releaseStartMoment) c++;
      if (m.releaseEndMoment) c++;
    }
    return c;
  }

  /// Static indeterminacy count:
  /// - Truss: Ds = m + r - 2j
  /// - Frame: Ds = 3m + r - 3j - c  (c = moment releases)
  int get reactionCount {
    var r = 0;
    for (final n in nodes) {
      if (n.support.restrainX) r++;
      if (n.support.restrainY) r++;
      if (mode == AnalysisMode.frame && n.support.restrainRz) r++;
    }
    return r;
  }

  int get staticIndeterminacy {
    final j = nodes.length;
    final m = members.length;
    final r = reactionCount;
    return mode == AnalysisMode.frame
        ? (3 * m + r - 3 * j - releaseCount)
        : (m + r - 2 * j);
  }

  StructuralModel copyWith({
    String? name,
    String? description,
    AnalysisMode? mode,
    List<StructuralNode>? nodes,
    List<StructuralMember>? members,
  }) {
    return StructuralModel(
      name: name ?? this.name,
      description: description ?? this.description,
      mode: mode ?? this.mode,
      nodes: nodes ?? this.nodes,
      members: members ?? this.members,
    );
  }
}
