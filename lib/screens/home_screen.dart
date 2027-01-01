/// Main StructLab iOS workspace combining the interactive 2D drafting canvas,
/// live Direct Stiffness Method solver, diagram overlays, property inspector,
/// results summary, and step-by-step full-text solution viewer.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../data/presets.dart';
import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import '../models/unit_system.dart';
import '../solver/dsm_solver.dart';
import '../solver/graph_analyzer.dart';
import '../solver/math_evaluator.dart';
import '../solver/matrix_math.dart';
import '../theme/ios_theme.dart';
import '../widgets/hydraulics_sheet.dart';
import '../widgets/inspector_sheet.dart';
import '../widgets/member_detail_sheet.dart';
import '../widgets/presets_sheet.dart';
import '../widgets/results_sheet.dart';
import '../widgets/solution_sheet.dart';
import '../widgets/structure_canvas.dart';
import '../widgets/tools_sheet.dart';
import '../widgets/wall_dam_sheet.dart';

enum _AppSection {
  structure('Structure'),
  tools('Calculator & Tools'),
  hydraulics('Hydraulics'),
  wallDam('Wall / Dam');

  const _AppSection(this.label);
  final String label;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
  });

  final bool isDark;
  final VoidCallback onToggleTheme;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _AppSection _section = _AppSection.structure;
  StructuralModel _model = StructuralPresets.portalFrame();
  late AnalysisResult _result;

  UnitSystem _unitSystem = UnitSystem.si;
  EditorTool _tool = EditorTool.select;
  DiagramMode _diagramMode = DiagramMode.moment;
  bool _showReactions = true;
  bool _showLoads = true;
  final bool _showLabels = true;
  double _deformationScale = 1.0;

  int? _selectedNodeId;
  int? _selectedMemberId;
  int? _pendingStartNodeId;
  int _fitSignal = 0;
  int _zoomInSignal = 0;
  int _zoomOutSignal = 0;

  // Persistent state across Engineering Tools modal opens
  UserMathEnv _mathEnv = UserMathEnv.defaults();
  List<GraphEntry> _graphs = GraphEntry.defaults();
  AngleUnit _angleUnit = AngleUnit.deg;
  MatrixData _matrixA = const MatrixData([
    [2, 1, 0],
    [1, 3, -1],
    [0, -1, 2],
  ]);
  MatrixData _matrixB = const MatrixData([
    [1, 0, 2],
    [0, 1, 1],
    [3, -1, 0],
  ]);

  final List<StructuralModel> _undoStack = [];
  final List<StructuralModel> _redoStack = [];
  bool _movedNodeSnapshotSaved = false;

  UnitConverter get _units => UnitConverter(_unitSystem);

  @override
  void initState() {
    super.initState();
    _result = DsmSolver.solve(_model);
  }

  void _pushUndo(StructuralModel snapshot) {
    _undoStack.add(snapshot);
    if (_undoStack.length > 40) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  void _applyModelChange(
    StructuralModel next, {
    bool recordUndo = true,
    bool triggerFit = false,
  }) {
    setState(() {
      if (recordUndo) _pushUndo(_model);
      _model = next;
      // Keep diagram mode valid when switching to truss.
      if (_model.mode == AnalysisMode.truss &&
          (_diagramMode == DiagramMode.shear ||
              _diagramMode == DiagramMode.moment)) {
        _diagramMode = DiagramMode.axial;
      }
      _result = DsmSolver.solve(_model);
      if (triggerFit) _fitSignal++;
    });
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _redoStack.add(_model);
      _model = _undoStack.removeLast();
      _selectedNodeId = null;
      _selectedMemberId = null;
      _pendingStartNodeId = null;
      _result = DsmSolver.solve(_model);
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    setState(() {
      _undoStack.add(_model);
      _model = _redoStack.removeLast();
      _selectedNodeId = null;
      _selectedMemberId = null;
      _pendingStartNodeId = null;
      _result = DsmSolver.solve(_model);
    });
  }

  void _loadPreset(StructuralModel preset) {
    setState(() {
      _pushUndo(_model);
      _model = preset;
      _selectedNodeId = null;
      _selectedMemberId = null;
      _pendingStartNodeId = null;
      _tool = EditorTool.select;
      _diagramMode = preset.mode == AnalysisMode.frame
          ? DiagramMode.moment
          : DiagramMode.axial;
      _result = DsmSolver.solve(_model);
      _fitSignal++;
    });
  }

  void _toggleMode(AnalysisMode nextMode) {
    if (nextMode == _model.mode) return;
    final updatedNodes = nextMode == AnalysisMode.truss
        ? _model.nodes.map((n) {
            if (n.support == SupportType.fixed) {
              return n.copyWith(support: SupportType.pinned);
            }
            return n;
          }).toList()
        : _model.nodes;
    _applyModelChange(
      _model.copyWith(mode: nextMode, nodes: updatedNodes),
    );
  }

  void _handleSelectNode(int nodeId) {
    setState(() {
      _selectedNodeId = nodeId;
      _selectedMemberId = null;
      if (_tool == EditorTool.addMember) {
        _pendingStartNodeId = nodeId;
      }
    });
  }

  void _handleSelectMember(int memberId) {
    setState(() {
      _selectedMemberId = memberId;
      _selectedNodeId = null;
      _pendingStartNodeId = null;
    });
  }

  void _handleClearSelection() {
    setState(() {
      _selectedNodeId = null;
      _selectedMemberId = null;
      _pendingStartNodeId = null;
    });
  }

  void _handleAddNode(double xSI, double ySI) {
    final newId = _model.nextNodeId();
    final newNode = StructuralNode(id: newId, x: xSI, y: ySI);
    var nextMembers = _model.members;
    var nextPending = _pendingStartNodeId;

    if (_tool == EditorTool.addMember && _pendingStartNodeId != null) {
      final mat = _model.mode == AnalysisMode.frame
          ? MaterialPreset.steelBeam
          : MaterialPreset.steelTrussAngle;
      final memId = _model.nextMemberId();
      nextMembers = [
        ..._model.members,
        StructuralMember(
          id: memId,
          startNodeId: _pendingStartNodeId!,
          endNodeId: newId,
          modulusE: mat.modulusE,
          areaA: mat.areaA,
          inertiaI: mat.inertiaI,
        ),
      ];
      nextPending = newId;
    }

    _applyModelChange(
      _model.copyWith(
        nodes: [..._model.nodes, newNode],
        members: nextMembers,
      ),
    );
    setState(() {
      _selectedNodeId = newId;
      _selectedMemberId = null;
      _pendingStartNodeId = nextPending;
    });
  }

  void _handleConnectNodes(int startId, int endId) {
    if (startId == endId || _model.hasMemberBetween(startId, endId)) {
      setState(() => _pendingStartNodeId = endId);
      return;
    }
    final mat = _model.mode == AnalysisMode.frame
        ? MaterialPreset.steelBeam
        : MaterialPreset.steelTrussAngle;
    final memId = _model.nextMemberId();
    final m = StructuralMember(
      id: memId,
      startNodeId: startId,
      endNodeId: endId,
      modulusE: mat.modulusE,
      areaA: mat.areaA,
      inertiaI: mat.inertiaI,
    );
    _applyModelChange(_model.copyWith(members: [..._model.members, m]));
    setState(() {
      _pendingStartNodeId = endId;
      _selectedNodeId = endId;
      _selectedMemberId = null;
    });
  }

  void _handleDeleteNode(int nodeId) {
    final nextNodes = _model.nodes.where((n) => n.id != nodeId).toList();
    final nextMembers = _model.members
        .where((m) => m.startNodeId != nodeId && m.endNodeId != nodeId)
        .toList();
    _applyModelChange(_model.copyWith(nodes: nextNodes, members: nextMembers));
    setState(() {
      if (_selectedNodeId == nodeId) _selectedNodeId = null;
      if (_pendingStartNodeId == nodeId) _pendingStartNodeId = null;
    });
  }

  void _handleDeleteMember(int memberId) {
    final nextMembers = _model.members.where((m) => m.id != memberId).toList();
    _applyModelChange(_model.copyWith(members: nextMembers));
    setState(() {
      if (_selectedMemberId == memberId) _selectedMemberId = null;
    });
  }

  void _handleMoveNodeStart() {
    _movedNodeSnapshotSaved = false;
  }

  void _handleMoveNode(int nodeId, double xSI, double ySI) {
    final target = _model.nodeById(nodeId);
    if (target == null) return;
    if ((target.x - xSI).abs() < 1e-4 && (target.y - ySI).abs() < 1e-4) return;
    if (!_movedNodeSnapshotSaved) {
      _pushUndo(_model);
      _movedNodeSnapshotSaved = true;
    }
    final nextNodes = _model.nodes
        .map((n) => n.id == nodeId ? n.copyWith(x: xSI, y: ySI) : n)
        .toList();
    _applyModelChange(_model.copyWith(nodes: nextNodes), recordUndo: false);
  }

  void _updateNode(StructuralNode updated) {
    final nextNodes =
        _model.nodes.map((n) => n.id == updated.id ? updated : n).toList();
    _applyModelChange(_model.copyWith(nodes: nextNodes));
  }

  void _updateMember(StructuralMember updated) {
    final nextMembers =
        _model.members.map((m) => m.id == updated.id ? updated : m).toList();
    _applyModelChange(_model.copyWith(members: nextMembers));
  }

  void _openPresets() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: PresetsSheet(onSelect: _loadPreset),
        ),
      ),
    );
  }

  void _openSolution() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.92,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: SolutionSheet(
            model: _model,
            result: _result,
            units: _units,
          ),
        ),
      ),
    );
  }

  void _openResults() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.86,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: ResultsSheet(
            model: _model,
            result: _result,
            units: _units,
            onOpenMember: _openMemberDetail,
            onOpenSolution: _openSolution,
          ),
        ),
      ),
    );
  }

  void _openMemberDetail(int memberId) {
    final member = _model.memberById(memberId);
    final mr = _result.memberResults[memberId];
    if (member == null || mr == null) return;
    showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.88,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: MemberDetailSheet(
            member: member,
            memberResult: mr,
            mode: _model.mode,
            units: _units,
          ),
        ),
      ),
    );
  }

  void _openSectionMenu() {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetCtx) => CupertinoActionSheet(
        title: const Text(
          'gravity Modules',
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              setState(() => _section = _AppSection.structure);
            },
            child: _menuRow(
              icon: CupertinoIcons.cube_box,
              label: 'Structural Analysis',
              active: _section == _AppSection.structure,
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              setState(() => _section = _AppSection.tools);
            },
            child: _menuRow(
              icon: CupertinoIcons.number_square,
              label: 'Calculator & Tools',
              active: _section == _AppSection.tools,
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              setState(() => _section = _AppSection.hydraulics);
            },
            child: _menuRow(
              icon: CupertinoIcons.drop,
              label: 'Hydraulics',
              active: _section == _AppSection.hydraulics,
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              setState(() => _section = _AppSection.wallDam);
            },
            child: _menuRow(
              icon: CupertinoIcons.layers_alt,
              label: 'Wall / Dam Analysis',
              active: _section == _AppSection.wallDam,
            ),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              widget.onToggleTheme();
            },
            child: _menuRow(
              icon: widget.isDark
                  ? CupertinoIcons.sun_max_fill
                  : CupertinoIcons.moon_fill,
              label: widget.isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
              active: false,
              accent: widget.isDark ? AppColors.shear : AppColors.inkSecondary,
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(sheetCtx).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Widget _menuRow({
    required IconData icon,
    required String label,
    required bool active,
    Color? accent,
  }) {
    final color = active ? AppColors.accent : (accent ?? AppColors.ink);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: color,
          ),
        ),
        if (active) ...[
          const SizedBox(width: 6),
          Icon(
            CupertinoIcons.checkmark_alt,
            size: 16,
            color: AppColors.accent,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 760;
    final availableDiagrams = _model.mode == AnalysisMode.frame
        ? DiagramMode.values
        : const [DiagramMode.none, DiagramMode.axial, DiagramMode.deformed];

    final selectedNode =
        _selectedNodeId != null ? _model.nodeById(_selectedNodeId!) : null;
    final selectedMember =
        _selectedMemberId != null ? _model.memberById(_selectedMemberId!) : null;

    return CupertinoPageScaffold(
      backgroundColor: AppColors.canvasBg,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: AppColors.cardBg.withValues(alpha: 0.95),
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
        leading: _section == _AppSection.structure
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: _openPresets,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.cube_box,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 5),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: isWide ? 240 : 128),
                      child: Text(
                        _model.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    Icon(
                      CupertinoIcons.chevron_down,
                      size: 13,
                      color: AppColors.inkMuted,
                    ),
                  ],
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    switch (_section) {
                      _AppSection.tools => CupertinoIcons.number_square,
                      _AppSection.hydraulics => CupertinoIcons.drop,
                      _AppSection.wallDam => CupertinoIcons.layers_alt,
                      _AppSection.structure => CupertinoIcons.cube_box,
                    },
                    size: 18,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _section.label,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Unit toggle pill (SI / US)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              minimumSize: Size.zero,
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(8),
              onPressed: () {
                setState(() {
                  _unitSystem = _unitSystem == UnitSystem.si
                      ? UnitSystem.us
                      : UnitSystem.si;
                });
              },
              child: Text(
                _unitSystem == UnitSystem.si ? 'SI' : 'US',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.accent,
                ),
              ),
            ),
            if (_section == _AppSection.structure) ...[
              if (isWide) ...[
                const SizedBox(width: 4),
                CupertinoButton(
                  padding: const EdgeInsets.all(5),
                  minimumSize: Size.zero,
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  child: const Icon(CupertinoIcons.arrow_uturn_left, size: 17),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.all(5),
                  minimumSize: Size.zero,
                  onPressed: _redoStack.isEmpty ? null : _redo,
                  child: const Icon(CupertinoIcons.arrow_uturn_right, size: 17),
                ),
              ],
              const SizedBox(width: 5),
              // Step-by-step Solution & Full Text button (now clearly labeled on iPhone too!)
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                minimumSize: Size.zero,
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(8),
                onPressed: _openSolution,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.doc_text,
                      size: 14,
                      color: CupertinoColors.white,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Solution',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: CupertinoColors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              CupertinoButton(
                padding: const EdgeInsets.all(5),
                minimumSize: Size.zero,
                onPressed: _openResults,
                child: Icon(
                  CupertinoIcons.table,
                  size: 19,
                  color: AppColors.accent,
                ),
              ),
            ],
            const SizedBox(width: 2),
            // 3-dots module & theme menu (Analysis · Calculator · Hydraulics · Wall/Dam · Dark Mode)
            CupertinoButton(
              padding: const EdgeInsets.all(5),
              minimumSize: Size.zero,
              onPressed: _openSectionMenu,
              child: Icon(
                CupertinoIcons.ellipsis_circle,
                size: 21,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),
      child: SafeArea(
        child: IndexedStack(
          index: _section.index,
          children: [
            // 0: Structural Analysis (retains model, zoom/pan, diagrams, undo)
            Column(
              children: [
            // Fixed top diagram mode bar (never zooms or pans)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                border: Border(bottom: BorderSide(color: AppColors.hairline)),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: CupertinoSlidingSegmentedControl<DiagramMode>(
                    backgroundColor: AppColors.subtleFill,
                    thumbColor: AppColors.cardBg,
                    groupValue: availableDiagrams.contains(_diagramMode)
                        ? _diagramMode
                        : DiagramMode.none,
                    children: {
                      for (final dm in availableDiagrams)
                        dm: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Text(
                            dm.label,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: isWide ? 12.5 : 11.2,
                              fontWeight: dm == _diagramMode
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: dm == _diagramMode
                                  ? dm.accentColor
                                  : AppColors.inkSecondary,
                            ),
                          ),
                        ),
                    },
                    onValueChanged: (val) {
                      if (val != null) setState(() => _diagramMode = val);
                    },
                  ),
                ),
              ),
            ),

            // Isolated zoomable & pannable drafting paperspace
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: StructureCanvas(
                      model: _model,
                      result: _result,
                      units: _units,
                      tool: _tool,
                      diagramMode: _diagramMode,
                      showReactions: _showReactions,
                      showLoads: _showLoads,
                      showLabels: _showLabels,
                      selectedNodeId: _selectedNodeId,
                      selectedMemberId: _selectedMemberId,
                      pendingStartNodeId: _pendingStartNodeId,
                      onSelectNode: _handleSelectNode,
                      onSelectMember: _handleSelectMember,
                      onClearSelection: _handleClearSelection,
                      onAddNode: _handleAddNode,
                      onConnectNodes: _handleConnectNodes,
                      onDeleteNode: _handleDeleteNode,
                      onDeleteMember: _handleDeleteMember,
                      onMoveNode: _handleMoveNode,
                      onMoveNodeStart: _handleMoveNodeStart,
                      fitSignal: _fitSignal,
                      zoomInSignal: _zoomInSignal,
                      zoomOutSignal: _zoomOutSignal,
                      deformationScale: _deformationScale,
                    ),
                  ),

                  // Status / stability pill or quick KPI readout
                  Positioned(
                    top: 12,
                    left: 12,
                    child: _buildStatusChip(),
                  ),

                  // Right utility buttons (Mode, Loads, React, Fit, + / -)
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        _MiniTogglePill(
                          icon: _model.mode == AnalysisMode.frame
                              ? CupertinoIcons.square_grid_2x2
                              : CupertinoIcons.triangle,
                          label: _model.mode == AnalysisMode.frame
                              ? 'Frame'
                              : 'Truss',
                          active: true,
                          activeColor: _model.mode == AnalysisMode.frame
                              ? AppColors.moment
                              : AppColors.compression,
                          onTap: () => _toggleMode(
                            _model.mode == AnalysisMode.frame
                                ? AnalysisMode.truss
                                : AnalysisMode.frame,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _MiniTogglePill(
                          icon: CupertinoIcons.arrow_down_circle,
                          label: 'Loads',
                          active: _showLoads,
                          activeColor: AppColors.load,
                          onTap: () => setState(() => _showLoads = !_showLoads),
                        ),
                        const SizedBox(height: 6),
                        _MiniTogglePill(
                          icon: CupertinoIcons.arrow_up_circle,
                          label: 'React',
                          active: _showReactions,
                          activeColor: AppColors.reaction,
                          onTap: () =>
                              setState(() => _showReactions = !_showReactions),
                        ),
                        const SizedBox(height: 6),
                        _MiniTogglePill(
                          icon: CupertinoIcons.fullscreen,
                          label: 'Fit',
                          active: false,
                          activeColor: AppColors.accent,
                          onTap: () => setState(() => _fitSignal++),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              onPressed: () =>
                                  setState(() => _zoomOutSignal++),
                              child: Container(
                                width: 32,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.pillBg,
                                  borderRadius: const BorderRadius.horizontal(
                                    left: Radius.circular(8),
                                  ),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Icon(
                                  CupertinoIcons.minus,
                                  size: 14,
                                  color: AppColors.inkSecondary,
                                ),
                              ),
                            ),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              onPressed: () => setState(() => _zoomInSignal++),
                              child: Container(
                                width: 32,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.pillBg,
                                  borderRadius: const BorderRadius.horizontal(
                                    right: Radius.circular(8),
                                  ),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Icon(
                                  CupertinoIcons.plus,
                                  size: 14,
                                  color: AppColors.inkSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Deformation scale slider when Deformed overlay is active
                  if (_diagramMode == DiagramMode.deformed && _result.isSuccess)
                    Positioned(
                      bottom: 42,
                      left: 12,
                      child: Container(
                        width: 210,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.pillBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Text(
                              'Scale',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.deformed,
                              ),
                            ),
                            Expanded(
                              child: CupertinoSlider(
                                value: _deformationScale,
                                min: 0.25,
                                max: 2.5,
                                activeColor: AppColors.deformed,
                                onChanged: (v) =>
                                    setState(() => _deformationScale = v),
                              ),
                            ),
                            Text(
                              '${_deformationScale.toStringAsFixed(1)}×',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.inkSecondary,
                                fontFeatures: AppTypography.tabular,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Contextual Node/Member Inspector panel
                  if (selectedNode != null || selectedMember != null)
                    Positioned(
                      right: isWide ? 14 : 12,
                      left: isWide ? null : 12,
                      bottom: 12,
                      width: isWide ? 330 : null,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.of(context).size.height *
                              (isWide ? 0.62 : 0.44),
                        ),
                        child: selectedNode != null
                            ? NodeInspectorPanel(
                                node: selectedNode,
                                mode: _model.mode,
                                units: _units,
                                displacement: _result.isSuccess
                                    ? _result.displacements[selectedNode.id]
                                    : null,
                                reaction: _result.isSuccess
                                    ? _result.reactions[selectedNode.id]
                                    : null,
                                onUpdate: _updateNode,
                                onDelete: () =>
                                    _handleDeleteNode(selectedNode.id),
                                onClose: _handleClearSelection,
                              )
                            : MemberInspectorPanel(
                                member: selectedMember!,
                                startNode: _model
                                    .nodeById(selectedMember.startNodeId)!,
                                endNode:
                                    _model.nodeById(selectedMember.endNodeId)!,
                                mode: _model.mode,
                                units: _units,
                                memberResult: _result.isSuccess
                                    ? _result.memberResults[selectedMember.id]
                                    : null,
                                onUpdate: _updateMember,
                                onDelete: () =>
                                    _handleDeleteMember(selectedMember.id),
                                onOpenDetail: () =>
                                    _openMemberDetail(selectedMember.id),
                                onClose: _handleClearSelection,
                              ),
                      ),
                    ),
                ],
              ),
            ),

            // Fixed bottom drafting toolbar (never zooms or pans)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                border: Border(top: BorderSide(color: AppColors.hairline)),
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ...EditorTool.values.map((t) {
                        final active = _tool == t;
                        final color = t == EditorTool.delete
                            ? AppColors.danger
                            : AppColors.accent;
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: CupertinoButton(
                            padding: EdgeInsets.symmetric(
                              horizontal: isWide ? 14 : 9,
                              vertical: isWide ? 7 : 6,
                            ),
                            minimumSize: Size.zero,
                            color: active
                                ? color.withValues(alpha: 0.14)
                                : const Color(0x00000000),
                            borderRadius: BorderRadius.circular(12),
                            onPressed: () {
                              setState(() {
                                _tool = t;
                                if (t != EditorTool.addMember) {
                                  _pendingStartNodeId = null;
                                }
                              });
                            },
                            child: isWide
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        t.icon,
                                        size: 16,
                                        color: active
                                            ? color
                                            : AppColors.inkSecondary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        t.label,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: active
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: active
                                              ? color
                                              : AppColors.inkSecondary,
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        t.icon,
                                        size: 17,
                                        color: active
                                            ? color
                                            : AppColors.inkSecondary,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        t.label,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: active
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: active
                                              ? color
                                              : AppColors.inkSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        );
                      }),
                      if (!isWide) ...[
                        Container(
                          width: 1,
                          height: 24,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          color: AppColors.hairline,
                        ),
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          onPressed: _undoStack.isEmpty ? null : _undo,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.arrow_uturn_left,
                                size: 16,
                                color: _undoStack.isEmpty
                                    ? AppColors.inkMuted
                                    : AppColors.inkSecondary,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Undo',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                  color: _undoStack.isEmpty
                                      ? AppColors.inkMuted
                                      : AppColors.inkSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
              ],
            ),
            // 1: Calculator & Tools (full-page, retains Calc/Graph/Defs/Matrix/Land state)
            ToolsSheet(
              embedded: true,
              env: _mathEnv,
              graphs: _graphs,
              angleUnit: _angleUnit,
              matrixA: _matrixA,
              matrixB: _matrixB,
              onEnvChanged: (next) => setState(() => _mathEnv = next),
              onGraphsChanged: (next) => setState(() => _graphs = next),
              onAngleUnitChanged: (next) => setState(() => _angleUnit = next),
              onMatricesChanged: (a, b) => setState(() {
                _matrixA = a;
                _matrixB = b;
              }),
            ),
            // 2: Hydraulics (full-page, retains Ogee Weir & Undersluice state)
            const HydraulicsView(),
            // 3: Wall / Dam Analysis (full-page, retains Wall, Gravity, Earth & Arch state)
            const WallDamView(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChip() {
    if (!_result.isSuccess) {
      return CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _openSolution,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 260),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.warningBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: AppColors.warning.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                CupertinoIcons.exclamationmark_triangle_fill,
                size: 14,
                color: AppColors.warning,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  _result.errorMessage ?? 'Unstable model',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.warningText,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final toolHint = _tool == EditorTool.addNode
        ? 'Tap grid to place node'
        : _tool == EditorTool.addMember
            ? (_pendingStartNodeId == null
                ? 'Tap first node to connect'
                : 'Tap next node from N$_pendingStartNodeId')
            : _tool == EditorTool.delete
                ? 'Tap node or member to remove'
                : null;

    if (toolHint != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
        ),
        child: Text(
          toolHint,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: AppColors.accent,
          ),
        ),
      );
    }

    final ds = _model.staticIndeterminacy;
    final eqOk = _result.equilibrium?.isBalanced ?? false;
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: _openSolution,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.pillBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              eqOk
                  ? CupertinoIcons.checkmark_circle_fill
                  : CupertinoIcons.info_circle_fill,
              size: 13,
              color: eqOk ? AppColors.success : AppColors.warning,
            ),
            const SizedBox(width: 5),
            Text(
              'Solved · Ds=${ds >= 0 ? '+$ds' : '$ds'} · δmax ${_units.formatDisplacement(_result.maxAbsDisplacement, decimals: 2)}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                fontFeatures: AppTypography.tabular,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTogglePill extends StatelessWidget {
  const _MiniTogglePill({
    required this.icon,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: Size.zero,
      onPressed: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: active ? activeColor.withValues(alpha: 0.13) : AppColors.pillBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? activeColor.withValues(alpha: 0.45)
                : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: active ? activeColor : AppColors.inkSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: active ? activeColor : AppColors.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
