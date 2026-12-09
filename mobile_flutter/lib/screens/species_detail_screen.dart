import 'package:material_ui/material_ui.dart';
import '../models/fungi_species.dart';

class SpeciesDetailScreen extends StatelessWidget {
  const SpeciesDetailScreen({super.key, required this.species});

  final FungiSpecies species;

  Color _badgeColor(BuildContext context) {
    if (species.biosecurityAlert) return Colors.red.shade700;
    if (species.isEdibleConfirm) return Colors.teal.shade700;
    return Colors.amber.shade800;
  }

  @override
  Widget build(BuildContext context) {
    final badgeColor = _badgeColor(context);

    return Scaffold(
      appBar: AppBar(title: Text(species.scientificName)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Chip(
                  backgroundColor: badgeColor,
                  label: Text(
                    species.riskBadgeLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  species.scientificName,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Nombres en Colombia: ${species.commonNamesCo.join(", ")}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _InfoCard(
            icon: Icons.warning_amber_rounded,
            title: 'Nota de Bioseguridad',
            body: species.safetyNote,
            accentColor: species.biosecurityAlert ? Colors.red.shade700 : null,
          ),
          const SizedBox(height: 12),
          _InfoCard(
            icon: Icons.forest_outlined,
            title: 'Hábitat y presencia en Colombia',
            body:
                '${species.colombiaNotes}\n\nRegistros fotográficos verificados en Colombia (GBIF): ${species.gbifCoStillImageCount}.',
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Advertencia: Esta ficha es educativa y de tamizaje. Ninguna herramienta automática confirma comestibilidad de hongos silvestres.',
              style: TextStyle(fontSize: 12, color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.body,
    this.accentColor,
  });

  final IconData icon;
  final String title;
  final String body;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: accentColor ?? Theme.of(context).primaryColor),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: accentColor,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: const TextStyle(height: 1.4)),
          ],
        ),
      ),
    );
  }
}
