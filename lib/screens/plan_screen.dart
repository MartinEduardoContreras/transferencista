import 'package:material_ui/material_ui.dart';

import '../data/app_repository.dart';
import '../models/pharmacy.dart';
import '../utils/format.dart';
import '../widgets/brand_app_bar.dart';

/// Plan de visitas: elige una fecha y ordena las farmacias en el orden de visita.
/// Los cambios se guardan al momento. Una farmacia cuya visita ya se realizó en
/// ese día no se puede quitar ni cambiar de lugar.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, required this.repository});

  final AppRepository repository;

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  late DateTime _day = startOfDay(DateTime.now());

  static DateTime _today() => startOfDay(DateTime.now());

  /// Pasa al día anterior (-1) o siguiente (+1) sin abrir el calendario.
  void _moveDay(int days) {
    setState(() => _day = DateTime(_day.year, _day.month, _day.day + days));
  }

  /// Calendario para elegir la fecha, con un botón para ir a hoy.
  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        contentPadding: const EdgeInsets.only(top: 8),
        content: SizedBox(
          width: 320,
          child: CalendarDatePicker(
            initialDate: _day,
            firstDate: DateTime(now.year - 1),
            lastDate: DateTime(now.year + 2),
            onDateChanged: (date) => Navigator.of(dialogContext).pop(date),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(_today()),
            child: const Text('Hoy'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (picked != null) setState(() => _day = startOfDay(picked));
  }

  Future<void> _addPharmacy(List<String> currentIds) async {
    final available = widget.repository.pharmacies
        .where((p) => !currentIds.contains(p.id))
        .toList();
    final picked = await showModalBottomSheet<Pharmacy>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final pharmacy in available)
              ListTile(
                title: Text(pharmacy.name),
                subtitle: Text(pharmacy.zone),
                onTap: () => Navigator.of(sheetContext).pop(pharmacy),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      widget.repository.setPlan(_day, [...currentIds, picked.id]);
    }
  }

  /// Visita ya realizada o en ejecución en el día del plan: no se puede quitar ni mover.
  bool _isLocked(String pharmacyId) {
    final pharmacy = widget.repository.pharmacyById(pharmacyId);
    return pharmacy != null &&
        (widget.repository.wasVisitedOn(pharmacy, _day) ||
            widget.repository.isVisitInProgressOn(pharmacy, _day));
  }

  void _showLocked() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'La visita ya se realizó o está en curso: no se puede cambiar en el plan',
        ),
      ),
    );
  }

  void _reorder(List<String> ids, int oldIndex, int newIndex) {
    final updated = [...ids];
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);
    // Ninguna visita realizada puede quedar en otra posición.
    for (var i = 0; i < ids.length; i++) {
      if (_isLocked(ids[i]) && updated[i] != ids[i]) {
        _showLocked();
        return;
      }
    }
    widget.repository.setPlan(_day, updated);
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repository;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final ids = repo.planIds(_day);
        final planned = repo.planFor(_day);
        final hasAvailable = repo.pharmacies.any((p) => !ids.contains(p.id));
        // Un plan de un día pasado ya no se puede ampliar.
        final isPastDay = _day.isBefore(startOfDay(DateTime.now()));

        return Scaffold(
          appBar: const BrandAppBar(title: 'Plan de visitas'),
          body: Column(
            children: [
              Card(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Día anterior',
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => _moveDay(-1),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _pickDate,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              children: [
                                Text(
                                  formatDate(_day),
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                if (_day == _today())
                                  Text(
                                    'Hoy',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (_day != _today())
                        TextButton(
                          onPressed: () => setState(() => _day = _today()),
                          child: const Text('Hoy'),
                        ),
                      IconButton(
                        tooltip: 'Cambiar fecha',
                        icon: const Icon(Icons.edit_calendar),
                        onPressed: _pickDate,
                      ),
                      IconButton(
                        tooltip: 'Día siguiente',
                        icon: const Icon(Icons.chevron_right),
                        onPressed: () => _moveDay(1),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Orden de visita · arrastra para cambiarlo',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              Expanded(
                child: planned.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No hay farmacias planeadas para este día. '
                            'Agrega una con el botón de abajo.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ReorderableListView(
                        buildDefaultDragHandles: false,
                        onReorderItem: (oldIndex, newIndex) =>
                            _reorder(ids, oldIndex, newIndex),
                        children: [
                          for (var i = 0; i < planned.length; i++)
                            ListTile(
                              key: ValueKey(planned[i].id),
                              leading: CircleAvatar(child: Text('${i + 1}')),
                              title: Text(planned[i].name),
                              subtitle: Text(planned[i].zone),
                              trailing: _isLocked(planned[i].id)
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          repo.wasVisitedOn(planned[i], _day)
                                              ? Icons.check_circle
                                              : Icons.play_circle_outline,
                                          color: Colors.green,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          repo.wasVisitedOn(planned[i], _day)
                                              ? 'Visitada'
                                              : 'En curso',
                                        ),
                                      ],
                                    )
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Quitar del plan',
                                          icon: const Icon(Icons.close),
                                          onPressed: () => repo.setPlan(
                                            _day,
                                            [...ids]..remove(planned[i].id),
                                          ),
                                        ),
                                        ReorderableDragStartListener(
                                          index: i,
                                          child: const Icon(Icons.drag_handle),
                                        ),
                                      ],
                                    ),
                            ),
                        ],
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: hasAvailable && !isPastDay ? () => _addPharmacy(ids) : null,
                    icon: const Icon(Icons.add),
                    label: Text(isPastDay ? 'Plan pasado: no se pueden agregar visitas' : 'Agregar farmacia'),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
