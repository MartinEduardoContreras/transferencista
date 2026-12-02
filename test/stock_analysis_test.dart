import 'package:flutter_test/flutter_test.dart';
import 'package:transferencista/models/product_record.dart';
import 'package:transferencista/models/transfer.dart';
import 'package:transferencista/models/visit.dart';
import 'package:transferencista/services/stock_analysis.dart';

Visit _visit({
  required String id,
  required DateTime arrival,
  required List<ProductRecord> products,
  List<Transfer> transfers = const [],
  bool finalized = true,
}) =>
    Visit(
      id: id,
      pharmacyId: 'a',
      arrival: arrival,
      departure: finalized ? arrival.add(const Duration(minutes: 20)) : null,
      products: products,
      transfers: transfers,
    );

void main() {
  test('la venta entre dos visitas descuenta lo que se pidió en la primera', () {
    final first = DateTime(2026, 11, 20, 9);
    final visits = [
      _visit(
        id: 'v1',
        arrival: first,
        products: const [ProductRecord(product: 'ABRALIX', units: 10)],
        transfers: const [
          Transfer(product: 'ABRALIX', distributor: 'D', quantity: 5),
        ],
      ),
      _visit(
        id: 'v2',
        arrival: first.add(const Duration(days: 10)),
        products: const [ProductRecord(product: 'ABRALIX', units: 8)],
      ),
    ];

    final stock = analyzeStock(visits).single;

    // Vendió 10 + 5 pedidos − 8 = 7 en 10 días: 0,7 por día.
    expect(stock.dailyRate, closeTo(0.7, 1e-9));
    // 15 días de cobertura = 10,5 → 11 unidades, menos 8 en inventario = 3 por pedir.
    expect(stock.suggestedOrder, 3);
  });

  test('un producto con una sola visita no tiene historial ni pedido sugerido', () {
    final visits = [
      _visit(
        id: 'v1',
        arrival: DateTime(2026, 11, 20, 9),
        products: const [ProductRecord(product: 'CALCIMAX', units: 4)],
      ),
    ];

    final stock = analyzeStock(visits).single;

    expect(stock.hasHistory, isFalse);
    expect(stock.suggestedOrder, 0);
  });

  test('las visitas sin finalizar no cuentan para el historial', () {
    final visits = [
      _visit(
        id: 'v1',
        arrival: DateTime(2026, 11, 20, 9),
        products: const [ProductRecord(product: 'CALCIMAX', units: 4)],
      ),
      _visit(
        id: 'v2',
        arrival: DateTime(2026, 11, 25, 9),
        products: const [ProductRecord(product: 'CALCIMAX', units: 1)],
        finalized: false,
      ),
    ];

    expect(analyzeStock(visits).single.hasHistory, isFalse);
  });

  test('una farmacia pide seguimiento cuando su última visita fue hace 7 días o más', () {
    final visits = [
      _visit(id: 'v1', arrival: DateTime(2026, 11, 20, 9), products: const []),
    ];

    expect(needsFollowUp(visits, DateTime(2026, 11, 26, 9)), isFalse);
    expect(needsFollowUp(visits, DateTime(2026, 11, 27, 9)), isTrue);
  });
}
