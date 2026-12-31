/// Unified iOS Tools modal hosting the full-fledged Scientific Calculator
/// and the Nepal/Global Land Area Converter side-by-side in one clean sheet.
library;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../theme/ios_theme.dart';
import 'land_area_sheet.dart';
import 'scientific_calculator_sheet.dart';

enum _ToolTab { calculator, landArea }

class ToolsSheet extends StatefulWidget {
  const ToolsSheet({super.key, this.initialLandArea = false});
  final bool initialLandArea;

  @override
  State<ToolsSheet> createState() => _ToolsSheetState();
}

class _ToolsSheetState extends State<ToolsSheet> {
  late _ToolTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialLandArea ? _ToolTab.landArea : _ToolTab.calculator;
  }

  @override
  Widget build(BuildContext context) {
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
        middle: SizedBox(
          width: 230,
          child: CupertinoSlidingSegmentedControl<_ToolTab>(
            backgroundColor: AppColors.subtleFill,
            thumbColor: AppColors.cardBg,
            groupValue: _tab,
            children: const {
              _ToolTab.calculator: Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Calculator',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              _ToolTab.landArea: Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Land Area',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            },
            onValueChanged: (v) {
              if (v != null) setState(() => _tab = v);
            },
          ),
        ),
      ),
      child: _tab == _ToolTab.calculator
          ? const ScientificCalculatorBody()
          : const SafeArea(child: LandAreaSheet(embedded: true)),
    );
  }
}

/// Embedded body wrapper so ScientificCalculatorSheet can share its keypad seamlessly.
class ScientificCalculatorBody extends StatelessWidget {
  const ScientificCalculatorBody({super.key});

  @override
  Widget build(BuildContext context) {
    return const ScientificCalculatorSheet(embedded: true);
  }
}
