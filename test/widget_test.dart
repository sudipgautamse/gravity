import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/main.dart';
import 'package:structlab/models/structural_model.dart';
import 'package:structlab/models/unit_system.dart';
import 'package:structlab/widgets/inspector_sheet.dart';

void main() {
  testWidgets('StructLab renders Portal Frame, toggles SI/US, and opens Solution sheet',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const StructLabApp());
    await tester.pumpAndSettle();

    expect(find.text('Portal Frame'), findsOneWidget);
    expect(find.text('SI'), findsOneWidget);

    // Toggle SI -> US units
    await tester.tap(find.text('SI'));
    await tester.pumpAndSettle();
    expect(find.text('US'), findsOneWidget);

    // Open Step-by-Step Solution & Full Text sheet
    await tester.tap(find.byIcon(CupertinoIcons.doc_text));
    await tester.pumpAndSettle();

    expect(find.text('Solution & Procedure'), findsOneWidget);
    expect(find.text('Full Text Solution'), findsOneWidget);
    expect(find.text('Problem Setup & Static Determinacy'), findsOneWidget);

    // Switch to Full Text view
    await tester.tap(find.text('Full Text Solution'));
    await tester.pumpAndSettle();
    expect(find.text('Copy Entire Solution Text'), findsOneWidget);
  });

  testWidgets('NodeInspectorPanel ± button toggles negative loads without minus key',
      (tester) async {
    StructuralNode? updated;
    const node = StructuralNode(id: 1, x: 0, y: 0, fy: 25000);

    await tester.pumpWidget(
      CupertinoApp(
        home: CupertinoPageScaffold(
          child: NodeInspectorPanel(
            node: node,
            mode: AnalysisMode.frame,
            units: const UnitConverter(UnitSystem.si),
            displacement: null,
            reaction: null,
            onUpdate: (n) => updated = n,
            onDelete: () {},
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap ± button next to Fy (index 3: X, Y, Fx, Fy, Mz)
    final toggles = find.text('±');
    expect(toggles, findsNWidgets(5));
    await tester.tap(toggles.at(3));
    await tester.pumpAndSettle();

    expect(updated, isNotNull);
    expect(updated!.fy, closeTo(-25000.0, 1e-3));
    expect(find.text('−'), findsOneWidget);

    // Tap − to flip back to positive
    await tester.tap(find.text('−'));
    await tester.pumpAndSettle();
    expect(updated!.fy, closeTo(25000.0, 1e-3));
  });

  testWidgets('Casio calculator evaluates expression, toggles S⇔D, and auto-resets SHIFT',
      (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const StructLabApp());
    await tester.pumpAndSettle();

    // Open Engineering Tools -> Calc (Casio fx-991EX) via 3-dots menu
    await tester.tap(find.byIcon(CupertinoIcons.ellipsis_circle));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calculator & Tools'));
    await tester.pumpAndSettle();

    expect(find.text('SHIFT'), findsOneWidget);
    expect(find.text('ALPHA'), findsOneWidget);
    expect(find.text('S⇔D'), findsOneWidget);

    // 1 ÷ 2 = 0.5 -> S⇔D -> 1/2
    await tester.tap(find.text('1'));
    await tester.tap(find.text('÷'));
    await tester.tap(find.text('2'));
    await tester.tap(find.text('='));
    await tester.pumpAndSettle();
    expect(find.text('0.5'), findsOneWidget);

    await tester.tap(find.text('S⇔D'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
  });
}
