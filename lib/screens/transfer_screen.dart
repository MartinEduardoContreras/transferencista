import 'package:material_ui/material_ui.dart';

import '../models/transfer.dart';
import '../utils/limits.dart';
import '../widgets/brand_app_bar.dart';

/// Pedido de varios productos en un solo proceso: se elige el distribuidor por donde
/// se hace el pedido y, en la lista de productos, se marca cada uno que se pide con
/// sus unidades. Al guardar devuelve un pedido (Transfer) por producto marcado.
class TransferScreen extends StatefulWidget {
  const TransferScreen({
    super.key,
    required this.catalog,
    required this.distributors,
  });

  final List<String> catalog;
  final List<String> distributors;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  String? _distributor;
  String _query = '';
  final Set<String> _selected = {};
  final Map<String, TextEditingController> _units = {};

  @override
  void dispose() {
    for (final controller in _units.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _unitsOf(String product) =>
      _units.putIfAbsent(product, () => TextEditingController());

  int get _totalUnits => _selected.fold(
        0,
        (sum, product) => sum + (int.tryParse(_unitsOf(product).text.trim()) ?? 0),
      );

  void _toggle(String product, bool checked) {
    setState(() {
      if (checked) {
        _selected.add(product);
      } else {
        _selected.remove(product);
        _unitsOf(product).clear();
      }
    });
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _save() {
    if (_distributor == null) {
      _showMessage('Selecciona el distribuidor');
      return;
    }
    if (_selected.isEmpty) {
      _showMessage('Marca al menos un producto');
      return;
    }
    final transfers = <Transfer>[];
    // Respeta el orden del catálogo, no el de selección.
    for (final product in widget.catalog.where(_selected.contains)) {
      final quantity = int.tryParse(_unitsOf(product).text.trim()) ?? 0;
      if (quantity < 1 || quantity > maxUnits) {
        _showMessage('Escribe las unidades de $product ($unitsRangeMessage)');
        return;
      }
      transfers.add(Transfer(
        product: product,
        distributor: _distributor!,
        quantity: quantity,
      ));
    }
    Navigator.of(context).pop(transfers);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _query.trim().toLowerCase();
    final products = [
      for (final product in widget.catalog)
        if (query.isEmpty || product.toLowerCase().contains(query)) product,
    ];

    return Scaffold(
      appBar: const BrandAppBar(title: 'Nueva transferencia'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _distributor,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Distribuidor *',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final distributor in widget.distributors)
                      DropdownMenuItem(value: distributor, child: Text(distributor)),
                  ],
                  onChanged: (value) => setState(() => _distributor = value),
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Buscar producto',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
                const SizedBox(height: 8),
                Text(
                  'Marca los productos que se piden y escribe sus unidades.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Expanded(
            child: products.isEmpty
                ? const Center(child: Text('Ningún producto coincide con la búsqueda.'))
                : ListView.builder(
                    itemCount: products.length,
                    itemBuilder: (context, i) {
                      final product = products[i];
                      final checked = _selected.contains(product);
                      return ListTile(
                        selected: checked,
                        leading: Checkbox(
                          value: checked,
                          onChanged: (value) => _toggle(product, value ?? false),
                        ),
                        title: Text(product),
                        onTap: () => _toggle(product, !checked),
                        trailing: SizedBox(
                          width: 96,
                          child: TextField(
                            controller: _unitsOf(product),
                            enabled: checked,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              hintText: 'Unidades',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Material(
              color: theme.colorScheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_selected.length} productos · $_totalUnits unidades',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _save,
                      icon: const Icon(Icons.playlist_add_check),
                      label: const Text('Agregar pedido'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
