/// iOS-styled property inspector for editing selected nodes and members.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../models/analysis_result.dart';
import '../models/structural_model.dart';
import '../models/unit_system.dart';
import '../theme/ios_theme.dart';

class NodeInspectorPanel extends StatefulWidget {
  const NodeInspectorPanel({
    super.key,
    required this.node,
    required this.mode,
    required this.units,
    required this.displacement,
    required this.reaction,
    required this.onUpdate,
    required this.onDelete,
    required this.onClose,
  });

  final StructuralNode node;
  final AnalysisMode mode;
  final UnitConverter units;
  final NodalDisplacement? displacement;
  final SupportReaction? reaction;
  final ValueChanged<StructuralNode> onUpdate;
  final VoidCallback onDelete;
  final VoidCallback onClose;

  @override
  State<NodeInspectorPanel> createState() => _NodeInspectorPanelState();
}

class _NodeInspectorPanelState extends State<NodeInspectorPanel> {
  late TextEditingController _xCtrl;
  late TextEditingController _yCtrl;
  late TextEditingController _fxCtrl;
  late TextEditingController _fyCtrl;
  late TextEditingController _mzCtrl;

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  void _initControllers() {
    final u = widget.units;
    final n = widget.node;
    _xCtrl = TextEditingController(text: u.formatNum(u.lengthFromSI(n.x)));
    _yCtrl = TextEditingController(text: u.formatNum(u.lengthFromSI(n.y)));
    _fxCtrl = TextEditingController(text: u.formatNum(u.forceFromSI(n.fx)));
    _fyCtrl = TextEditingController(text: u.formatNum(u.forceFromSI(n.fy)));
    _mzCtrl = TextEditingController(text: u.formatNum(u.momentFromSI(n.mz)));
  }

  @override
  void didUpdateWidget(covariant NodeInspectorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.id != widget.node.id ||
        oldWidget.units.system != widget.units.system) {
      _syncControllers();
    }
  }

  void _syncControllers() {
    final u = widget.units;
    final n = widget.node;
    _xCtrl.text = u.formatNum(u.lengthFromSI(n.x));
    _yCtrl.text = u.formatNum(u.lengthFromSI(n.y));
    _fxCtrl.text = u.formatNum(u.forceFromSI(n.fx));
    _fyCtrl.text = u.formatNum(u.forceFromSI(n.fy));
    _mzCtrl.text = u.formatNum(u.momentFromSI(n.mz));
  }

  @override
  void dispose() {
    _xCtrl.dispose();
    _yCtrl.dispose();
    _fxCtrl.dispose();
    _fyCtrl.dispose();
    _mzCtrl.dispose();
    super.dispose();
  }

  void _apply() {
    final u = widget.units;
    final x = double.tryParse(_xCtrl.text.trim());
    final y = double.tryParse(_yCtrl.text.trim());
    final fx = double.tryParse(_fxCtrl.text.trim());
    final fy = double.tryParse(_fyCtrl.text.trim());
    final mz = double.tryParse(_mzCtrl.text.trim());

    widget.onUpdate(
      widget.node.copyWith(
        x: x != null ? u.lengthToSI(x) : widget.node.x,
        y: y != null ? u.lengthToSI(y) : widget.node.y,
        fx: fx != null ? u.forceToSI(fx) : widget.node.fx,
        fy: fy != null ? u.forceToSI(fy) : widget.node.fy,
        mz: mz != null ? u.momentToSI(mz) : widget.node.mz,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    final u = widget.units;
    final isFrame = widget.mode == AnalysisMode.frame;
    final availableSupports = isFrame
        ? SupportType.values
        : const [
            SupportType.none,
            SupportType.pinned,
            SupportType.rollerX,
            SupportType.rollerY,
          ];

    return _InspectorContainer(
      title: 'Node N${n.id}',
      subtitle: '(${u.formatLength(n.x)}, ${u.formatLength(n.y)})',
      onClose: widget.onClose,
      onDelete: widget.onDelete,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionLabel('COORDINATES'),
          Row(
            children: [
              Expanded(
                child: _NumericField(
                  label: 'X (${u.lengthUnit})',
                  controller: _xCtrl,
                  onSubmitted: _apply,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NumericField(
                  label: 'Y (${u.lengthUnit})',
                  controller: _yCtrl,
                  onSubmitted: _apply,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionLabel('SUPPORT RESTRAINT'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: availableSupports.map((sup) {
              final selected = n.support == sup;
              return CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                color: selected ? AppColors.accent : AppColors.subtleFill,
                borderRadius: BorderRadius.circular(8),
                onPressed: () => widget.onUpdate(n.copyWith(support: sup)),
                child: Text(
                  sup.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? CupertinoColors.white : AppColors.ink,
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          _SectionLabel('NODAL LOADS (+right, +up, +CCW · tap ± for −)'),
          Row(
            children: [
              Expanded(
                child: _NumericField(
                  label: 'Fx (${u.forceUnit})',
                  controller: _fxCtrl,
                  onSubmitted: _apply,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NumericField(
                  label: 'Fy (${u.forceUnit})',
                  controller: _fyCtrl,
                  onSubmitted: _apply,
                ),
              ),
              if (isFrame) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _NumericField(
                    label: 'Mz (${u.momentUnit})',
                    controller: _mzCtrl,
                    onSubmitted: _apply,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 8),
            color: AppColors.accentSoft,
            borderRadius: BorderRadius.circular(10),
            onPressed: _apply,
            child: Text(
              'Apply Node Changes',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.accent,
              ),
            ),
          ),
          if (widget.displacement != null || widget.reaction != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.canvasBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.displacement != null) ...[
                    _ResultRow(
                      'ux',
                      u.formatDisplacement(widget.displacement!.ux),
                    ),
                    _ResultRow(
                      'uy',
                      u.formatDisplacement(widget.displacement!.uy),
                    ),
                    if (isFrame)
                      _ResultRow(
                        'θz',
                        u.formatRotation(widget.displacement!.rz),
                      ),
                  ],
                  if (widget.reaction != null) ...[
                    const SizedBox(height: 4),
                    _ResultRow(
                      'Rx',
                      u.formatForce(widget.reaction!.rx),
                      color: AppColors.reaction,
                    ),
                    _ResultRow(
                      'Ry',
                      u.formatForce(widget.reaction!.ry),
                      color: AppColors.reaction,
                    ),
                    if (isFrame && n.support.restrainRz)
                      _ResultRow(
                        'Mz',
                        u.formatMoment(widget.reaction!.mz),
                        color: AppColors.reaction,
                      ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class MemberInspectorPanel extends StatefulWidget {
  const MemberInspectorPanel({
    super.key,
    required this.member,
    required this.startNode,
    required this.endNode,
    required this.mode,
    required this.units,
    required this.memberResult,
    required this.onUpdate,
    required this.onDelete,
    required this.onOpenDetail,
    required this.onClose,
  });

  final StructuralMember member;
  final StructuralNode startNode;
  final StructuralNode endNode;
  final AnalysisMode mode;
  final UnitConverter units;
  final MemberResult? memberResult;
  final ValueChanged<StructuralMember> onUpdate;
  final VoidCallback onDelete;
  final VoidCallback onOpenDetail;
  final VoidCallback onClose;

  @override
  State<MemberInspectorPanel> createState() => _MemberInspectorPanelState();
}

class _MemberInspectorPanelState extends State<MemberInspectorPanel> {
  late TextEditingController _eCtrl;
  late TextEditingController _aCtrl;
  late TextEditingController _iCtrl;
  late TextEditingController _wyCtrl;
  late TextEditingController _pyCtrl;
  late double _aRatio;

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  void _initControllers() {
    final u = widget.units;
    final m = widget.member;
    _eCtrl = TextEditingController(text: u.formatNum(u.modulusFromSI(m.modulusE), decimals: 1));
    _aCtrl = TextEditingController(text: u.formatNum(u.areaFromSI(m.areaA), decimals: 2));
    _iCtrl = TextEditingController(text: u.formatNum(u.inertiaFromSI(m.inertiaI), decimals: 1));
    _wyCtrl = TextEditingController(
      text: u.formatNum(u.distributedLoadFromSI(m.udl.wy), decimals: 2),
    );
    _pyCtrl = TextEditingController(
      text: u.formatNum(u.forceFromSI(m.pointLoad?.py ?? 0.0), decimals: 2),
    );
    _aRatio = m.pointLoad?.aRatio ?? 0.5;
  }

  @override
  void didUpdateWidget(covariant MemberInspectorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.member.id != widget.member.id ||
        oldWidget.units.system != widget.units.system) {
      _syncControllers();
    }
  }

  void _syncControllers() {
    final u = widget.units;
    final m = widget.member;
    _eCtrl.text = u.formatNum(u.modulusFromSI(m.modulusE), decimals: 1);
    _aCtrl.text = u.formatNum(u.areaFromSI(m.areaA), decimals: 2);
    _iCtrl.text = u.formatNum(u.inertiaFromSI(m.inertiaI), decimals: 1);
    _wyCtrl.text = u.formatNum(u.distributedLoadFromSI(m.udl.wy), decimals: 2);
    _pyCtrl.text = u.formatNum(u.forceFromSI(m.pointLoad?.py ?? 0.0), decimals: 2);
    _aRatio = m.pointLoad?.aRatio ?? 0.5;
  }

  @override
  void dispose() {
    _eCtrl.dispose();
    _aCtrl.dispose();
    _iCtrl.dispose();
    _wyCtrl.dispose();
    _pyCtrl.dispose();
    super.dispose();
  }

  void _apply() {
    final u = widget.units;
    final m = widget.member;
    final e = double.tryParse(_eCtrl.text.trim());
    final a = double.tryParse(_aCtrl.text.trim());
    final iz = double.tryParse(_iCtrl.text.trim());
    final wy = double.tryParse(_wyCtrl.text.trim());
    final py = double.tryParse(_pyCtrl.text.trim());

    final pySI = py != null ? u.forceToSI(py) : (m.pointLoad?.py ?? 0.0);
    final clearPt = pySI.abs() < 1e-6;

    widget.onUpdate(
      m.copyWith(
        modulusE: (e != null && e > 0) ? u.modulusToSI(e) : m.modulusE,
        areaA: (a != null && a > 0) ? u.areaToSI(a) : m.areaA,
        inertiaI: (iz != null && iz > 0) ? u.inertiaToSI(iz) : m.inertiaI,
        udl: MemberDistributedLoad(
          wx: m.udl.wx,
          wy: wy != null ? u.distributedLoadToSI(wy) : m.udl.wy,
        ),
        pointLoad: clearPt ? null : MemberPointLoad(aRatio: _aRatio, py: pySI),
        clearPointLoad: clearPt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    final u = widget.units;
    final isFrame = widget.mode == AnalysisMode.frame;
    final mr = widget.memberResult;

    return _InspectorContainer(
      title: 'Member ${m.displayLabel}',
      subtitle:
          'N${m.startNodeId} → N${m.endNodeId}${mr != null ? ' · L = ${u.formatLength(mr.length)}' : ''}',
      onClose: widget.onClose,
      onDelete: widget.onDelete,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionLabel('QUICK SECTION PRESETS'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: MaterialPreset.all.map((preset) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    color: AppColors.subtleFill,
                    borderRadius: BorderRadius.circular(8),
                    onPressed: () {
                      final updated = m.copyWith(
                        modulusE: preset.modulusE,
                        areaA: preset.areaA,
                        inertiaI: preset.inertiaI,
                      );
                      widget.onUpdate(updated);
                      _eCtrl.text = u.formatNum(u.modulusFromSI(preset.modulusE), decimals: 1);
                      _aCtrl.text = u.formatNum(u.areaFromSI(preset.areaA), decimals: 2);
                      _iCtrl.text = u.formatNum(u.inertiaFromSI(preset.inertiaI), decimals: 1);
                    },
                    child: Text(
                      preset.shortName,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          _SectionLabel('MATERIAL & SECTION'),
          Row(
            children: [
              Expanded(
                child: _NumericField(
                  label: 'E (${u.modulusUnit})',
                  controller: _eCtrl,
                  onSubmitted: _apply,
                  allowNegative: false,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NumericField(
                  label: 'A (${u.areaUnit})',
                  controller: _aCtrl,
                  onSubmitted: _apply,
                  allowNegative: false,
                ),
              ),
              if (isFrame) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _NumericField(
                    label: 'I (${u.inertiaUnit})',
                    controller: _iCtrl,
                    onSubmitted: _apply,
                    allowNegative: false,
                  ),
                ),
              ],
            ],
          ),
          if (isFrame) ...[
            const SizedBox(height: 12),
            _SectionLabel('MEMBER LOADS (LOCAL +y\' · tap ± for −)'),
            Row(
              children: [
                Expanded(
                  child: _NumericField(
                    label: 'UDL wy (${u.distributedLoadUnit})',
                    controller: _wyCtrl,
                    onSubmitted: _apply,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _NumericField(
                    label: 'Point Py (${u.forceUnit})',
                    controller: _pyCtrl,
                    onSubmitted: _apply,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Point pos: ${(_aRatio * 100).round()}%',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkSecondary,
                    fontFeatures: AppTypography.tabular,
                  ),
                ),
                Expanded(
                  child: CupertinoSlider(
                    value: _aRatio,
                    min: 0.1,
                    max: 0.9,
                    onChanged: (v) => setState(() => _aRatio = v),
                    onChangeEnd: (_) => _apply(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _SectionLabel('INTERNAL HINGE (MOMENT RELEASE)'),
            Row(
              children: [
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    minimumSize: Size.zero,
                    color: m.releaseStartMoment
                        ? AppColors.moment.withValues(alpha: 0.16)
                        : AppColors.subtleFill,
                    borderRadius: BorderRadius.circular(8),
                    onPressed: () => widget.onUpdate(
                      m.copyWith(releaseStartMoment: !m.releaseStartMoment),
                    ),
                    child: Text(
                      m.releaseStartMoment
                          ? 'Hinge @ N${m.startNodeId} ✓'
                          : 'Pin @ N${m.startNodeId}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: m.releaseStartMoment
                            ? AppColors.moment
                            : AppColors.inkSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    minimumSize: Size.zero,
                    color: m.releaseEndMoment
                        ? AppColors.moment.withValues(alpha: 0.16)
                        : AppColors.subtleFill,
                    borderRadius: BorderRadius.circular(8),
                    onPressed: () => widget.onUpdate(
                      m.copyWith(releaseEndMoment: !m.releaseEndMoment),
                    ),
                    child: Text(
                      m.releaseEndMoment
                          ? 'Hinge @ N${m.endNodeId} ✓'
                          : 'Pin @ N${m.endNodeId}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: m.releaseEndMoment
                            ? AppColors.moment
                            : AppColors.inkSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: CupertinoButton(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  color: AppColors.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                  onPressed: _apply,
                  child: Text(
                    'Apply Changes',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ),
              if (mr != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(10),
                    onPressed: widget.onOpenDetail,
                    child: const Text(
                      'N/V/M Diagrams',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CupertinoColors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (mr != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.canvasBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.hairline),
              ),
              child: Column(
                children: [
                  _ResultRow(
                    mr.isTension
                        ? 'Axial (Tension)'
                        : mr.isCompression
                            ? 'Axial (Compression)'
                            : 'Axial',
                    u.formatForce(mr.averageAxial),
                    color: mr.isTension
                        ? AppColors.tension
                        : mr.isCompression
                            ? AppColors.compression
                            : AppColors.inkSecondary,
                  ),
                  if (isFrame) ...[
                    _ResultRow(
                      '|V| max',
                      u.formatForce(mr.maxAbsShear),
                      color: AppColors.shear,
                    ),
                    _ResultRow(
                      'M+ / M−',
                      '${u.formatNum(u.momentFromSI(mr.maxPositiveMoment), decimals: 1)} / '
                          '${u.formatNum(u.momentFromSI(mr.maxNegativeMoment), decimals: 1)} ${u.momentUnit}',
                      color: AppColors.moment,
                    ),
                    _ResultRow(
                      'δ max',
                      u.formatDisplacement(mr.maxTransverseDeflection),
                      color: AppColors.deformed,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InspectorContainer extends StatelessWidget {
  const _InspectorContainer({
    required this.title,
    required this.subtitle,
    required this.onClose,
    required this.onDelete,
    required this.child,
  });

  final String title;
  final String subtitle;
  final VoidCallback onClose;
  final VoidCallback onDelete;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x180F172A),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.inkSecondary,
                          fontFeatures: AppTypography.tabular,
                        ),
                      ),
                    ],
                  ),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.all(6),
                  minimumSize: Size.zero,
                  onPressed: onDelete,
                  child: Icon(
                    CupertinoIcons.trash,
                    size: 18,
                    color: AppColors.danger,
                  ),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.all(6),
                  minimumSize: Size.zero,
                  onPressed: onClose,
                  child: Icon(
                    CupertinoIcons.xmark_circle_fill,
                    size: 20,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: AppColors.hairline),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AppColors.inkMuted,
        ),
      ),
    );
  }
}

class _NumericField extends StatelessWidget {
  const _NumericField({
    required this.label,
    required this.controller,
    required this.onSubmitted,
    this.allowNegative = true,
  });

  final String label;
  final TextEditingController controller;
  final VoidCallback onSubmitted;
  final bool allowNegative;

  void _toggleSign() {
    final raw = controller.text.trim();
    String next;
    if (raw.startsWith('-')) {
      next = raw.substring(1);
    } else if (raw.isEmpty || raw == '0' || raw == '0.0' || raw == '0.00') {
      next = '-';
    } else {
      next = '-$raw';
    }
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    if (double.tryParse(next) != null) {
      onSubmitted();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: AppColors.inkSecondary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final isNegative = value.text.trim().startsWith('-');
            return CupertinoTextField(
              controller: controller,
              keyboardType: TextInputType.numberWithOptions(
                signed: allowNegative,
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              prefix: allowNegative
                  ? CupertinoButton(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      onPressed: _toggleSign,
                      child: Container(
                        width: 24,
                        height: 28,
                        margin: const EdgeInsets.only(left: 3),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isNegative
                              ? AppColors.load.withValues(alpha: 0.14)
                              : AppColors.subtleFill,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isNegative ? '−' : '±',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: isNegative
                                ? AppColors.load
                                : AppColors.accent,
                          ),
                        ),
                      ),
                    )
                  : null,
              padding: EdgeInsets.symmetric(
                horizontal: allowNegative ? 6 : 8,
                vertical: 7,
              ),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
                fontFeatures: AppTypography.tabular,
              ),
              decoration: BoxDecoration(
                color: AppColors.canvasBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isNegative
                      ? AppColors.load.withValues(alpha: 0.45)
                      : AppColors.border,
                ),
              ),
              onSubmitted: (_) => onSubmitted(),
            );
          },
        ),
      ],
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow(this.label, this.value, {this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.inkSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color ?? AppColors.ink,
              fontFeatures: AppTypography.tabular,
            ),
          ),
        ],
      ),
    );
  }
}
