import 'package:material_ui/material_ui.dart';

import '../data/app_repository.dart';
import '../models/pharmacy.dart';
import '../utils/format.dart';
import '../widgets/brand_app_bar.dart';

/// Vista del plan: por día (ordenar las farmacias de un día) o por semana (ver los
/// siete días y elegir uno para editarlo).
enum _PlanView { day, week }

/// Plan de visitas. Los cambios se guardan al momento. Una farmacia cuya visita ya se
/// realizó o está en curso en ese día no se puede quitar ni cambiar de lugar. El plan
/// de un día se puede copiar a otros días.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, required this.repository});

  final AppRepository repository;

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  late DateTime _day = startOfDay(DateTime.now());
  _PlanView _view = _PlanView.day;

  static const _weekdayNames = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  static DateTime _today() => startOfDay(DateTime.now());

  /// Lunes de la semana de [day].
  static DateTime _mondayOf(DateTime day) =>
      DateTime(day.year, day.month, day.day - (day.weekday - 1));

  /// En vista de día, las flechas avanzan un día; en vista de semana, una semana.
  int get _step => _view == _PlanView.day ? 1 : 7;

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
        (widget.repository.hasVisitRecordOn(pharmacy, _day) ||
            widget.repository.isVisitInProgressOn(pharmacy, _day));
  }

  /// Estado de la visita de una farmacia en el día del plan.
  String _visitStateLabel(AppRepository repo, Pharmacy p) {
    if (repo.wasVisitedOn(p, _day)) return 'Visitada';
    if (repo.isVisitInProgressOn(p, _day)) return 'En curso';
    return 'No finalizada';
  }

  IconData _visitStateIcon(AppRepository repo, Pharmacy p) {
    if (repo.wasVisitedOn(p, _day)) return Icons.check_circle;
    if (repo.isVisitInProgressOn(p, _day)) return Icons.play_circle_outline;
    return Icons.event_busy_outlined;
  }

  Color _visitStateColor(AppRepository repo, Pharmacy p) {
    if (repo.wasVisitedOn(p, _day)) return Colors.green;
    if (repo.isVisitInProgressOn(p, _day)) return Colors.teal;
    return Colors.grey;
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

  /// Motivo por el que un día no admite el plan copiado, o null si sí lo admite.
  String? _copyBlockReason(DateTime day) {
    if (day.isBefore(_today())) return 'Día pasado';
    if (!widget.repository.canReplacePlanOn(day)) {
      return 'Tiene visitas realizadas o en curso';
    }
    return null;
  }

  /// Elige los días a los que se copia el plan del día actual.
  Future<void> _copyPlan() async {
    final options = [
      for (var i = 1; i <= 28; i++) DateTime(_day.year, _day.month, _day.day + i),
    ];
    final chosen = await showDialog<List<DateTime>>(
      context: context,
      builder: (dialogContext) {
        final selected = <DateTime>{};
        return StatefulBuilder(
          builder: (context, setDialog) => AlertDialog(
            title: const Text('Copiar plan a otros días'),
            content: SizedBox(
              width: 320,
              height: 380,
              child: ListView(
                children: [
                  for (final day in options)
                    CheckboxListTile(
                      value: selected.contains(day),
                      title: Text(
                        '${_weekdayNames[day.weekday - 1]} ${formatDate(day)}',
                      ),
                      subtitle: Text(_copyBlockReason(day) ??
                          (widget.repository.planIds(day).isEmpty
                              ? 'Día libre'
                              : 'Se reemplaza el plan actual')),
                      onChanged: _copyBlockReason(day) != null
                          ? null
                          : (checked) => setDialog(() {
                                if (checked ?? false) {
                                  selected.add(day);
                                } else {
                                  selected.remove(day);
                                }
                              }),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: selected.isEmpty
                    ? null
                    : () => Navigator.of(dialogContext).pop(selected.toList()),
                child: Text('Copiar a ${selected.length} días'),
              ),
            ],
          ),
        );
      },
    );
    if (chosen == null || !mounted) return;

    final skipped = await widget.repository.copyPlan(_day, chosen);
    if (!mounted) return;
    final copied = chosen.length - skipped.length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          skipped.isEmpty
              ? 'Plan copiado a $copied días'
              : 'Plan copiado a $copied días. Se omitieron ${skipped.length} con visitas o pasados.',
        ),
      ),
    );
  }

  Widget _dayView(AppRepository repo, List<String> ids, bool isPastDay, bool hasAvailable) {
    final planned = repo.planFor(_day);
    return Column(
      children: [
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
                                    _visitStateIcon(repo, planned[i]),
                                    color: _visitStateColor(repo, planned[i]),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(_visitStateLabel(repo, planned[i])),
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
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: planned.isEmpty ? null : _copyPlan,
              icon: const Icon(Icons.content_copy),
              label: const Text('Copiar plan a otros días'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: hasAvailable && !isPastDay ? () => _addPharmacy(ids) : null,
              icon: const Icon(Icons.add),
              label: Text(
                isPastDay
                    ? 'Plan pasado: no se pueden agregar visitas'
                    : 'Agregar farmacia',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _weekView(AppRepository repo) {
    final monday = _mondayOf(_day);
    final days = [
      for (var i = 0; i < 7; i++) DateTime(monday.year, monday.month, monday.day + i),
    ];
    final total = days.fold<int>(0, (sum, d) => sum + repo.planIds(d).length);
    final today = _today();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '$total visitas planeadas esta semana · toca un día para editarlo',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        for (final day in days)
          Card(
            child: ListTile(
              leading: day == today ? const Icon(Icons.today) : null,
              title: Text('${_weekdayNames[day.weekday - 1]} ${formatDate(day)}'),
              subtitle: _weekDaySubtitle(repo, day),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => setState(() {
                _day = day;
                _view = _PlanView.day;
              }),
            ),
          ),
      ],
    );
  }

  Widget _weekDaySubtitle(AppRepository repo, DateTime day) {
    final names = [for (final p in repo.planFor(day)) p.name];
    if (names.isEmpty) return const Text('Sin farmacias planeadas');
    final shown = names.take(3).join(', ');
    final more = names.length > 3 ? '… (+${names.length - 3})' : '';
    return Text('${names.length} · $shown$more');
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repository;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final ids = repo.planIds(_day);
        final hasAvailable = repo.pharmacies.any((p) => !ids.contains(p.id));
        // Un plan de un día pasado ya no se puede ampliar.
        final isPastDay = _day.isBefore(_today());
        final monday = _mondayOf(_day);

        final dateText = _view == _PlanView.day
            ? formatDate(_day)
            : 'Semana del ${formatDate(monday)}';

        return Scaffold(
          appBar: const BrandAppBar(title: 'Plan de visitas'),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: SegmentedButton<_PlanView>(
                  segments: const [
                    ButtonSegment(
                      value: _PlanView.day,
                      label: Text('Día'),
                      icon: Icon(Icons.calendar_view_day),
                    ),
                    ButtonSegment(
                      value: _PlanView.week,
                      label: Text('Semana'),
                      icon: Icon(Icons.calendar_view_week),
                    ),
                  ],
                  selected: {_view},
                  onSelectionChanged: (selection) =>
                      setState(() => _view = selection.first),
                ),
              ),
              Card(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: _view == _PlanView.day ? 'Día anterior' : 'Semana anterior',
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => _moveDay(-_step),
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
                                  dateText,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                if (_view == _PlanView.day && _day == _today())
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
                        tooltip: _view == _PlanView.day ? 'Día siguiente' : 'Semana siguiente',
                        icon: const Icon(Icons.chevron_right),
                        onPressed: () => _moveDay(_step),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _view == _PlanView.day
                    ? _dayView(repo, ids, isPastDay, hasAvailable)
                    : _weekView(repo),
              ),
            ],
          ),
        );
      },
    );
  }
}
