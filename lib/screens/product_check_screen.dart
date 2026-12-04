import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/product_record.dart';
import '../services/photo_storage.dart';
import '../utils/limits.dart';
import '../widgets/brand_app_bar.dart';

/// Registro de un producto durante la visita: exhibición, precio, visibilidad,
/// inventario, competencia, material POP, agotados y foto del producto.
class ProductCheckScreen extends StatefulWidget {
  const ProductCheckScreen({super.key, required this.product, this.initial});

  final String product;

  /// Registro previo del mismo producto en esta visita, para poder corregirlo.
  final ProductRecord? initial;

  @override
  State<ProductCheckScreen> createState() => _ProductCheckScreenState();
}

class _ProductCheckScreenState extends State<ProductCheckScreen> {
  final _formKey = GlobalKey<FormState>();
  late bool _displayed = widget.initial?.displayed ?? false;
  late bool _priceVisible = widget.initial?.priceVisible ?? false;
  late bool _productVisible = widget.initial?.productVisible ?? false;
  late bool _competition = widget.initial?.competitionPresent ?? false;
  late bool _pop = widget.initial?.popPresent ?? false;
  late bool _outOfStock = widget.initial?.outOfStock ?? false;
  late String? _photoPath = widget.initial?.photoPath;
  late final _units = TextEditingController(
    text: '${widget.initial?.units ?? 0}',
  );

  @override
  void dispose() {
    _units.dispose();
    super.dispose();
  }

  /// Unidades escritas, o null si el campo no es un número.
  int? get _unitsValue => int.tryParse(_units.text.trim());

  /// "Hay agotados" solo se puede marcar con 0 unidades. Al marcarlo, las unidades pasan a 0.
  void _setOutOfStock(bool value) {
    setState(() {
      _outOfStock = value;
      if (value) _units.text = '0';
    });
  }

  Future<void> _takePhoto() async {
    final path = await takeVisitPhoto('producto');
    if (path == null || !mounted) return;
    setState(() => _photoPath = path);
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      ProductRecord(
        product: widget.product,
        displayed: _displayed,
        priceVisible: _priceVisible,
        productVisible: _productVisible,
        units: int.parse(_units.text.trim()),
        competitionPresent: _competition,
        popPresent: _pop,
        outOfStock: _outOfStock,
        photoPath: _photoPath,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photoPath;
    return Scaffold(
      appBar: BrandAppBar(title: widget.product),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
          children: [
            Text('Foto del producto', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            if (photo != null) ...[
              AspectRatio(
                aspectRatio: 4 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(File(photo), fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: _takePhoto,
              icon: const Icon(Icons.photo_camera),
              label: Text(photo == null ? 'Tomar foto del producto' : 'Repetir foto'),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Exhibido'),
              subtitle: Text(
                'Está puesto en el lugar de exhibición acordado',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _displayed,
              onChanged: (v) => setState(() => _displayed = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Precio visible'),
              value: _priceVisible,
              onChanged: (v) => setState(() => _priceVisible = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Producto visible'),
              subtitle: Text(
                'Se ve desde la posición normal del cliente, sin estar tapado',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _productVisible,
              onChanged: (v) => setState(() => _productVisible = v),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _units,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Tiene inventario (unidades) *',
                helperText: '0 si no hay; 1 en adelante si hay',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) {
                // Con unidades no puede estar agotado.
                if ((int.tryParse(value.trim()) ?? 0) > 0 && _outOfStock) {
                  setState(() => _outOfStock = false);
                } else {
                  setState(() {});
                }
              },
              validator: (v) {
                final units = int.tryParse((v ?? '').trim());
                if (units == null || units < 0 || units > maxUnits) {
                  return 'Escribe 0 o un número entre 1 y 999.999';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hay competencia'),
              value: _competition,
              onChanged: (v) => setState(() => _competition = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Material POP presente'),
              value: _pop,
              onChanged: (v) => setState(() => _pop = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hay agotados'),
              subtitle: Text(
                'Solo con 0 unidades. Al marcarlo, las unidades pasan a 0.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              value: _outOfStock,
              // Deshabilitado mientras haya unidades; siempre se puede desmarcar.
              onChanged: _outOfStock || _unitsValue == 0 ? _setOutOfStock : null,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text('Guardar producto'),
            ),
          ],
        ),
      ),
    );
  }
}
