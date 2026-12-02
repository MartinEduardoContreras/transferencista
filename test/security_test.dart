import 'package:flutter_test/flutter_test.dart';
import 'package:transferencista/data/app_repository.dart';
import 'package:transferencista/data/local_store.dart';
import 'package:transferencista/models/geo_point.dart';
import 'package:transferencista/models/pharmacy.dart';
import 'package:transferencista/services/location_service.dart';
import 'package:transferencista/utils/limits.dart';

import 'fakes/fake_location_service.dart';

const _alfa = Pharmacy(id: 'a', name: 'Farmacia Alfa', chain: 'Independiente', zone: 'N', priority: 1);
const _service = FakeLocationService(LocationResult.success(GeoPoint(latitude: 4.6, longitude: -74.1, accuracyMeters: 10)));

void main() {
  test('una visita en curso dañada no impide abrir la app y se descarta', () async {
    final store = MemoryStore();
    // Datos incompletos o con tipos incorrectos, como si se hubieran dañado.
    await store.saveActiveVisit({
      'pharmacy_id': 'a',
      'arrival_ms': 'no es una fecha',
      'check_in': null,
    });
    await store.savePharmacy(_alfa);

    final repo = await AppRepository.open(store, locationService: _service);

    expect(repo.activeVisit, isNull);
    expect(repo.pharmacies.single.id, 'a');
    expect((await store.loadSnapshot()).activeVisit, isNull);
  });

  test('el máximo de unidades está definido y es razonable', () {
    expect(maxUnits, 999999);
    expect(unitsRangeMessage, contains('999.999'));
  });
}
