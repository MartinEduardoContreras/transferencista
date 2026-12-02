import 'package:material_ui/material_ui.dart';

import '../data/app_repository.dart';
import '../models/pharmacy.dart';
import '../models/visit.dart';
import '../services/stock_analysis.dart';
import 'info_section.dart';
import 'section_header.dart';

/// Seguimiento a una semana: farmacias cuya última visita fue hace [followUpDays] días
/// o más, con lo que se vendió, rotó o quedó agotado de cada producto.
class FollowUpSection extends StatelessWidget {
  const FollowUpSection({super.key, required this.repository});

  final AppRepository repository;

  String _status(ProductStock s) {
    if (s.outOfStock) return 'Agotado';
    final weekly = s.weeklyRate;
    if (weekly == null) return 'Sin historial';
    if (weekly <= 0) return 'Sin rotación';
    return 'Vende ~${weekly.toStringAsFixed(1)} unid. por semana';
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final due = <Pharmacy>[
      for (final p in repository.pharmacies)
        if (needsFollowUp(_visitsOf(p), now)) p,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Seguimiento a una semana'),
        const SizedBox(height: 8),
        if (due.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Ninguna farmacia necesita seguimiento.'),
          ),
        for (final pharmacy in due) ...[
          InfoSection(
            title: pharmacy.name,
            rows: [
              InfoRow(
                'Última visita',
                'hace ${now.difference(_lastVisitOf(pharmacy)).inDays} días',
              ),
              for (final s in analyzeStock(_visitsOf(pharmacy)))
                InfoRow(s.product, _status(s)),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  List<Visit> _visitsOf(Pharmacy pharmacy) => [
        for (final v in repository.visits)
          if (v.pharmacyId == pharmacy.id) v,
      ];

  DateTime _lastVisitOf(Pharmacy pharmacy) {
    final finished = repository.visits.where(
      (v) => v.pharmacyId == pharmacy.id && v.finalized,
    );
    return finished.map((v) => v.arrival).reduce((a, b) => a.isAfter(b) ? a : b);
  }
}
