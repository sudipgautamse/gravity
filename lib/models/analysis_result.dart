/// Analysis output data structures produced by the Direct Stiffness Method solver.
library;

import 'dart:math' as math;

class NodalDisplacement {
  const NodalDisplacement({
    required this.nodeId,
    required this.ux,
    required this.uy,
    required this.rz,
  });

  final int nodeId;
  final double ux; // m
  final double uy; // m
  final double rz; // rad

  double get resultant => math.sqrt(ux * ux + uy * uy);
}

class SupportReaction {
  const SupportReaction({
    required this.nodeId,
    required this.rx,
    required this.ry,
    required this.mz,
  });

  final int nodeId;
  final double rx; // N
  final double ry; // N
  final double mz; // N·m
}

/// Internal forces and displacements at local coordinate `x` along a member.
///
/// Sign convention (standard structural engineering):
/// - `axial` (N): positive = **Tension**, negative = **Compression**
/// - `shear` (V): positive = internal shear acting downward on right face of left cut (causes CW rotation)
/// - `moment` (M): positive = **sagging** (tension on bottom fiber / local -y' face)
/// - `localU`, `localV`: local axial and transverse displacements (m)
/// - `globalDx`, `globalDy`: deformed global displacements (m)
class MemberStation {
  const MemberStation({
    required this.xRatio,
    required this.x,
    required this.axial,
    required this.shear,
    required this.moment,
    required this.localU,
    required this.localV,
    required this.globalDx,
    required this.globalDy,
  });

  final double xRatio;
  final double x; // m from start node
  final double axial; // N (+ tension, - compression)
  final double shear; // N
  final double moment; // N·m
  final double localU; // m
  final double localV; // m
  final double globalDx; // m
  final double globalDy; // m
}

/// Intermediate matrix details for a member, captured for the step-by-step
/// textbook solution and full text report.
class MemberSolverTrace {
  const MemberSolverTrace({
    required this.memberId,
    required this.startNodeId,
    required this.endNodeId,
    required this.length,
    required this.cosTheta,
    required this.sinTheta,
    required this.angleDeg,
    required this.dofIndices,
    required this.localK,
    required this.transformT,
    required this.globalK,
    required this.fixedEndLocal,
    required this.fixedEndGlobal,
    required this.globalDisp,
    required this.localDisp,
    required this.localEndForces,
  });

  final int memberId;
  final int startNodeId;
  final int endNodeId;
  final double length;
  final double cosTheta;
  final double sinTheta;
  final double angleDeg;
  final List<int> dofIndices;
  final List<List<double>> localK;
  final List<List<double>> transformT;
  final List<List<double>> globalK;
  final List<double> fixedEndLocal;
  final List<double> fixedEndGlobal;
  final List<double> globalDisp;
  final List<double> localDisp;
  final List<double> localEndForces;
}

class MemberResult {
  const MemberResult({
    required this.memberId,
    required this.startNodeId,
    required this.endNodeId,
    required this.length,
    required this.cosTheta,
    required this.sinTheta,
    required this.startAxial,
    required this.endAxial,
    required this.startShear,
    required this.endShear,
    required this.startMoment,
    required this.endMoment,
    required this.stations,
    required this.maxAbsAxial,
    required this.maxAbsShear,
    required this.maxAbsMoment,
    required this.maxPositiveMoment,
    required this.maxNegativeMoment,
    required this.maxTransverseDeflection,
    required this.trace,
  });

  final int memberId;
  final int startNodeId;
  final int endNodeId;
  final double length; // m
  final double cosTheta;
  final double sinTheta;

  /// Internal forces using standard cut-section convention:
  /// axial (+ tension), shear, moment (+ sagging).
  final double startAxial;
  final double endAxial;
  final double startShear;
  final double endShear;
  final double startMoment;
  final double endMoment;

  final List<MemberStation> stations;

  final double maxAbsAxial;
  final double maxAbsShear;
  final double maxAbsMoment;
  final double maxPositiveMoment;
  final double maxNegativeMoment;
  final double maxTransverseDeflection;

  final MemberSolverTrace trace;

  double get averageAxial => (startAxial + endAxial) * 0.5;
  bool get isTension => averageAxial > 1e-3;
  bool get isCompression => averageAxial < -1e-3;
}

class EquilibriumCheck {
  const EquilibriumCheck({
    required this.appliedFx,
    required this.appliedFy,
    required this.appliedMz,
    required this.reactionFx,
    required this.reactionFy,
    required this.reactionMz,
  });

  final double appliedFx; // N
  final double appliedFy; // N
  final double appliedMz; // N·m about origin
  final double reactionFx; // N
  final double reactionFy; // N
  final double reactionMz; // N·m about origin

  double get residualFx => appliedFx + reactionFx;
  double get residualFy => appliedFy + reactionFy;
  double get residualMz => appliedMz + reactionMz;

  bool get isBalanced {
    final forceScale =
        math.max(1.0, appliedFx.abs() + appliedFy.abs() + reactionFx.abs() + reactionFy.abs());
    final momScale = math.max(1.0, appliedMz.abs() + reactionMz.abs());
    return residualFx.abs() / forceScale < 1e-5 &&
        residualFy.abs() / forceScale < 1e-5 &&
        residualMz.abs() / momScale < 1e-5;
  }
}

class AnalysisResult {
  const AnalysisResult({
    required this.isSuccess,
    this.errorMessage,
    this.displacements = const {},
    this.reactions = const {},
    this.memberResults = const {},
    this.equilibrium,
    this.maxAbsDisplacement = 0.0,
    this.maxAbsAxial = 0.0,
    this.maxAbsShear = 0.0,
    this.maxAbsMoment = 0.0,
    // Detailed DSM matrices for step-by-step explanations
    this.nodeOrder = const [],
    this.dofLabels = const [],
    this.freeDofs = const [],
    this.restrainedDofs = const [],
    this.globalK = const [],
    this.globalKff = const [],
    this.globalLoadVector = const [],
    this.fixedEndGlobalVector = const [],
    this.effectiveFreeLoad = const [],
    this.displacementVector = const [],
    this.reactionVector = const [],
  });

  factory AnalysisResult.failure(String message) =>
      AnalysisResult(isSuccess: false, errorMessage: message);

  final bool isSuccess;
  final String? errorMessage;
  final Map<int, NodalDisplacement> displacements;
  final Map<int, SupportReaction> reactions;
  final Map<int, MemberResult> memberResults;
  final EquilibriumCheck? equilibrium;

  final double maxAbsDisplacement;
  final double maxAbsAxial;
  final double maxAbsShear;
  final double maxAbsMoment;

  // Global DSM trace for step-by-step textbook explanation
  final List<int> nodeOrder;
  final List<String> dofLabels;
  final List<int> freeDofs;
  final List<int> restrainedDofs;
  final List<List<double>> globalK;
  final List<List<double>> globalKff;
  final List<double> globalLoadVector;
  final List<double> fixedEndGlobalVector;
  final List<double> effectiveFreeLoad;
  final List<double> displacementVector;
  final List<double> reactionVector;
}
