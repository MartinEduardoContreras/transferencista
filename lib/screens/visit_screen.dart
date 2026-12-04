import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../data/app_repository.dart';
import '../data/distributors.dart';
import '../data/visit_draft.dart';
import '../models/pharmacy.dart';
import '../models/product_record.dart';
import '../models/promotion.dart';
import '../widgets/section_header.dart';
import '../models/transfer.dart';
import '../models/visit.dart';
import '../models/visit_photo.dart';
import '../services/location_service.dart';
import '../services/photo_storage.dart';
import '../services/signature_storage.dart';
import '../widgets/signature_pad.dart';
import '../utils/format.dart';
import 'product_check_screen.dart';
import 'product_picker_screen.dart';
import 'promotion_screen.dart';
import 'transfer_screen.dart';
import '../widgets/brand_app_bar.dart';

/// Radio en metros a partir del cual se avisa y se registra el trayecto.
const trackingRadiusMeters = 500.0;

/// Registro de la visita. Primero solo se ofrece el check-in GPS. Después aparecen
/// las fotos, los productos encontrados, las transferencias (pedidos), la
/// competencia y las observaciones. Al iniciar, la persona acepta el registro de
/// trayecto (con aviso visible). La visita queda en ejecución hasta que se firma y
/// se finaliza: mientras tanto puede salir y volver, y los datos se conservan. El
/// check-out GPS se pide al finalizar.
class VisitScreen extends StatefulWidget {
  const VisitScreen({
    super.key,
    required this.repository,
    required this.pharmacy,
    required this.locationService,
  });

  final AppRepository repository;
  final Pharmacy pharmacy;
  final LocationService locationService;

  @override
  State<VisitScreen> createState() => _VisitScreenState();
}

class _VisitScreenState extends State<VisitScreen> {
  /// Visita en ejecución de esta farmacia, o null si todavía no hay check-in.
  VisitDraft? _draft;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.repository.activeVisitFor(widget.pharmacy);
    _draft?.onLeftRadius = _warnLeftRadius;
  }

  @override
  void dispose() {
    // La visita sigue en ejecución en el repositorio: solo se deja de mostrar el aviso.
    if (_draft?.onLeftRadius == _warnLeftRadius) _draft?.onLeftRadius = null;
    // Una visita ya finalizada o descartada libera aquí sus controles, al salir de la pantalla.
    if (_draft?.isClosed ?? false) _draft!.releaseControls();
    super.dispose();
  }

  void _warnLeftRadius() {
    if (!mounted) return;
    _showMessage('Te alejaste más de 500 m de la farmacia.');
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<LocationResult> _readLocation() async {
    setState(() => _busy = true);
    final result = await widget.locationService.currentPosition();
    if (mounted) setState(() => _busy = false);
    return result;
  }

  Future<void> _doCheckIn() async {
    final result = await _readLocation();
    if (!mounted) return;
    if (!result.isSuccess) {
      _showMessage(locationFailureMessage(result.failure!));
      return;
    }
    final draft = VisitDraft(
      pharmacy: widget.pharmacy,
      arrival: DateTime.now(),
      checkIn: result.point!,
      locationService: widget.locationService,
    );
    // Los productos de la visita anterior aparecen para completarlos o corregirlos.
    final previous = widget.repository.lastVisit(widget.pharmacy);
    if (previous != null) draft.prefillProducts(previous.products);
    widget.repository.beginVisit(draft);
    draft.onLeftRadius = _warnLeftRadius;
    setState(() => _draft = draft);
    await _askTrackingConsent(draft);
  }

  /// Muestra el aviso del registro de trayecto. Solo se registra si la persona acepta.
  Future<void> _askTrackingConsent(VisitDraft draft) async {
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Registro de trayecto'),
        content: const Text(
          'Durante esta visita registraremos tu posición cada 10 minutos '
          'mientras estés a más de 500 m de la farmacia, con fines de control '
          'de la visita. Te avisaremos cuando te alejes. Puedes ver estos datos '
          'en el detalle de la visita.\n\n'
          'Si no aceptas, la visita continúa sin registro de trayecto.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('No acepto'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Acepto'),
          ),
        ],
      ),
    );
    draft.acceptTracking(accepted ?? false);
  }

  Future<void> _takePhoto(VisitDraft draft, VisitPhotoKind kind) async {
    final savedPath = await takeVisitPhoto(kind.name);
    if (savedPath == null || !mounted) return;
    draft.setPhoto(kind, savedPath);
  }

  /// Agrega un producto encontrado que todavía no está en la visita.
  Future<void> _addProduct(VisitDraft draft) async {
    final record = await Navigator.of(context).push<ProductRecord>(
      MaterialPageRoute(
        builder: (_) => ProductPickerScreen(
          catalog: widget.repository.catalog,
          registered: draft.records.keys.toSet(),
        ),
      ),
    );
    if (record == null || !mounted) return;
    // Después de la cantidad, pasa directo al detalle del producto. Si la persona
    // sale sin guardar, la cantidad ya elegida se conserva.
    final detailed = await Navigator.of(context).push<ProductRecord>(
      MaterialPageRoute(
        builder: (_) => ProductCheckScreen(
          product: record.product,
          initial: record,
        ),
      ),
    );
    if (mounted) draft.putRecord(detailed ?? record);
  }

  /// Completa o corrige el registro de un producto ya agregado.
  Future<void> _openProduct(VisitDraft draft, String product) async {
    final result = await Navigator.of(context).push<ProductRecord>(
      MaterialPageRoute(
        builder: (_) => ProductCheckScreen(
          product: product,
          initial: draft.records[product],
        ),
      ),
    );
    if (result != null && mounted) draft.putRecord(result);
  }

  Future<void> _addTransfer(VisitDraft draft) async {
    final transfers = await Navigator.of(context).push<List<Transfer>>(
      MaterialPageRoute(
        builder: (_) => TransferScreen(
          catalog: widget.repository.catalog,
          distributors: distributors,
        ),
      ),
    );
    if (transfers != null && mounted) draft.addTransfers(transfers);
  }

  Future<void> _addPromotion(VisitDraft draft) async {
    final promotion = await Navigator.of(context).push<Promotion>(
      MaterialPageRoute(
        builder: (_) => PromotionScreen(catalog: widget.repository.catalog),
      ),
    );
    if (promotion != null && mounted) draft.addPromotion(promotion);
  }

  Future<void> _finish() async {
    final draft = _draft;
    if (draft == null) return;
    // Solo se finaliza el mismo día de la llegada: la hora de salida debe ser real.
    if (startOfDay(draft.arrival) != startOfDay(DateTime.now())) {
      _showMessage(
        'Esta visita es del ${formatDate(draft.arrival)}. Ciérrala sin finalizar.',
      );
      return;
    }
    // La firma del responsable es obligatoria: sin ella no se guarda la visita.
    if (draft.signerName.text.trim().isEmpty) {
      _showMessage('Escribe el nombre del responsable de la droguería');
      return;
    }
    if (draft.signature.isEmpty) {
      _showMessage('Falta la firma del responsable');
      return;
    }
    final result = await _readLocation();
    if (!mounted) return;
    if (!result.isSuccess) {
      // Sin check-out no se guarda la visita: la ubicación de salida es evidencia.
      _showMessage(locationFailureMessage(result.failure!));
      return;
    }

    final signatureBytes = await draft.signature.toPng();
    final signaturePath =
        signatureBytes == null ? null : await saveSignaturePng(signatureBytes);
    if (!mounted) return;

    final visit = Visit(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      pharmacyId: draft.pharmacy.id,
      arrival: draft.arrival,
      departure: DateTime.now(),
      products: draft.records.values.toList(),
      transfers: List.of(draft.transfers),
      competitors: draft.competitors.text.trim(),
      notes: draft.notes.text.trim(),
      checkIn: draft.checkIn,
      checkOut: result.point,
      photos: List.of(draft.photos),
      trackingConsent: draft.trackingConsent,
      track: draft.track,
      signerName: draft.signerName.text.trim(),
      signaturePath: signaturePath,
      trainingNotes: draft.training.text.trim(),
      promotions: List.of(draft.promotions),
    );
    // Guardar cierra la visita en ejecución y detiene el trayecto.
    await widget.repository.saveVisit(visit);
    if (!mounted) return;
    _showMessage('Visita registrada');
    // Vuelve a la primera pantalla (Hoy) y cierra la farmacia y la visita.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// Cierra la visita sin finalizarla: se guarda con lo capturado, sin firma, sin
  /// check-out y sin hora de salida. Ya no se puede retomar.
  Future<void> _closeWithoutFinishing(VisitDraft draft) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cerrar sin finalizar'),
        content: const Text(
          'La visita se guardará como no finalizada: sin firma, sin check-out y sin '
          'hora de salida. No tendrá duración, no contará como visita realizada y '
          'ya no se podrá retomar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cerrar sin finalizar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final visit = Visit(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      pharmacyId: draft.pharmacy.id,
      arrival: draft.arrival,
      products: draft.records.values.toList(),
      transfers: List.of(draft.transfers),
      competitors: draft.competitors.text.trim(),
      notes: draft.notes.text.trim(),
      checkIn: draft.checkIn,
      photos: List.of(draft.photos),
      trackingConsent: draft.trackingConsent,
      track: draft.track,
      signerName: draft.signerName.text.trim(),
      trainingNotes: draft.training.text.trim(),
      promotions: List.of(draft.promotions),
    );
    await widget.repository.saveVisit(visit);
    if (!mounted) return;
    _showMessage('Visita cerrada sin finalizar');
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// Descarta la visita en ejecución después de confirmarlo.
  Future<void> _discard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Descartar visita'),
        content: const Text(
          'Se perderán la llegada, los productos, las fotos, las transferencias '
          'y los datos capturados. Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    widget.repository.discardActiveVisit();
    Navigator.of(context).pop();
  }

  Widget _photoSlot(VisitDraft draft, VisitPhotoKind kind) {
    final photo = _photoOf(draft, kind);
    return Expanded(
      child: Column(
        children: [
          Text(kind.label, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          AspectRatio(
            aspectRatio: 3 / 4,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: photo == null
                  ? ColoredBox(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      child: const Center(child: Icon(Icons.photo_camera_outlined)),
                    )
                  : Image.file(File(photo.path), fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _takePhoto(draft, kind),
            icon: const Icon(Icons.photo_camera),
            label: Text(photo == null ? 'Tomar foto' : 'Repetir foto'),
          ),
        ],
      ),
    );
  }

  static VisitPhoto? _photoOf(VisitDraft draft, VisitPhotoKind kind) {
    for (final photo in draft.photos) {
      if (photo.kind == kind) return photo;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return Scaffold(
      appBar: BrandAppBar(
        title: 'Visita · ${widget.pharmacy.name}',
        actions: [
          if (draft != null)
            IconButton(
              tooltip: 'Cerrar sin finalizar',
              icon: const Icon(Icons.event_busy_outlined),
              onPressed: _busy ? null : () => _closeWithoutFinishing(draft),
            ),
          if (draft != null)
            IconButton(
              tooltip: 'Descartar visita',
              icon: const Icon(Icons.delete_outline),
              onPressed: _busy ? null : _discard,
            ),
        ],
      ),
      body: draft == null
          ? _buildBody(context, null)
          : ListenableBuilder(
              listenable: draft,
              builder: (context, _) => _buildBody(context, draft),
            ),
    );
  }

  Widget _buildBody(BuildContext context, VisitDraft? draft) {
    final theme = Theme.of(context);
    final checkedIn = draft != null;

    return ListView(
      // El margen inferior evita que la barra de gestos tape los botones de la visita.
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Check-in', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (draft != null) ...[
                  Text('Llegada: ${formatTime(draft.arrival)}'),
                  Text('Ubicación: ${draft.checkIn.label}'),
                  if (draft.trackingConsent)
                    Text(
                      draft.outsideRadius
                          ? 'Trayecto: fuera del radio de 500 m'
                          : 'Trayecto: dentro del radio de 500 m',
                      style: theme.textTheme.bodySmall,
                    ),
                ] else
                  const Text('Registra tu llegada con el GPS del teléfono.'),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy || checkedIn ? null : _doCheckIn,
                  icon: const Icon(Icons.my_location),
                  label: Text(
                    checkedIn ? 'Llegada registrada' : 'Registrar llegada',
                  ),
                ),
              ],
            ),
          ),
        ),
        if (draft != null) ...[
          const SizedBox(height: 8),
          Text(
            'Visita en curso: no está firmada ni finalizada. Puedes salir y '
            'volver; tus datos se conservan hasta que la finalices o la descartes.',
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (draft != null) ...[
          const SizedBox(height: 16),
          SectionHeader(title: 'Fotos de exhibición'),
          const SizedBox(height: 8),
          Row(
            children: [
              _photoSlot(draft, VisitPhotoKind.before),
              const SizedBox(width: 12),
              _photoSlot(draft, VisitPhotoKind.after),
            ],
          ),
          const SizedBox(height: 16),
          SectionHeader(title: 'Productos en esta visita'),
          const SizedBox(height: 4),
          Text(
            'Agrega los productos que encuentres con su cantidad. '
            'Toca uno para completar o corregir sus datos.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (draft.records.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Aún no hay productos registrados.'),
            ),
          for (final record in draft.records.values.toList())
            Card(
              child: ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: Text(record.product),
                subtitle: Text(
                  '${record.units} unidades registradas'
                  '${record.photoPath != null ? ' · con foto' : ''}',
                ),
                trailing: IconButton(
                  tooltip: 'Quitar producto',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy ? null : () => draft.removeRecord(record.product),
                ),
                onTap: _busy ? null : () => _openProduct(draft, record.product),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _addProduct(draft),
            icon: const Icon(Icons.add),
            label: const Text('Agregar producto'),
          ),
          const SizedBox(height: 16),
          SectionHeader(title: 'Transferencias'),
          const SizedBox(height: 4),
          Text(
            'Pedidos de la farmacia: producto, distribuidor y cantidad. '
            'Puedes registrar varios.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (draft.transfers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Aún no hay transferencias.'),
            ),
          for (var i = 0; i < draft.transfers.length; i++)
            Card(
              child: ListTile(
                leading: const Icon(Icons.local_shipping_outlined),
                title: Text(draft.transfers[i].product),
                subtitle: Text(
                  '${draft.transfers[i].distributor} · '
                  '${draft.transfers[i].quantity} unidades',
                ),
                trailing: IconButton(
                  tooltip: 'Quitar transferencia',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => draft.removeTransfer(i),
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _addTransfer(draft),
            icon: const Icon(Icons.add),
            label: const Text('Agregar transferencia'),
          ),
          const SizedBox(height: 16),
          SectionHeader(title: 'Promociones, bonificaciones y obsequios'),
          const SizedBox(height: 4),
          Text(
            'Beneficios que se ofrecen en el punto de venta durante la visita.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (draft.promotions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Aún no hay promociones registradas.'),
            ),
          for (var i = 0; i < draft.promotions.length; i++)
            Card(
              child: ListTile(
                leading: const Icon(Icons.card_giftcard_outlined),
                title: Text(draft.promotions[i].kind.label),
                subtitle: Text(draft.promotions[i].detail),
                trailing: IconButton(
                  tooltip: 'Quitar promoción',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => draft.removePromotion(i),
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _addPromotion(draft),
            icon: const Icon(Icons.add),
            label: const Text('Agregar promoción'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: draft.competitors,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Competencia (marcas, promociones, precios)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: draft.notes,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Observaciones',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: draft.training,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Capacitación realizada (detalles)',
              helperText: 'Temas, asistentes y resultado de la capacitación',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Firma del responsable de la droguería',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: draft.signerName,
            decoration: const InputDecoration(
              labelText: 'Nombre del responsable *',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          SignaturePad(controller: draft.signature),
          ListenableBuilder(
            listenable: draft.signature,
            builder: (context, _) => Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: draft.signature.isEmpty ? null : draft.signature.clear,
                icon: const Icon(Icons.refresh),
                label: const Text('Borrar firma'),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _finish,
            icon: const Icon(Icons.check),
            label: Text(_busy ? 'Obteniendo ubicación…' : 'Finalizar visita'),
          ),
        ],
      ],
    );
  }
}
