import 'package:flutter_test/flutter_test.dart';
import 'package:transferencista/data/visit_draft.dart';
import 'package:transferencista/models/geo_point.dart';
import 'package:transferencista/models/pharmacy.dart';
import 'package:transferencista/models/product_record.dart';
import 'package:transferencista/services/location_service.dart';

import 'fakes/fake_location_service.dart';

const _point = GeoPoint(latitude: 4.6, longitude: -74.1, accuracyMeters: 12);
const _alfa = Pharmacy(id: 'ph-001', name: 'Farmacia Alfa', chain: 'Independiente', zone: 'N', priority: 1);

void main() {
  test('los productos de la visita anterior aparecen en la nueva visita, sin fotos', () {
    const service = FakeLocationService(LocationResult.success(_point));
    final draft = VisitDraft(
      pharmacy: _alfa,
      arrival: DateTime(2026, 12, 2, 9),
      checkIn: _point,
      locationService: service,
    );

    draft.prefillProducts(const [
      ProductRecord(
        product: 'ABRALIX JARABE X 120 ML',
        units: 3,
        displayed: true,
        photoPath: '/fotos/vieja.jpg',
      ),
    ]);

    final record = draft.records['ABRALIX JARABE X 120 ML']!;
    expect(record.units, 3);
    expect(record.displayed, isTrue);
    expect(record.photoPath, isNull);
  });

  test('precargar no reemplaza un producto que ya se registró en la visita', () {
    const service = FakeLocationService(LocationResult.success(_point));
    final draft = VisitDraft(
      pharmacy: _alfa,
      arrival: DateTime(2026, 12, 2, 9),
      checkIn: _point,
      locationService: service,
    );
    draft.putRecord(const ProductRecord(product: 'CALCIMAX X 500 GR', units: 7));

    draft.prefillProducts(const [ProductRecord(product: 'CALCIMAX X 500 GR', units: 1)]);

    expect(draft.records['CALCIMAX X 500 GR']!.units, 7);
  });
}
