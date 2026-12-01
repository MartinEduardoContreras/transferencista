import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transferencista/screens/product_check_screen.dart';

Switch _agotados(WidgetTester tester) => tester.widget<Switch>(
      find.descendant(
        of: find.widgetWithText(SwitchListTile, 'Hay agotados'),
        matching: find.byType(Switch),
      ),
    );

void main() {
  testWidgets('hay agotados solo con 0 unidades y pone las unidades en 0', (tester) async {
    // Pantalla alta para que el interruptor "Hay agotados" quede visible sin desplazar.
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(
      home: ProductCheckScreen(product: 'ABRALIX JARABE X 120 ML'),
    ));

    // Por defecto hay 0 unidades: se puede marcar.
    expect(_agotados(tester).onChanged, isNotNull);

    await tester.tap(find.widgetWithText(SwitchListTile, 'Hay agotados'));
    await tester.pump();
    expect(_agotados(tester).value, isTrue);
    expect(find.text('0'), findsOneWidget);

    // Escribir unidades mayores a 0 desmarca "agotados".
    await tester.enterText(find.widgetWithText(TextFormField, '0'), '5');
    await tester.pump();
    expect(_agotados(tester).value, isFalse);

    // Con unidades, el interruptor queda deshabilitado.
    expect(_agotados(tester).onChanged, isNull);

    // Al volver a 0 unidades, el interruptor se habilita solo.
    await tester.enterText(find.widgetWithText(TextFormField, '5'), '0');
    await tester.pump();
    expect(_agotados(tester).onChanged, isNotNull);
  });
}
