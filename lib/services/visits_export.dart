import 'package:excel/excel.dart';

import '../models/pharmacy.dart';
import '../models/product_record.dart';
import '../models/transfer.dart';
import '../models/visit.dart';
import '../utils/format.dart';

/// Nombre de la hoja con las visitas.
const visitsSheetName = 'Visitas';

/// Encabezado del archivo de visitas. No incluye fotos; solo datos y textos.
const visitsHeader = <String>[
  'Fecha',
  'Llegada',
  'Salida',
  'Duración (min)',
  'Farmacia',
  'Cadena',
  'Zona',
  'Responsable de la farmacia',
  'Firmó',
  'Tiene firma',
  'Check-in',
  'Check-out',
  'Productos revisados',
  'Detalle de productos',
  'Transferencias',
  'Competencia',
  'Observaciones',
  'Capacitación realizada',
  'Registro de trayecto',
  'Puntos de trayecto',
  'Promociones',
  'Estado de la visita',
];

/// Visitas cuyo día de llegada está entre [from] y [to], ambos incluidos.
List<Visit> visitsBetween(List<Visit> visits, DateTime from, DateTime to) {
  final start = DateTime(from.year, from.month, from.day);
  final endExclusive = DateTime(to.year, to.month, to.day + 1);
  return [
    for (final visit in visits)
      if (!visit.arrival.isBefore(start) && visit.arrival.isBefore(endExclusive)) visit,
  ];
}

/// Nombre del archivo para el rango elegido, por ejemplo visitas_20261101_20261126.xlsx.
String visitsExportFileName(DateTime from, DateTime to) =>
    'visitas_${_compactDate(from)}_${_compactDate(to)}.xlsx';

String _compactDate(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

/// Genera el libro de Excel (.xlsx) con una fila por visita.
List<int> buildVisitsXlsx(
  List<Visit> visits,
  Pharmacy? Function(String pharmacyId) pharmacyOf,
) {
  final excel = Excel.createExcel();
  excel[visitsSheetName]; // Crea la hoja de visitas.
  if (excel.tables.containsKey('Sheet1')) excel.delete('Sheet1');

  excel.appendRow(visitsSheetName, [for (final h in visitsHeader) TextCellValue(h)]);
  for (final visit in visits) {
    final row = _visitRow(visit, pharmacyOf(visit.pharmacyId));
    excel.appendRow(visitsSheetName, [for (final v in row) TextCellValue(v)]);
  }
  return excel.encode() ?? <int>[];
}

List<String> _visitRow(Visit visit, Pharmacy? pharmacy) => [
      formatDate(visit.arrival),
      formatTime(visit.arrival),
      visit.departure == null ? 'No aplica' : formatTime(visit.departure!),
      visit.duration == null ? 'No aplica' : '${visit.duration!.inMinutes}',
      pharmacy?.name ?? '',
      pharmacy?.chain ?? '',
      pharmacy?.zone ?? '',
      pharmacy?.manager ?? '',
      visit.signerName,
      visit.signaturePath != null ? 'Sí' : 'No',
      visit.checkIn?.label ?? '',
      visit.checkOut?.label ?? '',
      '${visit.products.length}',
      visit.products.map(_productText).join(' | '),
      visit.transfers.map(_transferText).join(' | '),
      visit.competitors,
      visit.notes,
      visit.trainingNotes,
      visit.trackingConsent ? 'Aceptado' : 'No aceptado',
      '${visit.track.length}',
      visit.promotions.map((p) => p.summary).join(' | '),
      visit.finalized ? 'Finalizada' : 'No finalizada',
    ];

String _productText(ProductRecord r) =>
    '${r.product} (${r.units} unid.; exhibido ${_yn(r.displayed)}; '
    'precio visible ${_yn(r.priceVisible)}; producto visible ${_yn(r.productVisible)}; '
    'competencia ${_yn(r.competitionPresent)}; POP ${_yn(r.popPresent)}; '
    'agotados ${_yn(r.outOfStock)})';

String _transferText(Transfer t) =>
    '${t.product} · ${t.distributor} · ${t.quantity} unid.';

String _yn(bool value) => value ? 'Sí' : 'No';
