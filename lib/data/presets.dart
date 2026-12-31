/// Curated textbook & real-world 2D truss and frame presets (stored in SI base units).
library;

import '../models/structural_model.dart';

class StructuralPresets {
  const StructuralPresets._();

  static List<StructuralModel> all() => [
        portalFrame(),
        twoHingedArch(),
        threeHingedArch(),
        prattTruss(),
        twoStoryFrame(),
        warrenBridgeTruss(),
        proppedCantileverBeam(),
        continuousTwoSpanBeam(),
      ];

  /// Single-bay fixed-base portal frame with roof UDL + lateral wind load.
  static StructuralModel portalFrame() {
    const col = MaterialPreset.steelColumn;
    const beam = MaterialPreset.steelBeam;
    return StructuralModel(
      name: 'Portal Frame',
      description: 'Fixed-base steel frame · 24 kN/m roof UDL + 30 kN wind',
      mode: AnalysisMode.frame,
      nodes: [
        StructuralNode(id: 1, x: 0, y: 0, support: SupportType.fixed),
        StructuralNode(id: 2, x: 0, y: 4, fx: 30000),
        StructuralNode(id: 3, x: 6, y: 4),
        StructuralNode(id: 4, x: 6, y: 0, support: SupportType.fixed),
      ],
      members: [
        StructuralMember(
          id: 1,
          startNodeId: 1,
          endNodeId: 2,
          modulusE: col.modulusE,
          areaA: col.areaA,
          inertiaI: col.inertiaI,
          label: 'C1',
        ),
        StructuralMember(
          id: 2,
          startNodeId: 2,
          endNodeId: 3,
          modulusE: beam.modulusE,
          areaA: beam.areaA,
          inertiaI: beam.inertiaI,
          udl: MemberDistributedLoad(wy: -24000),
          label: 'B1',
        ),
        StructuralMember(
          id: 3,
          startNodeId: 3,
          endNodeId: 4,
          modulusE: col.modulusE,
          areaA: col.areaA,
          inertiaI: col.inertiaI,
          label: 'C2',
        ),
      ],
    );
  }

  /// Classic 4-panel Pratt roof/floor truss (12 m span, 3 m height).
  static StructuralModel prattTruss() {
    const mat = MaterialPreset.steelTrussAngle;
    return StructuralModel(
      name: 'Pratt Truss',
      description: '4-panel pinned steel truss · 12 m span, gravity nodal loads',
      mode: AnalysisMode.truss,
      nodes: [
        StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
        StructuralNode(id: 2, x: 3, y: 0, fy: -40000),
        StructuralNode(id: 3, x: 6, y: 0, fy: -60000),
        StructuralNode(id: 4, x: 9, y: 0, fy: -40000),
        StructuralNode(id: 5, x: 12, y: 0, support: SupportType.rollerX),
        StructuralNode(id: 6, x: 3, y: 3),
        StructuralNode(id: 7, x: 6, y: 3),
        StructuralNode(id: 8, x: 9, y: 3),
      ],
      members: [
        // Bottom chord
        StructuralMember(id: 1, startNodeId: 1, endNodeId: 2, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 2, startNodeId: 2, endNodeId: 3, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 3, startNodeId: 3, endNodeId: 4, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 4, startNodeId: 4, endNodeId: 5, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        // Top chord
        StructuralMember(id: 5, startNodeId: 6, endNodeId: 7, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 6, startNodeId: 7, endNodeId: 8, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        // End diagonals
        StructuralMember(id: 7, startNodeId: 1, endNodeId: 6, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 8, startNodeId: 8, endNodeId: 5, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        // Verticals
        StructuralMember(id: 9, startNodeId: 2, endNodeId: 6, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 10, startNodeId: 3, endNodeId: 7, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 11, startNodeId: 4, endNodeId: 8, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        // Interior diagonals (in tension under gravity for Pratt)
        StructuralMember(id: 12, startNodeId: 6, endNodeId: 3, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 13, startNodeId: 3, endNodeId: 8, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
      ],
    );
  }

  /// Two-story reinforced concrete moment frame with lateral + gravity loading.
  static StructuralModel twoStoryFrame() {
    const col = MaterialPreset.concreteColumn;
    const beam = MaterialPreset.concreteBeam;
    return StructuralModel(
      name: '2-Story Frame',
      description: 'RC moment frame · gravity UDL + lateral seismic forces',
      mode: AnalysisMode.frame,
      nodes: [
        StructuralNode(id: 1, x: 0, y: 0, support: SupportType.fixed),
        StructuralNode(id: 2, x: 6, y: 0, support: SupportType.fixed),
        StructuralNode(id: 3, x: 0, y: 3.5, fx: 25000),
        StructuralNode(id: 4, x: 6, y: 3.5),
        StructuralNode(id: 5, x: 0, y: 7.0, fx: 45000),
        StructuralNode(id: 6, x: 6, y: 7.0),
      ],
      members: [
        StructuralMember(id: 1, startNodeId: 1, endNodeId: 3, modulusE: col.modulusE, areaA: col.areaA, inertiaI: col.inertiaI, label: 'C1'),
        StructuralMember(id: 2, startNodeId: 2, endNodeId: 4, modulusE: col.modulusE, areaA: col.areaA, inertiaI: col.inertiaI, label: 'C2'),
        StructuralMember(id: 3, startNodeId: 3, endNodeId: 5, modulusE: col.modulusE, areaA: col.areaA, inertiaI: col.inertiaI, label: 'C3'),
        StructuralMember(id: 4, startNodeId: 4, endNodeId: 6, modulusE: col.modulusE, areaA: col.areaA, inertiaI: col.inertiaI, label: 'C4'),
        StructuralMember(id: 5, startNodeId: 3, endNodeId: 4, modulusE: beam.modulusE, areaA: beam.areaA, inertiaI: beam.inertiaI, udl: MemberDistributedLoad(wy: -28000), label: 'B1'),
        StructuralMember(id: 6, startNodeId: 5, endNodeId: 6, modulusE: beam.modulusE, areaA: beam.areaA, inertiaI: beam.inertiaI, udl: MemberDistributedLoad(wy: -18000), label: 'B2'),
      ],
    );
  }

  /// Classic equilateral-style Warren bridge truss.
  static StructuralModel warrenBridgeTruss() {
    const mat = MaterialPreset.steelTrussAngle;
    return StructuralModel(
      name: 'Warren Truss',
      description: '3-bay triangular truss · 12 m span, deck point loads',
      mode: AnalysisMode.truss,
      nodes: [
        StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
        StructuralNode(id: 2, x: 4, y: 0, fy: -50000),
        StructuralNode(id: 3, x: 8, y: 0, fy: -75000),
        StructuralNode(id: 4, x: 12, y: 0, support: SupportType.rollerX),
        StructuralNode(id: 5, x: 2, y: 3.46),
        StructuralNode(id: 6, x: 6, y: 3.46),
        StructuralNode(id: 7, x: 10, y: 3.46),
      ],
      members: [
        StructuralMember(id: 1, startNodeId: 1, endNodeId: 2, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 2, startNodeId: 2, endNodeId: 3, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 3, startNodeId: 3, endNodeId: 4, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 4, startNodeId: 5, endNodeId: 6, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 5, startNodeId: 6, endNodeId: 7, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 6, startNodeId: 1, endNodeId: 5, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 7, startNodeId: 5, endNodeId: 2, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 8, startNodeId: 2, endNodeId: 6, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 9, startNodeId: 6, endNodeId: 3, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 10, startNodeId: 3, endNodeId: 7, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
        StructuralMember(id: 11, startNodeId: 7, endNodeId: 4, modulusE: mat.modulusE, areaA: mat.areaA, inertiaI: mat.inertiaI),
      ],
    );
  }

  /// Propped cantilever beam with uniform load + midspan point load.
  static StructuralModel proppedCantileverBeam() {
    const beam = MaterialPreset.steelBeam;
    return StructuralModel(
      name: 'Propped Cantilever',
      description: 'Fixed-roller beam · 6 m span, 12 kN/m UDL + 40 kN load',
      mode: AnalysisMode.frame,
      nodes: [
        StructuralNode(id: 1, x: 0, y: 0, support: SupportType.fixed),
        StructuralNode(id: 2, x: 6, y: 0, support: SupportType.rollerX),
      ],
      members: [
        StructuralMember(
          id: 1,
          startNodeId: 1,
          endNodeId: 2,
          modulusE: beam.modulusE,
          areaA: beam.areaA,
          inertiaI: beam.inertiaI,
          udl: MemberDistributedLoad(wy: -12000),
          pointLoad: MemberPointLoad(aRatio: 0.5, py: -40000),
          label: 'B1',
        ),
      ],
    );
  }

  /// Continuous two-span beam for checking negative support moments & shear.
  static StructuralModel continuousTwoSpanBeam() {
    const beam = MaterialPreset.steelBeam;
    return StructuralModel(
      name: '2-Span Continuous Beam',
      description: 'Indeterminate beam · 5 m + 5 m spans, UDL + point load',
      mode: AnalysisMode.frame,
      nodes: [
        StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
        StructuralNode(id: 2, x: 5, y: 0, support: SupportType.rollerX),
        StructuralNode(id: 3, x: 10, y: 0, support: SupportType.rollerX),
      ],
      members: [
        StructuralMember(
          id: 1,
          startNodeId: 1,
          endNodeId: 2,
          modulusE: beam.modulusE,
          areaA: beam.areaA,
          inertiaI: beam.inertiaI,
          udl: MemberDistributedLoad(wy: -20000),
          label: 'B1',
        ),
        StructuralMember(
          id: 2,
          startNodeId: 2,
          endNodeId: 3,
          modulusE: beam.modulusE,
          areaA: beam.areaA,
          inertiaI: beam.inertiaI,
          pointLoad: MemberPointLoad(aRatio: 0.5, py: -60000),
          label: 'B2',
        ),
      ],
    );
  }

  /// Two-hinged parabolic arch (pinned springings, Ds = +1 indeterminate).
  static StructuralModel twoHingedArch() => _parabolicArch(
        name: '2-Hinged Arch',
        description: 'Parabolic steel arch · 12 m span, 4 m rise, Ds = +1',
        crownHinge: false,
      );

  /// Three-hinged parabolic arch (pinned springings + internal crown hinge, Ds = 0 determinate).
  static StructuralModel threeHingedArch() => _parabolicArch(
        name: '3-Hinged Arch',
        description: 'Parabolic steel arch · crown pin hinge, Ds = 0 determinate',
        crownHinge: true,
      );

  static StructuralModel _parabolicArch({
    required String name,
    required String description,
    required bool crownHinge,
    double span = 12.0,
    double rise = 4.0,
    int segments = 12,
  }) {
    const mat = MaterialPreset.steelBeam;
    final crownIdx = segments ~/ 2; // node id = crownIdx + 1 (7 for 12 segs)
    final quarterIdx = segments ~/ 4; // node id = quarterIdx + 1 (4 for 12 segs)

    final nodes = <StructuralNode>[];
    for (var i = 0; i <= segments; i++) {
      final x = span * i / segments;
      final y = 4.0 * rise * x * (span - x) / (span * span);
      final isSpringing = i == 0 || i == segments;
      final fy = i == crownIdx
          ? -60000.0
          : (i == quarterIdx ? -30000.0 : 0.0);
      nodes.add(
        StructuralNode(
          id: i + 1,
          x: x,
          y: y,
          support: isSpringing ? SupportType.pinned : SupportType.none,
          fy: fy,
        ),
      );
    }

    final members = <StructuralMember>[];
    for (var i = 0; i < segments; i++) {
      // Release moment at the end of the left-of-crown member for a 3-hinged arch.
      final releaseEnd = crownHinge && (i + 1 == crownIdx);
      members.add(
        StructuralMember(
          id: i + 1,
          startNodeId: i + 1,
          endNodeId: i + 2,
          modulusE: mat.modulusE,
          areaA: mat.areaA,
          inertiaI: mat.inertiaI,
          releaseEndMoment: releaseEnd,
          label: 'A${i + 1}',
        ),
      );
    }

    return StructuralModel(
      name: name,
      description: description,
      mode: AnalysisMode.frame,
      nodes: nodes,
      members: members,
    );
  }

  /// Blank starter model with a single pinned node + roller hint.
  static StructuralModel blank(AnalysisMode mode) {
    return StructuralModel(
      name: mode == AnalysisMode.frame ? 'Untitled Frame' : 'Untitled Truss',
      description: 'Tap canvas to add nodes, then connect members',
      mode: mode,
      nodes: const [
        StructuralNode(id: 1, x: 0, y: 0, support: SupportType.pinned),
        StructuralNode(id: 2, x: 4, y: 0, support: SupportType.rollerX),
      ],
      members: const [],
    );
  }
}
