import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:transferencista/data/app_repository.dart';
import 'package:transferencista/data/local_store.dart';
import 'package:transferencista/data/visit_draft.dart';
import 'package:transferencista/models/geo_point.dart';
import 'package:transferencista/models/pharmacy.dart';
import 'package:transferencista/models/product_record.dart';
import 'package:transferencista/models/transfer.dart';
import 'package:transferencista/services/location_service.dart';

import 'fakes/fake_location_service.dart';

const _point = GeoPoint(latitude: 4.6, longitude: -74.1, accuracyMeters: 12);
const _alfa = Pharmacy(
  id: 'ph-001',
  name: 'Farmacia Alfa',
  chain: 'Independiente',
  zone: 'N',
  priority: 1,
  manager: 'Ana',
);

void main() {
  test('la visita en ejecución sobrevive a cerrar y abrir la app', () async {
    const service = FakeLocationService(LocationResult.success(_point));
    final store = MemoryStore();

    // Primera ejecución: la visita está en curso y tiene datos capturados.
    final first = await AppRepository.open(store, locationService: service);
    await first.addPharmacy(_alfa);
    final draft = VisitDraft(
      pharmacy: _alfa,
      arrival: DateTime(2026, 12, 1, 9, 15),
      checkIn: _point,
      locationService: service,
    );
    first.beginVisit(draft);
    draft.putRecord(const ProductRecord(product: 'ABRALIX JARABE X 120 ML', units: 3));
    draft.addTransfers(const [
      Transfer(product: 'ABRALIX JARABE X 120 ML', distributor: 'DISTRIBUIDOR', quantity: 2),
    ]);
    draft.notes.text = 'Pidió más material';
    draft.signature.startStroke(const ui.Offset(0.1, 0.2));
    draft.signature.addPoint(const ui.Offset(0.5, 0.6));
    await first.pendingWrites;

    // Segunda ejecución: se vuelve a abrir el repositorio desde el mismo almacenamiento.
    final second = await AppRepository.open(store, locationService: service);
    final restored = second.activeVisitFor(_alfa);
    expect(restored, isNotNull);
    expect(restored!.arrival, DateTime(2026, 12, 1, 9, 15));
    expect(restored.records['ABRALIX JARABE X 120 ML']?.units, 3);
    expect(restored.transfers.single.quantity, 2);
    expect(restored.notes.text, 'Pidió más material');
    expect(restored.signature.strokes.single, hasLength(2));
  });

  test('al finalizar o descartar, la visita en ejecución deja de guardarse', () async {
    const service = FakeLocationService(LocationResult.success(_point));
    final store = MemoryStore();
    final repo = await AppRepository.open(store, locationService: service);
    await repo.addPharmacy(_alfa);
    repo.beginVisit(VisitDraft(
      pharmacy: _alfa,
      arrival: DateTime(2026, 12, 1, 9),
      checkIn: _point,
      locationService: service,
    ));
    await repo.pendingWrites;
    repo.discardActiveVisit();
    await repo.pendingWrites;

    final reopened = await AppRepository.open(store, locationService: service);
    expect(reopened.activeVisit, isNull);
  });
}
