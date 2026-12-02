import 'package:flutter_test/flutter_test.dart';
import 'package:transferencista/data/app_repository.dart';
import 'package:transferencista/models/geo_point.dart';
import 'package:transferencista/models/pharmacy.dart';
import 'package:transferencista/models/visit.dart';

const _a = Pharmacy(id: 'a', name: 'Farmacia A', chain: 'Independiente', zone: 'N', priority: 1);
const _b = Pharmacy(id: 'b', name: 'Farmacia B', chain: 'Independiente', zone: 'S', priority: 2);

void main() {
  final today = DateTime.now();
  final hoy = DateTime(today.year, today.month, today.day);
  final manana = DateTime(today.year, today.month, today.day + 1);
  final ayer = DateTime(today.year, today.month, today.day - 1);
  final pasado = DateTime(today.year, today.month, today.day + 2);

  test('copia el plan a los días futuros y omite los pasados', () async {
    final repo = AppRepository(
      pharmacies: const [_a, _b],
      plans: {
        hoy: ['a', 'b'],
        ayer: ['a'],
      },
    );

    final skipped = await repo.copyPlan(hoy, [manana, pasado, ayer]);

    expect(repo.planIds(manana), ['a', 'b']);
    expect(repo.planIds(pasado), ['a', 'b']);
    expect(repo.planIds(ayer), ['a']);
    expect(skipped, [ayer]);
  });

  test('no reemplaza un día que ya tiene visitas realizadas', () async {
    final repo = AppRepository(
      pharmacies: const [_a, _b],
      plans: {
        hoy: ['a', 'b'],
        manana: ['a'],
      },
      visits: [
        Visit(
          id: 'v1',
          pharmacyId: 'a',
          arrival: manana.add(const Duration(hours: 9)),
          departure: manana.add(const Duration(hours: 9, minutes: 20)),
          checkIn: const GeoPoint(latitude: 4.6, longitude: -74.1, accuracyMeters: 10),
        ),
      ],
    );

    final skipped = await repo.copyPlan(hoy, [manana, pasado]);

    expect(skipped, [manana]);
    expect(repo.planIds(manana), ['a']);
    expect(repo.planIds(pasado), ['a', 'b']);
  });
}
