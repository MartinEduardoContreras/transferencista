import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_repository.dart';
import '../models/visit.dart';
import '../services/visits_export.dart';
import '../widgets/follow_up_section.dart';
import '../widgets/section_header.dart';
import '../utils/format.dart';
import 'visit_detail_screen.dart';
import '../widgets/brand_app_bar.dart';

/// Historial de visitas con indicadores, agrupado por fecha (se puede expandir o colapsar).
class VisitsScreen extends StatelessWidget {
  const VisitsScreen({super.key, required this.repository});

  final AppRepository repository;

  static const _xlsxMime =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  void _showMessage(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Elige un rango de fechas, guarda las visitas de ese rango en un Excel (sin fotos)
  /// y abre el menú para compartirlo.
  Future<void> _exportVisits(BuildContext context) async {
    final visits = repository.visits; // De la más reciente a la más antigua.
    if (visits.isEmpty) {
      _showMessage(context, 'Aún no hay visitas para exportar');
      return;
    }
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      helpText: 'Rango de fechas a exportar',
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 1),
      initialDateRange: DateTimeRange(
        start: startOfDay(visits.last.arrival),
        end: startOfDay(now),
      ),
    );
    if (range == null || !context.mounted) return;

    final selected = visitsBetween(visits, range.start, range.end);
    if (selected.isEmpty) {
      _showMessage(context, 'No hay visitas en ese rango de fechas');
      return;
    }

    final bytes = buildVisitsXlsx(selected, repository.pharmacyById);
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'exportaciones'));
    await dir.create(recursive: true);
    final file = File(p.join(
      dir.path,
      visitsExportFileName(range.start, range.end),
    ));
    await file.writeAsBytes(bytes);
    if (!context.mounted) return;
    // Abre el menú para compartir (WhatsApp, correo, Drive, etc.).
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: _xlsxMime)],
      subject: 'Visitas ${formatDate(range.start)} – ${formatDate(range.end)}',
    ));
  }

  void _openVisit(BuildContext context, Visit visit) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VisitDetailScreen(repository: repository, visit: visit),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final visits = repository.visits;
        final pharmaciesVisited = visits.map((v) => v.pharmacyId).toSet().length;
        // El promedio de duración solo usa las visitas finalizadas.
        final finishedVisits = visits.where((v) => v.finalized).toList();
        final totalMinutes =
            finishedVisits.fold<int>(0, (sum, v) => sum + v.duration!.inMinutes);
        final avgMinutes =
            finishedVisits.isEmpty ? 0 : totalMinutes ~/ finishedVisits.length;
        final totalProducts =
            visits.fold<int>(0, (sum, v) => sum + v.products.length);
        final avgProducts = visits.isEmpty ? 0.0 : totalProducts / visits.length;

        // Agrupa por día; visits ya viene de la más reciente a la más antigua.
        final byDay = <DateTime, List<Visit>>{};
        for (final visit in visits) {
          byDay.putIfAbsent(startOfDay(visit.arrival), () => []).add(visit);
        }
        final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));

        return Scaffold(
          appBar: BrandAppBar(
            title: 'Visitas',
            actions: [
              IconButton(
                tooltip: 'Exportar a Excel',
                icon: const Icon(Icons.file_download_outlined),
                onPressed: () => _exportVisits(context),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _KpiCard(label: 'Visitas', value: '${visits.length}'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KpiCard(
                      label: 'Farmacias visitadas',
                      value: '$pharmaciesVisited',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _KpiCard(
                      label: 'Duración promedio',
                      value: '$avgMinutes min',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KpiCard(
                      label: 'Productos por visita',
                      value: avgProducts.toStringAsFixed(1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FollowUpSection(repository: repository),
              const SizedBox(height: 16),
              const SectionHeader(title: 'Visitas registradas'),
              const SizedBox(height: 8),
              if (visits.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Aún no hay visitas registradas. Inicia una desde Hoy.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final day in days)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    key: ValueKey(day),
                    initiallyExpanded: true,
                    leading: const Icon(Icons.calendar_today),
                    title: Text(formatDate(day)),
                    subtitle: Text(
                      '${byDay[day]!.length} '
                      '${byDay[day]!.length == 1 ? 'visita' : 'visitas'}',
                    ),
                    children: [
                      for (final visit in (byDay[day]!
                        ..sort((a, b) => a.arrival.compareTo(b.arrival))))
                        ListTile(
                          title: Text(
                            repository.pharmacyById(visit.pharmacyId)?.name ??
                                'Farmacia',
                          ),
                          subtitle: Text(
                            visit.finalized
                                ? '${formatTime(visit.arrival)} – '
                                    '${formatTime(visit.departure!)} · '
                                    '${visit.duration!.inMinutes} min'
                                : '${formatTime(visit.arrival)} · '
                                    'No finalizada (salida y duración: No aplica)',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _openVisit(context, visit),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(value, style: theme.textTheme.titleLarge),
          ],
        ),
      ),
    );
  }
}
