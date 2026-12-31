/// iOS Human Interface Guidelines light & dark engineering drafting palettes.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

class AppColors {
  const AppColors._();

  static bool _isDark = false;
  static bool get isDark => _isDark;
  static void setDark(bool value) => _isDark = value;

  // Surfaces
  static Color get canvasBg =>
      _isDark ? const Color(0xFF0B1120) : const Color(0xFFF6F8FB);
  static Color get cardBg =>
      _isDark ? const Color(0xFF131C2E) : const Color(0xFFFFFFFF);
  static Color get groupedBg =>
      _isDark ? const Color(0xFF0F172A) : const Color(0xFFF2F2F7);
  static Color get pillBg =>
      _isDark ? const Color(0xEB131C2E) : const Color(0xF2FFFFFF);
  static Color get subtleFill =>
      _isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2F6);

  // Borders & grid
  static Color get border =>
      _isDark ? const Color(0xFF334155) : const Color(0xFFD8E0EA);
  static Color get hairline =>
      _isDark ? const Color(0xFF223047) : const Color(0xFFE5E9F0);
  static Color get gridMinor =>
      _isDark ? const Color(0xFF152036) : const Color(0xFFEAEFF5);
  static Color get gridMajor =>
      _isDark ? const Color(0xFF1E2E4A) : const Color(0xFFD6DFE9);
  static Color get axisLine =>
      _isDark ? const Color(0xFF354A6B) : const Color(0xFFBCC8D6);

  // Text
  static Color get ink =>
      _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
  static Color get inkSecondary =>
      _isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
  static Color get inkMuted =>
      _isDark ? const Color(0xFF7B8CA3) : const Color(0xFF94A3B8);

  // iOS System Accent
  static Color get accent =>
      _isDark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);
  static Color get accentSoft =>
      _isDark ? const Color(0x2E0A84FF) : const Color(0x1A007AFF);

  // Structural Engineering Semantic Colors
  static Color get memberInk =>
      _isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
  static Color get tension =>
      _isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  static Color get compression =>
      _isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
  static Color get shear =>
      _isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
  static Color get moment =>
      _isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED);
  static Color get deformed =>
      _isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
  static Color get load =>
      _isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48);
  static Color get reaction =>
      _isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
  static Color get support =>
      _isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
  static Color get danger =>
      _isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  static Color get success =>
      _isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);
  static Color get warning =>
      _isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

  // Tinted status banners
  static Color get successBg =>
      _isDark ? const Color(0xFF0B2920) : const Color(0xFFECFDF5);
  static Color get successText =>
      _isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46);
  static Color get warningBg =>
      _isDark ? const Color(0xFF2E210A) : const Color(0xFFFFFBEB);
  static Color get warningText =>
      _isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);
}

enum EditorTool {
  select('Select', CupertinoIcons.hand_draw),
  addNode('Node', CupertinoIcons.add_circled),
  addMember('Member', CupertinoIcons.minus),
  delete('Delete', CupertinoIcons.trash);

  const EditorTool(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum DiagramMode {
  none('Model'),
  axial('Axial N'),
  shear('Shear V'),
  moment('Moment M'),
  deformed('Deformed');

  const DiagramMode(this.label);
  final String label;

  Color get accentColor {
    switch (this) {
      case DiagramMode.none:
        return AppColors.accent;
      case DiagramMode.axial:
        return AppColors.compression;
      case DiagramMode.shear:
        return AppColors.shear;
      case DiagramMode.moment:
        return AppColors.moment;
      case DiagramMode.deformed:
        return AppColors.deformed;
    }
  }
}

class AppTypography {
  const AppTypography._();

  static const monoFamily = 'Menlo';
  static const List<String> monoFallback = [
    'SF Mono',
    'Menlo',
    'Monaco',
    'Roboto Mono',
    'Consolas',
    'monospace',
  ];

  static const tabular = [FontFeature.tabularFigures()];

  static TextStyle get mono => TextStyle(
        fontFamily: monoFamily,
        fontFamilyFallback: monoFallback,
        fontSize: 12,
        height: 1.4,
        color: AppColors.ink,
        fontFeatures: tabular,
      );

  static TextStyle get number => TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppColors.ink,
        fontFeatures: tabular,
      );
}
