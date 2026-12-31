/// Summary results modal: Reactions, Displacements, Member Peaks, Equilibrium check.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import '../models/unit_system.dart';
import '../theme/ios_theme.dart';

class ResultsSheet extends StatelessWidget {
  const ResultsSheet({
    super.key,
    required this.model,
    required this.result,
    required this.units,
    required this.onOpenMember,
    required this.onOpenSolution,
  });

  final StructuralModel model;
  final AnalysisResult result;
  final UnitConverter units;
  final ValueChanged<int> onOpenMember;
  final VoidCallback onOpenSolution;

  @override
  Widget build(BuildContext context) {
    final isFrame = model.mode == AnalysisMode.frame;
    final eq = result.equilibrium;
    final sortedNodeIds = result.displacements.keys.toList()..sort();
    final sortedReactIds = result.reactions.keys.toList()..sort();
    final sortedMembers = [...model.members]
      ..sort((a, b) => a.id.compareTo(b.id));

    return CupertinoPageScaffold(
      backgroundColor: AppColors.groupedBg,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: AppColors.cardBg,
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
        middle: const Text(
          'Analysis Results',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () {
            Navigator.of(context).pop();
            onOpenSolution();
          },
          child: const Text(
            'Steps',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      child: SafeArea(
        child: !result.isSuccess
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CupertinoIcons.exclamationmark_triangle_fill,
                        size: 38,
                        color: AppColors.warning,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        result.errorMessage ?? 'Unable to solve model.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Prominent CTA for Step-by-Step Explanation & Full Text
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      Navigator.of(context).pop();
                      onOpenSolution();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF007AFF), Color(0xFF2563EB)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            CupertinoIcons.doc_text_search,
                            color: CupertinoColors.white,
                            size: 22,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'View Full Step-by-Step Solution',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: CupertinoColors.white,
                                  ),
                                ),
                                Text(
                                  'Procedure, matrices, equilibrium check & copyable text',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xE6FFFFFF),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            CupertinoIcons.chevron_right,
                            color: CupertinoColors.white,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Equilibrium verification pill
                  if (eq != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: eq.isBalanced
                            ? AppColors.successBg
                            : AppColors.warningBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: eq.isBalanced
                              ? AppColors.success.withValues(alpha: 0.35)
                              : AppColors.warning.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            eq.isBalanced
                                ? CupertinoIcons.checkmark_seal_fill
                                : CupertinoIcons.exclamationmark_circle_fill,
                            color: eq.isBalanced
                                ? AppColors.success
                                : AppColors.warning,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              eq.isBalanced
                                  ? 'Equilibrium Verified · ΣFx=${units.formatNum(units.forceFromSI(eq.residualFx), decimals: 3)}, '
                                      'ΣFy=${units.formatNum(units.forceFromSI(eq.residualFy), decimals: 3)} ${units.forceUnit}'
                                  : 'Equilibrium Residual: check model conditioning',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: eq.isBalanced
                                    ? AppColors.successText
                                    : AppColors.warningText,
                                fontFeatures: AppTypography.tabular,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),

                  _SectionCard(
                    title: 'SUPPORT REACTIONS',
                    child: Column(
                      children: sortedReactIds.map((id) {
                        final n = model.nodeById(id)!;
                        final r = result.reactions[id]!;
                        return _TableRow(
                          lead: 'N$id · ${n.support.label}',
                          values: [
                            'Rx ${units.formatNum(units.forceFromSI(r.rx), decimals: 1)}',
                            'Ry ${units.formatNum(units.forceFromSI(r.ry), decimals: 1)} ${units.forceUnit}',
                            if (isFrame && n.support.restrainRz)
                              'Mz ${units.formatNum(units.momentFromSI(r.mz), decimals: 1)} ${units.momentUnit}',
                          ],
                          accent: AppColors.reaction,
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  _SectionCard(
                    title: 'MEMBER FORCES (TAP FOR N/V/M DIAGRAMS)',
                    child: Column(
                      children: sortedMembers.map((m) {
                        final mr = result.memberResults[m.id]!;
                        final state = mr.isTension
                            ? 'T'
                            : mr.isCompression
                                ? 'C'
                                : '0';
                        final accent = mr.isTension
                            ? AppColors.tension
                            : mr.isCompression
                                ? AppColors.compression
                                : AppColors.inkSecondary;
                        return CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: () {
                            Navigator.of(context).pop();
                            onOpenMember(m.id);
                          },
                          child: _TableRow(
                            lead: '${m.displayLabel} (N${m.startNodeId}–N${m.endNodeId})',
                            values: [
                              'N ${units.formatNum(units.forceFromSI(mr.averageAxial.abs()), decimals: 1)} $state',
                              if (isFrame)
                                'Mmax ${units.formatNum(units.momentFromSI(mr.maxAbsMoment), decimals: 1)}',
                            ],
                            accent: accent,
                            showChevron: true,
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  _SectionCard(
                    title: 'NODAL DISPLACEMENTS',
                    child: Column(
                      children: sortedNodeIds.map((id) {
                        final d = result.displacements[id]!;
                        return _TableRow(
                          lead: 'Node N$id',
                          values: [
                            'ux ${units.formatNum(units.displacementFromSI(d.ux), decimals: 2)}',
                            'uy ${units.formatNum(units.displacementFromSI(d.uy), decimals: 2)} ${units.displacementUnit}',
                          ],
                          accent: AppColors.deformed,
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.inkMuted,
              ),
            ),
          ),
          Container(height: 1, color: AppColors.hairline),
          child,
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.lead,
    required this.values,
    required this.accent,
    this.showChevron = false,
  });

  final String lead;
  final List<String> values;
  final Color accent;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.hairline, width: 0.6)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              lead,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
          Expanded(
            flex: 6,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 2,
              children: values
                  .map(
                    (v) => Text(
                      v,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                        fontFeatures: AppTypography.tabular,
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          if (showChevron) ...[
            const SizedBox(width: 4),
            Icon(
              CupertinoIcons.chevron_right,
              size: 14,
              color: AppColors.inkMuted,
            ),
          ],
        ],
      ),
    );
  }
}
