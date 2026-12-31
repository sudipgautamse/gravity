/// Step-by-step DSM procedure explanation & copyable full-text solution sheet.
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import '../models/unit_system.dart';
import '../solver/solution_report.dart';
import '../theme/ios_theme.dart';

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
  _SolutionViewMode _viewMode = _SolutionViewMode.steps;
  bool _includeMatrices = true;
  bool _copied = false;
  final Set<int> _collapsedSteps = {};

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
    final report = SolutionReportGenerator.generate(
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
                              report.subtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Detailed vs Concise toggle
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
                  const SizedBox(height: 10),
                  CupertinoSlidingSegmentedControl<_SolutionViewMode>(
                    groupValue: _viewMode,
                    children: const {
                      _SolutionViewMode.steps: Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'Step-by-Step Guide',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      _SolutionViewMode.fullText: Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          'Full Text Solution',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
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

  Widget _buildStepsList(SolutionReport report) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      itemCount: report.steps.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, idx) {
        final step = report.steps[idx];
        final expanded = !_collapsedSteps.contains(step.number);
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
                      _collapsedSteps.add(step.number);
                    } else {
                      _collapsedSteps.remove(step.number);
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
