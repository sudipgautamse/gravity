/// Modal iOS sheet for loading preset 2D trusses/frames or starting blank.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../data/presets.dart';
import '../models/structural_model.dart';
import '../theme/ios_theme.dart';

class PresetsSheet extends StatelessWidget {
  const PresetsSheet({super.key, required this.onSelect});

  final ValueChanged<StructuralModel> onSelect;

  @override
  Widget build(BuildContext context) {
    final presets = StructuralPresets.all();
    final frames = presets.where((p) => p.mode == AnalysisMode.frame).toList();
    final trusses = presets.where((p) => p.mode == AnalysisMode.truss).toList();

    return CupertinoPageScaffold(
      backgroundColor: AppColors.groupedBg,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: AppColors.cardBg,
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
        middle: const Text(
          'Models & Presets',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Header('START BLANK'),
            Row(
              children: [
                Expanded(
                  child: _BlankCard(
                    title: 'New 2D Frame',
                    subtitle: 'Rigid joints · N, V, M',
                    icon: CupertinoIcons.square_grid_2x2,
                    color: AppColors.moment,
                    onTap: () {
                      onSelect(StructuralPresets.blank(AnalysisMode.frame));
                      Navigator.of(context).pop();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BlankCard(
                    title: 'New 2D Truss',
                    subtitle: 'Pinned joints · Axial',
                    icon: CupertinoIcons.triangle,
                    color: AppColors.compression,
                    onTap: () {
                      onSelect(StructuralPresets.blank(AnalysisMode.truss));
                      Navigator.of(context).pop();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _Header('2D FRAMES & BEAMS'),
            ...frames.map(
              (m) => _PresetTile(
                model: m,
                accentColor: AppColors.moment,
                onTap: () {
                  onSelect(m);
                  Navigator.of(context).pop();
                },
              ),
            ),
            const SizedBox(height: 14),
            _Header('2D TRUSSES'),
            ...trusses.map(
              (m) => _PresetTile(
                model: m,
                accentColor: AppColors.compression,
                onTap: () {
                  onSelect(m);
                  Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: AppColors.inkMuted,
        ),
      ),
    );
  }
}

class _BlankCard extends StatelessWidget {
  const _BlankCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: color),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.model,
    required this.accentColor,
    required this.onTap,
  });

  final StructuralModel model;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ds = model.staticIndeterminacy;
    final dsLabel = ds == 0 ? 'Det.' : 'Ind. +$ds';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 36,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          model.name,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            '${model.nodes.length}J · ${model.members.length}M · $dsLabel',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      model.description,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                CupertinoIcons.chevron_right,
                size: 16,
                color: AppColors.inkMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
