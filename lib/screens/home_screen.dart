import 'package:material_ui/material_ui.dart';

import '../data/app_repository.dart';
import '../models/pharmacy.dart';
import '../services/location_service.dart';
import '../utils/format.dart';
import 'pharmacy_detail_screen.dart';
import 'visit_screen.dart';
import '../widgets/brand_app_bar.dart';

/// Color de la prioridad en la ruta, en escala de rojo (muy alta) a verde (muy baja).
Color priorityColor(RoutePriority priority) => switch (priority) {
      RoutePriority.muyAlta => const Color(0xFFFFCDD2),
      RoutePriority.alta => const Color(0xFFFFE0B2),
      RoutePriority.media => const Color(0xFFFFF9C4),
      RoutePriority.baja => const Color(0xFFDCEDC8),
      RoutePriority.muyBaja => const Color(0xFFC8E6C9),
    };

/// Planeación del día: las farmacias del plan de hoy, en orden de visita, y la cobertura.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.repository,
    required this.locationService,
  });

  final AppRepository repository;
  final LocationService locationService;

  static const _coverageGoal = 0.95;

  void _openPharmacy(BuildContext context, Pharmacy pharmacy) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PharmacyDetailScreen(
          repository: repository,
          pharmacy: pharmacy,
          locationService: locationService,
        ),
      ),
    );
  }

  void _openVisit(BuildContext context, Pharmacy pharmacy) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VisitScreen(
          repository: repository,
          pharmacy: pharmacy,
          locationService: locationService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final today = DateTime.now();
        final planned = repository.planFor(today);
        final visited = planned.where(repository.wasVisitedToday).length;
        final coverage = planned.isEmpty ? 0.0 : visited / planned.length;

        return Scaffold(
          appBar: BrandAppBar(
            title: 'Planeación del día',
            subtitle: formatDate(today),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Una visita de otro día que sigue abierta bloquea las visitas de hoy:
              // se ofrece cerrarla sin finalizar.
              if (repository.activeVisit != null &&
                  startOfDay(repository.activeVisit!.arrival) != startOfDay(today))
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber),
                    title: Text(
                      'Visita sin cerrar: ${repository.activeVisit!.pharmacy.name}',
                    ),
                    subtitle: Text(
                      'Llegada del ${formatDate(repository.activeVisit!.arrival)}. '
                      'Ciérrala sin finalizar para poder visitar hoy.',
                    ),
                    trailing: TextButton(
                      onPressed: () => _openVisit(
                        context,
                        repository.activeVisit!.pharmacy,
                      ),
                      child: const Text('Cerrar'),
                    ),
                  ),
                ),
              if (repository.activeVisit != null &&
                  startOfDay(repository.activeVisit!.arrival) != startOfDay(today))
                const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cobertura de hoy',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: LinearProgressIndicator(value: coverage),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${(coverage * 100).round()}%',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$visited de ${planned.length} farmacias visitadas '
                        '(meta ${(_coverageGoal * 100).round()}%)',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (planned.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No hay plan para hoy. Créalo en la pestaña Plan.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (var i = 0; i < planned.length; i++)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${i + 1}')),
                    title: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(planned[i].name),
                        const SizedBox(height: 4),
                        Chip(
                          label: Text('Prioridad ${planned[i].routePriority.label}'),
                          visualDensity: VisualDensity.compact,
                          backgroundColor: priorityColor(planned[i].routePriority),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      '${planned[i].chain}'
                      '${repository.activeVisitFor(planned[i]) != null ? ' · Visita en curso' : ''}',
                    ),
                    trailing: repository.activeVisitFor(planned[i]) != null
                        ? const Icon(Icons.play_circle_outline)
                        : repository.wasVisitedToday(planned[i])
                            ? const Icon(Icons.check_circle, color: Colors.green)
                            : const Icon(Icons.chevron_right),
                    // Si la visita está en curso, vuelve directo a ella.
                    onTap: () => repository.activeVisitFor(planned[i]) != null
                        ? _openVisit(context, planned[i])
                        : _openPharmacy(context, planned[i]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
