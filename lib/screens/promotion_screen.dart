import 'package:material_ui/material_ui.dart';

import '../models/promotion.dart';
import '../utils/limits.dart';
import '../widgets/brand_app_bar.dart';

/// Registra una promoción, bonificación u obsequio ofrecido en la visita.
/// Devuelve el [Promotion] al guardar.
class PromotionScreen extends StatefulWidget {
  const PromotionScreen({super.key, required this.catalog});

  final List<String> catalog;

  @override
  State<PromotionScreen> createState() => _PromotionScreenState();
}

class _PromotionScreenState extends State<PromotionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _quantity = TextEditingController();
  final _bonusQuantity = TextEditingController();
  PromotionKind _kind = PromotionKind.promocion;
  String? _product;

  bool get _isBonus => _kind == PromotionKind.bonificacion;

  @override
  void dispose() {
    _description.dispose();
    _quantity.dispose();
    _bonusQuantity.dispose();
    super.dispose();
  }

  /// Número escrito, o null si el campo está vacío o no es un número mayor a 0.
  static int? _positiveOrNull(String text) {
    final value = int.tryParse(text.trim());
    return value == null || value < 1 || value > maxUnits ? null : value;
  }

  String? _requiredPositive(String? v) {
    if (_positiveOrNull(v ?? '') == null) return unitsRangeMessage;
    return null;
  }

  String? _optionalPositive(String? v) {
    if ((v ?? '').trim().isEmpty) return null;
    return _positiveOrNull(v ?? '') == null ? unitsRangeMessage : null;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_isBonus) {
      Navigator.of(context).pop(
        Promotion(
          kind: _kind,
          description: _description.text.trim(),
          product: _product,
          quantity: _positiveOrNull(_quantity.text),
          bonusQuantity: _positiveOrNull(_bonusQuantity.text),
        ),
      );
      return;
    }
    final quantityText = _quantity.text.trim();
    Navigator.of(context).pop(
      Promotion(
        kind: _kind,
        description: _description.text.trim(),
        product: _product,
        quantity: quantityText.isEmpty ? null : _positiveOrNull(quantityText),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: const BrandAppBar(title: 'Nueva promoción'),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
          children: [
            Text('Tipo', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<PromotionKind>(
              segments: [
                for (final kind in PromotionKind.values)
                  ButtonSegment(value: kind, label: Text(kind.label)),
              ],
              selected: {_kind},
              onSelectionChanged: (selection) => setState(() => _kind = selection.first),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_kind.description, style: theme.textTheme.bodyMedium),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _description,
              decoration: InputDecoration(
                labelText: _isBonus ? 'Descripción (opcional)' : 'Descripción *',
                helperText: _isBonus
                    ? 'Opcional, por ejemplo: bonificación por compra mensual'
                    : 'Por ejemplo: precio especial por temporada',
                border: const OutlineInputBorder(),
              ),
              validator: (v) {
                if (_isBonus) return null;
                return (v ?? '').trim().isEmpty ? 'Escribe la descripción' : null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _product,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _isBonus ? 'Producto *' : 'Producto (opcional)',
                border: const OutlineInputBorder(),
              ),
              items: [
                // Permite quitar un producto elegido por error.
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Ninguno (no aplica a un producto)'),
                ),
                for (final product in widget.catalog)
                  DropdownMenuItem<String?>(value: product, child: Text(product)),
              ],
              validator: (v) {
                if (_isBonus && v == null) return 'La bonificación es de un producto';
                return null;
              },
              onChanged: (value) => setState(() => _product = value),
            ),
            const SizedBox(height: 12),
            if (_isBonus) ...[
              TextFormField(
                controller: _quantity,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Compra (unidades) *',
                  helperText: 'Unidades que compra la farmacia',
                  border: OutlineInputBorder(),
                ),
                validator: _requiredPositive,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _bonusQuantity,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Bonifica (unidades) *',
                  helperText: 'Unidades que se regalan por esa compra',
                  border: OutlineInputBorder(),
                ),
                validator: _requiredPositive,
              ),
            ] else
              TextFormField(
                controller: _quantity,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Unidades (opcional)',
                  border: OutlineInputBorder(),
                ),
                validator: _optionalPositive,
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text('Guardar promoción'),
            ),
          ],
        ),
      ),
    );
  }
}
