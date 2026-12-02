/// Tipo de beneficio que se ofrece en el punto de venta durante la visita.
enum PromotionKind {
  promocion(
    'Promoción',
    'Oferta de venta del producto por un periodo, por ejemplo un precio especial por temporada.',
  ),
  bonificacion(
    'Bonificación',
    'Unidades gratis del mismo producto por la compra: por ejemplo, compra 10 y '
        'recibe 2 sin costo.',
  ),
  obsequio(
    'Obsequio',
    'Un artículo que no es el producto, por ejemplo un termo o un calendario.',
  );

  const PromotionKind(this.label, this.description);

  final String label;

  /// Explicación corta del tipo, para mostrar al registrarlo.
  final String description;
}

/// Promoción, bonificación u obsequio aplicado en la visita (paso 5 del proceso).
class Promotion {
  const Promotion({
    required this.kind,
    this.description = '',
    this.product,
    this.quantity,
    this.bonusQuantity,
  });

  final PromotionKind kind;

  /// Descripción libre, por ejemplo "2x1 en caja de 30 tabletas". Puede ir vacía
  /// en una bonificación, que ya se describe con sus unidades.
  final String description;

  /// Producto del catálogo al que aplica, si aplica a uno en particular.
  final String? product;

  /// Para bonificación: unidades que compra la farmacia. Para las demás: unidades
  /// ofrecidas, si la promoción las indica.
  final int? quantity;

  /// Solo para bonificación: unidades que se regalan por la compra.
  final int? bonusQuantity;

  /// Descripción sin el tipo, por ejemplo "compra 10 · bonifica 2 · ABRALIX".
  String get detail {
    final parts = <String>[
      if (description.isNotEmpty) description,
      ?product,
      if (bonusQuantity != null)
        'compra ${quantity ?? 0} · bonifica $bonusQuantity'
      else if (quantity != null)
        '$quantity unid.',
    ];
    return parts.join(' · ');
  }

  /// Texto corto para exportación, por ejemplo "Promoción: 2x1 · ABRALIX · 3 unid.".
  String get summary => '${kind.label}: $detail';
}
