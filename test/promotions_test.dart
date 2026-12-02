import 'package:flutter_test/flutter_test.dart';
import 'package:transferencista/data/visit_draft.dart';
import 'package:transferencista/models/geo_point.dart';
import 'package:transferencista/models/pharmacy.dart';
import 'package:transferencista/models/promotion.dart';
import 'package:transferencista/services/location_service.dart';

import 'fakes/fake_location_service.dart';

const _point = GeoPoint(latitude: 4.6, longitude: -74.1, accuracyMeters: 12);
const _alfa = Pharmacy(
  id: 'ph-001',
  name: 'Farmacia Alfa',
  chain: 'Independiente',
  zone: 'N',
  priority: 1,
);

void main() {
  test('las promociones se conservan al guardar y retomar la visita', () {
    const service = FakeLocationService(LocationResult.success(_point));
    final draft = VisitDraft(
      pharmacy: _alfa,
      arrival: DateTime(2026, 12, 1, 9),
      checkIn: _point,
      locationService: service,
    );
    draft.addPromotion(const Promotion(
      kind: PromotionKind.bonificacion,
      description: '2x1 en caja de 30 tabletas',
      product: 'CALCIMAX X 500 GR',
      quantity: 2,
    ));
    draft.addPromotion(const Promotion(
      kind: PromotionKind.obsequio,
      description: 'Termo para la farmacia',
    ));

    final restored = VisitDraft.fromJson(
      draft.toJson(),
      pharmacy: _alfa,
      locationService: service,
    );

    expect(restored.promotions, hasLength(2));
    expect(restored.promotions.first.kind, PromotionKind.bonificacion);
    expect(restored.promotions.first.product, 'CALCIMAX X 500 GR');
    expect(restored.promotions.first.quantity, 2);
    expect(restored.promotions.last.product, isNull);
    expect(restored.promotions.last.quantity, isNull);
  });

  test('el resumen de una promoción muestra tipo, descripción, producto y unidades', () {
    const promo = Promotion(
      kind: PromotionKind.promocion,
      description: '2x1',
      product: 'ABRALIX JARABE X 120 ML',
      quantity: 3,
    );
    expect(promo.summary, 'Promoción: 2x1 · ABRALIX JARABE X 120 ML · 3 unid.');
    expect(promo.detail, '2x1 · ABRALIX JARABE X 120 ML · 3 unid.');
  });

  test('la bonificación muestra lo que compra la farmacia y lo que se regala', () {
    const bonus = Promotion(
      kind: PromotionKind.bonificacion,
      product: 'CALCIMAX X 500 GR',
      quantity: 10,
      bonusQuantity: 2,
    );
    expect(bonus.summary, 'Bonificación: CALCIMAX X 500 GR · compra 10 · bonifica 2');
  });
}
