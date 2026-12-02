/// Máximo de unidades que se pueden registrar en un solo campo. Evita valores
/// absurdos o desbordamientos al calcular inventarios y pedidos.
const maxUnits = 999999;

/// Mensaje cuando las unidades no están en el rango permitido.
const unitsRangeMessage = 'Escribe un número entre 1 y 999.999';
