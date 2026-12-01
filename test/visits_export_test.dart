import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transferencista/models/pharmacy.dart';
import 'package:transferencista/models/visit.dart';
import 'package:transferencista/services/visits_export.dart';

/// Texto de una celda del Excel.
String _text(Data? cell) => (cell?.value as TextCellValue?)?.value.text ?? '';

void main() {
  final pharmacy = Pharmacy(
    id: 'p1',
    name: 'Farma "Norte"; sede',
    chain: 'Independiente',
    zone: 'Norte',
    priority: 3,
    manager: 'Ana',
  );
  final visit = Visit(
    id: 'v1',
    pharmacyId: 'p1',
    arrival: DateTime(2026, 11, 25, 10),
    departure: DateTime(2026, 11, 25, 10, 30),
    signerName: 'Ana',
    trainingNotes: 'Línea\nnueva',
    competitors: 'Marca A',
  );
  final later = Visit(
    id: 'v2',
    pharmacyId: 'p1',
    arrival: DateTime(2026, 11, 27, 9),
    departure: DateTime(2026, 11, 27, 9, 10),
  );

  test('el rango incluye los días inicial y final', () {
    final inRange = visitsBetween(
      [later, visit],
      DateTime(2026, 11, 25),
      DateTime(2026, 11, 26),
    );
    expect(inRange.map((v) => v.id), ['v1']);
  });

  test('el Excel tiene encabezado, una fila por visita y textos sin fotos', () {
    final bytes = buildVisitsXlsx([visit], (id) => id == 'p1' ? pharmacy : null);
    final sheet = Excel.decodeBytes(bytes).tables[visitsSheetName]!;

    expect(sheet.rows.length, 2);
    expect(sheet.rows[0].length, visitsHeader.length);
    expect(_text(sheet.rows[0][0]), 'Fecha');
    expect(_text(sheet.rows[0][17]), 'Capacitación realizada');
    expect(sheet.rows[0].map(_text), isNot(contains('Fotos')));

    expect(_text(sheet.rows[1][4]), 'Farma "Norte"; sede');
    expect(_text(sheet.rows[1][8]), 'Ana');
    expect(_text(sheet.rows[1][17]), 'Línea\nnueva');
    expect(_text(sheet.rows[1][15]), 'Marca A');
  });

  test('el nombre del archivo lleva el rango de fechas', () {
    expect(
      visitsExportFileName(DateTime(2026, 11, 1), DateTime(2026, 11, 26)),
      'visitas_20261101_20261126.xlsx',
    );
  });
}
