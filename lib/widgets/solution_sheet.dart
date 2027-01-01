/// Step-by-step DSM procedure explanation & copyable full-text solution sheet.
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import '../models/unit_system.dart';
import '../solver/solution_methods.dart';
import '../solver/solution_report.dart';
import '../theme/ios_theme.dart';
import 'method_diagrams.dart';

enum _SolutionViewMode { steps, fullText }

class SolutionSheet extends StatefulWidget {
  const SolutionSheet({
    super.key,
    required this.model,
    required this.result,
    required this.units,
  });

  final StructuralModel model;
  final AnalysisResult result;
  final UnitConverter units;

  @override
  State<SolutionSheet> createState() => _SolutionSheetState();
}

class _SolutionSheetState extends State<SolutionSheet> {
  SolutionMethod _method = SolutionMethod.dsm;
  _SolutionViewMode _viewMode = _SolutionViewMode.steps;
  bool _includeMatrices = true;
  bool _copied = false;
  int? _selectedMaMemberId;
  int? _selectedLoganMemberId;
  bool _useForcePolygon = false; // false = Daryl L. Logan's [T] Graphical Method
  int? _selectedJointNodeId; // null = External Force Polygon
  final Set<String> _collapsedSteps = {};

  Future<void> _copyReport(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final report = (_method == SolutionMethod.graphical && _useForcePolygon)
        ? SolutionReportMethods.generateGraphical(
            model: widget.model,
            result: widget.result,
            units: widget.units,
          )
        : SolutionReportMethods.generateForMethod(
            method: _method,
            model: widget.model,
            result: widget.result,
            units: widget.units,
            includeFullMatrices: _includeMatrices,
          );

    return CupertinoPageScaffold(
      backgroundColor: AppColors.groupedBg,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: AppColors.cardBg,
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
        middle: const Text(
          'Solution & Procedure',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => _copyReport(report.fullText),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _copied ? CupertinoIcons.checkmark_alt : CupertinoIcons.doc_on_doc,
                size: 16,
                color: _copied ? AppColors.success : AppColors.accent,
              ),
              const SizedBox(width: 4),
              Text(
                _copied ? 'Copied' : 'Copy',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: _copied ? AppColors.success : AppColors.accent,
                ),
              ),
            ],
          ),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Controls header
            Container(
              color: AppColors.cardBg,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.model.name,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              '${_method.fullName} · ${widget.units.system.label}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_method == SolutionMethod.dsm)
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          color: _includeMatrices
                              ? AppColors.accentSoft
                              : AppColors.subtleFill,
                          borderRadius: BorderRadius.circular(8),
                          onPressed: () => setState(
                            () => _includeMatrices = !_includeMatrices,
                          ),
                          child: Text(
                            _includeMatrices ? 'Matrices: ON' : 'Matrices: OFF',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _includeMatrices
                                  ? AppColors.accent
                                  : AppColors.inkSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  CupertinoSlidingSegmentedControl<SolutionMethod>(
                    groupValue: _method,
                    backgroundColor: AppColors.subtleFill,
                    thumbColor: AppColors.cardBg,
                    children: {
                      for (final m in SolutionMethod.values)
                        m: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 5,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              m.shortLabel,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _method == m
                                    ? AppColors.accent
                                    : AppColors.inkSecondary,
                              ),
                            ),
                          ),
                        ),
                    },
                    onValueChanged: (val) {
                      if (val != null) setState(() => _method = val);
                    },
                  ),
                  const SizedBox(height: 8),
                  CupertinoSlidingSegmentedControl<_SolutionViewMode>(
                    groupValue: _viewMode,
                    children: const {
                      _SolutionViewMode.steps: Padding(
                        padding: EdgeInsets.symmetric(vertical: 5),
                        child: Text(
                          'Step-by-Step Guide',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      _SolutionViewMode.fullText: Padding(
                        padding: EdgeInsets.symmetric(vertical: 5),
                        child: Text(
                          'Full Text Solution',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    },
                    onValueChanged: (val) {
                      if (val != null) setState(() => _viewMode = val);
                    },
                  ),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.hairline),

            // Body content
            Expanded(
              child: _viewMode == _SolutionViewMode.steps
                  ? _buildStepsList(report)
                  : _buildFullTextView(report.fullText),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _buildDiagramHeader() {
    if (!widget.result.isSuccess) return null;

    if (_method == SolutionMethod.momentArea &&
        widget.model.mode == AnalysisMode.frame) {
      final ma = MomentAreaAnalysis.compute(widget.model, widget.result);
      if (ma.members.isEmpty) return null;
      final selected = ma.members.firstWhere(
        (m) => m.memberId == _selectedMaMemberId,
        orElse: () => ma.members.first,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ma.members.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ma.members.map((m) {
                  final active = m.memberId == selected.memberId;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6, bottom: 8),
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      minimumSize: Size.zero,
                      color: active ? AppColors.accent : AppColors.cardBg,
                      borderRadius: BorderRadius.circular(8),
                      onPressed: () =>
                          setState(() => _selectedMaMemberId = m.memberId),
                      child: Text(
                        m.label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: active
                              ? CupertinoColors.white
                              : AppColors.inkSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          MomentAreaDiagramCard(data: selected, units: widget.units),
        ],
      );
    }

    if (_method == SolutionMethod.graphical) {
      final subToggle = Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: CupertinoSlidingSegmentedControl<bool>(
          groupValue: _useForcePolygon,
          backgroundColor: AppColors.subtleFill,
          thumbColor: AppColors.cardBg,
          children: {
            false: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(
                'Logan [T] Method',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: !_useForcePolygon
                      ? AppColors.accent
                      : AppColors.inkSecondary,
                ),
              ),
            ),
            true: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(
                'Force Polygon',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: _useForcePolygon
                      ? AppColors.accent
                      : AppColors.inkSecondary,
                ),
              ),
            ),
          },
          onValueChanged: (val) {
            if (val != null) setState(() => _useForcePolygon = val);
          },
        ),
      );

      if (!_useForcePolygon) {
        final la = LoganGraphicalAnalysis.compute(widget.model, widget.result);
        if (la.members.isEmpty) return subToggle;
        final selected = la.members.firstWhere(
          (m) => m.memberId == _selectedLoganMemberId,
          orElse: () => la.members.first,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            subToggle,
            if (la.members.length > 1)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: la.members.map((m) {
                    final active = m.memberId == selected.memberId;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6, bottom: 8),
                      child: CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        minimumSize: Size.zero,
                        color: active ? AppColors.accent : AppColors.cardBg,
                        borderRadius: BorderRadius.circular(8),
                        onPressed: () =>
                            setState(() => _selectedLoganMemberId = m.memberId),
                        child: Text(
                          '${m.label} (${m.angleDeg.toStringAsFixed(0)}°)',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: active
                                ? CupertinoColors.white
                                : AppColors.inkSecondary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            LoganTransformDiagramCard(data: selected, units: widget.units),
          ],
        );
      }

      final ga = GraphicalAnalysisData.compute(widget.model, widget.result);
      final isTruss = widget.model.mode == AnalysisMode.truss;
      final selectedJoint = (_selectedJointNodeId != null && isTruss)
          ? ga.joints.cast<JointPolygonData?>().firstWhere(
                (j) => j?.nodeId == _selectedJointNodeId,
                orElse: () => null,
              )
          : null;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          subToggle,
          if (isTruss && ga.joints.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6, bottom: 8),
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      minimumSize: Size.zero,
                      color: selectedJoint == null
                          ? AppColors.accent
                          : AppColors.cardBg,
                      borderRadius: BorderRadius.circular(8),
                      onPressed: () =>
                          setState(() => _selectedJointNodeId = null),
                      child: Text(
                        'External',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: selectedJoint == null
                              ? CupertinoColors.white
                              : AppColors.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                  ...ga.joints.map((j) {
                    final active = selectedJoint?.nodeId == j.nodeId;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6, bottom: 8),
                      child: CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        minimumSize: Size.zero,
                        color: active ? AppColors.accent : AppColors.cardBg,
                        borderRadius: BorderRadius.circular(8),
                        onPressed: () =>
                            setState(() => _selectedJointNodeId = j.nodeId),
                        child: Text(
                          'N${j.nodeId}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: active
                                ? CupertinoColors.white
                                : AppColors.inkSecondary,
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ForcePolygonDiagramCard(
            title: selectedJoint == null
                ? 'External Force Polygon (Bow\'s Notation)'
                : 'Cremona Force Polygon — Joint N${selectedJoint.nodeId}',
            segments: selectedJoint == null
                ? ga.externalSegments
                : selectedJoint.segments,
            closureError: selectedJoint == null
                ? ga.externalClosureError
                : selectedJoint.closureError,
            units: widget.units,
            isBalanced: widget.result.equilibrium?.isBalanced ?? false,
          ),
        ],
      );
    }

    if (_method == SolutionMethod.mixed) {
      final isFrame = widget.model.mode == AnalysisMode.frame;
      final eqOk = widget.result.equilibrium?.isBalanced ?? false;
      final la = LoganGraphicalAnalysis.compute(widget.model, widget.result);
      final ma = isFrame
          ? MomentAreaAnalysis.compute(widget.model, widget.result)
          : null;
      final orthoOk = la.members.every((m) => m.orthogonalityError < 1e-10);
      final maOk = ma == null
          ? true
          : ma.members.every((m) => (m.thetaBA - m.dsmThetaBA).abs() < 1e-5);
      final ds = widget.model.staticIndeterminacy;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mixed Method Cross-Verification',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${isFrame ? 'Frame / Beam' : '2D Truss'} · Ds = ${ds >= 0 ? '+$ds' : '$ds'} · '
                  'All applicable methods unified',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _mixedBadge('DSM Equilibrium', eqOk),
                    _mixedBadge('Logan [T]', orthoOk),
                    if (isFrame)
                      _mixedBadge('Moment-Area', maOk)
                    else
                      _mixedBadge('Stress [C\']', eqOk),
                    _mixedBadge(
                      isFrame ? 'Force Polygon' : 'Cremona Joints',
                      eqOk,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (isFrame && ma != null && ma.members.isNotEmpty)
            MomentAreaDiagramCard(data: ma.members.first, units: widget.units)
          else if (la.members.isNotEmpty)
            LoganTransformDiagramCard(
              data: la.members.first,
              units: widget.units,
            ),
        ],
      );
    }

    return null;
  }

  Widget _mixedBadge(String label, bool ok) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: ok ? AppColors.successBg : AppColors.warningBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: (ok ? AppColors.success : AppColors.warning)
              .withValues(alpha: 0.3),
        ),
      ),
      child: Text(
        '$label ${ok ? '✓' : '!'}',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: ok ? AppColors.successText : AppColors.warningText,
        ),
      ),
    );
  }

  Widget _buildStepsList(SolutionReport report) {
    final diagramHeader = _buildDiagramHeader();
    final offset = diagramHeader != null ? 1 : 0;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      itemCount: report.steps.length + offset,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, idx) {
        if (diagramHeader != null && idx == 0) {
          return diagramHeader;
        }
        final step = report.steps[idx - offset];
        final stepKey = '${_method.name}_${step.number}';
        final expanded = !_collapsedSteps.contains(stepKey);
        return Container(
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CupertinoButton(
                padding: const EdgeInsets.all(14),
                onPressed: () {
                  setState(() {
                    if (expanded) {
                      _collapsedSteps.add(stepKey);
                    } else {
                      _collapsedSteps.remove(stepKey);
                    }
                  });
                },
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${step.number}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accent,
                          fontFeatures: AppTypography.tabular,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        step.title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    Icon(
                      expanded
                          ? CupertinoIcons.chevron_up
                          : CupertinoIcons.chevron_down,
                      size: 16,
                      color: AppColors.inkMuted,
                    ),
                  ],
                ),
              ),
              if (expanded) ...[
                Container(height: 1, color: AppColors.hairline),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        step.explanation,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                      if (step.formula != null && step.formula!.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accentSoft,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: AppColors.accent.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Text(
                            step.formula!,
                            style: AppTypography.mono.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.canvasBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.hairline),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Text(
                            step.body,
                            style: AppTypography.mono.copyWith(fontSize: 11.2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildFullTextView(String fullText) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.hairline),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  fullText,
                  style: AppTypography.mono.copyWith(fontSize: 11.2, height: 1.48),
                ),
              ),
            ),
          ),
        ),
        Container(
          color: AppColors.cardBg,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: SizedBox(
            width: double.infinity,
            child: CupertinoButton.filled(
              borderRadius: BorderRadius.circular(12),
              onPressed: () => _copyReport(fullText),
              child: Text(
                _copied ? 'Copied Full Solution to Clipboard ✓' : 'Copy Entire Solution Text',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
