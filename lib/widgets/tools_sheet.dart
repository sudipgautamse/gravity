/// Unified iOS Tools modal hosting all 5 engineering utilities:
/// Calc | Graph | Defs | Matrix | Land
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../solver/graph_analyzer.dart';
import '../solver/math_evaluator.dart';
import '../solver/matrix_math.dart';
import '../theme/ios_theme.dart';
import 'definitions_sheet.dart';
import 'graph_plotter_sheet.dart';
import 'land_area_sheet.dart';
import 'matrix_sheet.dart';
import 'scientific_calculator_sheet.dart';

enum ToolsTab {
  calc('Calc'),
  graph('Graph'),
  defs('Defs'),
  matrix('Matrix'),
  land('Land');

  const ToolsTab(this.label);
  final String label;
}

class ToolsSheet extends StatefulWidget {
  const ToolsSheet({
    super.key,
    required this.env,
    required this.graphs,
    required this.angleUnit,
    required this.matrixA,
    required this.matrixB,
    required this.onEnvChanged,
    required this.onGraphsChanged,
    required this.onAngleUnitChanged,
    required this.onMatricesChanged,
    this.initialTab = ToolsTab.calc,
    this.embedded = false,
  });

  final UserMathEnv env;
  final List<GraphEntry> graphs;
  final AngleUnit angleUnit;
  final MatrixData matrixA;
  final MatrixData matrixB;
  final ValueChanged<UserMathEnv> onEnvChanged;
  final ValueChanged<List<GraphEntry>> onGraphsChanged;
  final ValueChanged<AngleUnit> onAngleUnitChanged;
  final void Function(MatrixData a, MatrixData b) onMatricesChanged;
  final ToolsTab initialTab;
  final bool embedded;

  @override
  State<ToolsSheet> createState() => _ToolsSheetState();
}

class _ToolsSheetState extends State<ToolsSheet> {
  late ToolsTab _tab;
  late UserMathEnv _env;
  late List<GraphEntry> _graphs;
  late AngleUnit _angleUnit;
  late MatrixData _matrixA;
  late MatrixData _matrixB;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _env = widget.env;
    _graphs = widget.graphs;
    _angleUnit = widget.angleUnit;
    _matrixA = widget.matrixA;
    _matrixB = widget.matrixB;
  }

  void _updateEnv(UserMathEnv next) {
    setState(() => _env = next);
    widget.onEnvChanged(next);
  }

  void _updateGraphs(List<GraphEntry> next) {
    setState(() => _graphs = next);
    widget.onGraphsChanged(next);
  }

  void _updateAngleUnit(AngleUnit next) {
    setState(() => _angleUnit = next);
    widget.onAngleUnitChanged(next);
  }

  void _updateMatrices(MatrixData a, MatrixData b) {
    setState(() {
      _matrixA = a;
      _matrixB = b;
    });
    widget.onMatricesChanged(a, b);
  }

  void _plotFromDefs(String expr) {
    final nextId = _graphs.isEmpty
        ? 1
        : _graphs.map((g) => g.id).reduce((a, b) => a > b ? a : b) + 1;
    final next = [
      ..._graphs,
      GraphEntry(
        id: nextId,
        expression: expr,
        colorIndex: _graphs.length,
      ),
    ];
    _updateGraphs(next);
    setState(() => _tab = ToolsTab.graph);
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        // Fixed 5-tab selector bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            border: Border(bottom: BorderSide(color: AppColors.hairline)),
          ),
          child: CupertinoSlidingSegmentedControl<ToolsTab>(
            backgroundColor: AppColors.subtleFill,
            thumbColor: AppColors.cardBg,
            groupValue: _tab,
            children: {
              for (final t in ToolsTab.values)
                t: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(
                    t.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: t == _tab ? FontWeight.w700 : FontWeight.w500,
                      color: t == _tab
                          ? AppColors.accent
                          : AppColors.inkSecondary,
                    ),
                  ),
                ),
            },
            onValueChanged: (v) {
              if (v != null) setState(() => _tab = v);
            },
          ),
        ),
        // IndexedStack keeps every sub-tool mounted so expressions, graphs,
        // user definitions, matrices, and land conversions are always retained.
        Expanded(
          child: IndexedStack(
            index: _tab.index,
            children: [
              ScientificCalculatorSheet(
                embedded: true,
                env: _env,
                angleUnit: _angleUnit,
                onAngleUnitChanged: _updateAngleUnit,
              ),
              GraphPlotterSheet(
                graphs: _graphs,
                env: _env,
                angleUnit: _angleUnit,
                onGraphsChanged: _updateGraphs,
              ),
              DefinitionsSheet(
                env: _env,
                angleUnit: _angleUnit,
                onEnvChanged: _updateEnv,
                onPlotFunction: _plotFromDefs,
              ),
              MatrixSheet(
                matrixA: _matrixA,
                matrixB: _matrixB,
                onChanged: _updateMatrices,
              ),
              const LandAreaSheet(embedded: true),
            ],
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return ColoredBox(
        color: AppColors.groupedBg,
        child: body,
      );
    }

    return CupertinoPageScaffold(
      backgroundColor: AppColors.groupedBg,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: AppColors.cardBg,
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
        middle: const Text(
          'Engineering Tools',
          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
        ),
      ),
      child: SafeArea(child: body),
    );
  }
}
