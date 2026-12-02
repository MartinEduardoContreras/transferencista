import 'package:flutter_test/flutter_test.dart';
import 'package:transferencista/data/app_repository.dart';
import 'package:transferencista/models/geo_point.dart';
import 'package:transferencista/models/pharmacy.dart';
import 'package:transferencista/models/visit.dart';

const _a = Pharmacy(id: 'a', name: 'Farmacia A', chain: 'Independiente', zone: 'N', priority: 1);
const _point = GeoPoint(latitude: 4.6, longitude: -74.1, accuracyMeters: 10);

void main() {
  final now = DateTime.now();
  final hoy = DateTime(now.year, now.month, now.day);
  final manana = DateTime(now.year, now.month, now.day + 1);

  test('una visita cerrada sin finalizar no cuenta como visitada, pero bloquea el plan', () async {
    final repo = AppRepository(
      pharmacies: const [_a],
      plans: {
        manana: ['a'],
      },
    );
    await repo.saveVisit(Visit(
      id: 'sin-finalizar',
      pharmacyId: 'a',
      arrival: manana.add(const Duration(hours: 9)),
      // Sin hora de salida: se cerró sin finalizar.
      checkIn: _point,
    ));

    final visit = repo.visits.single;
    expect(visit.finalized, isFalse);
    expect(visit.departure, isNull);
    expect(visit.duration, isNull);
    expect(repo.wasVisitedOn(_a, manana), isFalse);
    expect(repo.hasVisitRecordOn(_a, manana), isTrue);
    expect(repo.canReplacePlanOn(manana), isFalse);
  });

  test('una visita finalizada sí cuenta como visitada y tiene duración', () async {
    final repo = AppRepository(pharmacies: const [_a]);
    await repo.saveVisit(Visit(
      id: 'finalizada',
      pharmacyId: 'a',
      arrival: hoy.add(const Duration(hours: 9)),
      departure: hoy.add(const Duration(hours: 9, minutes: 25)),
      checkIn: _point,
    ));

    expect(repo.visits.single.finalized, isTrue);
    expect(repo.visits.single.duration!.inMinutes, 25);
    expect(repo.wasVisitedOn(_a, hoy), isTrue);
  });
}
