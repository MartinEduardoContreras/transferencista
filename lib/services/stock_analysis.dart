import 'dart:math' as math;

import '../models/product_record.dart';
import '../models/visit.dart';

/// Días de cobertura que busca cubrir el pedido sugerido.
const coverageDays = 15;

/// Días desde la última visita a partir de los cuales la farmacia pide seguimiento.
const followUpDays = 7;

/// Estado de un producto en una farmacia, calculado con sus visitas finalizadas.
class ProductStock {
  const ProductStock({
    required this.product,
    required this.lastUnits,
    required this.lastDate,
    required this.outOfStock,
    this.dailyRate,
  });

  final String product;

  /// Unidades registradas en la última visita.
  final int lastUnits;
  final DateTime lastDate;

  /// Si la última visita registró agotado.
  final bool outOfStock;

  /// Venta diaria estimada. Null si hay menos de dos visitas con el producto.
  final double? dailyRate;

  bool get hasHistory => dailyRate != null;

  /// Unidades a pedir para cubrir [coverageDays]. Cero si no hace falta o no hay historial.
  int get suggestedOrder {
    final rate = dailyRate;
    if (rate == null) return 0;
    final needed = (rate * coverageDays).ceil() - lastUnits;
    return needed > 0 ? needed : 0;
  }

  /// Venta estimada por semana, para el seguimiento.
  double? get weeklyRate => dailyRate == null ? null : dailyRate! * followUpDays;
}

/// Calcula el estado de cada producto de una farmacia a partir de sus visitas.
///
/// La venta entre dos visitas consecutivas que tienen el producto es:
/// inventario de la visita anterior + pedidos registrados en esa visita − inventario de la última.
/// Si el resultado es negativo, se toma como sin venta.
List<ProductStock> analyzeStock(List<Visit> visits) {
  final finished = visits.where((v) => v.finalized).toList()
    ..sort((a, b) => a.arrival.compareTo(b.arrival));

  final products = <String>{
    for (final visit in finished)
      for (final record in visit.products) record.product,
  };

  final result = <ProductStock>[];
  for (final product in products) {
    final rows = <(Visit, ProductRecord)>[
      for (final visit in finished)
        for (final record in visit.products)
          if (record.product == product) (visit, record),
    ];
    final (lastVisit, last) = rows.last;

    double? rate;
    if (rows.length >= 2) {
      final (prevVisit, prev) = rows[rows.length - 2];
      final incoming = prevVisit.transfers
          .where((t) => t.product == product)
          .fold<int>(0, (sum, t) => sum + t.quantity);
      final sold = prev.units + incoming - last.units;
      final days = math.max(
        lastVisit.arrival.difference(prevVisit.arrival).inHours / 24,
        1.0,
      );
      rate = sold > 0 ? sold / days : 0;
    }

    result.add(ProductStock(
      product: product,
      lastUnits: last.units,
      lastDate: lastVisit.arrival,
      outOfStock: last.outOfStock,
      dailyRate: rate,
    ));
  }
  result.sort((a, b) => a.product.compareTo(b.product));
  return result;
}

/// Si la farmacia debe recibir seguimiento: su última visita finalizada fue hace
/// [followUpDays] días o más.
bool needsFollowUp(List<Visit> visits, DateTime now) {
  final finished = visits.where((v) => v.finalized).toList();
  if (finished.isEmpty) return false;
  final last = finished.map((v) => v.arrival).reduce((a, b) => a.isAfter(b) ? a : b);
  return now.difference(last).inDays >= followUpDays;
}
