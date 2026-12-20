import 'package:material_ui/material_ui.dart';

import '../models/fungi_species.dart';
import '../theme/app_theme.dart';
import '../widgets/field_components.dart';

class SpeciesDetailScreen extends StatelessWidget {
  const SpeciesDetailScreen({super.key, required this.species});
  final FungiSpecies species;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ficha de especie')),
    body: FieldPage(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.forest,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'FUNGI / COLOMBIA',
                        style: TextStyle(
                          color: AppTheme.white,
                          fontSize: 11,
                          letterSpacing: 2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    FungiMark(size: 44, color: AppTheme.ochre),
                  ],
                ),
                const SizedBox(height: 28),
                Text(
                  species.scientificName,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppTheme.white,
                    fontStyle: FontStyle.italic,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  species.commonNamesCo.join(' · '),
                  style: const TextStyle(color: AppTheme.white, fontSize: 16),
                ),
                const SizedBox(height: 24),
                FieldBadge(
                  label: species.riskBadgeLabel,
                  danger: species.biosecurityAlert,
                  icon: species.biosecurityAlert
                      ? Icons.warning_amber_rounded
                      : Icons.info_outline,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 220,
              width: double.infinity,
              child: Image.asset(
                species.thumbAssetPath,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: AppTheme.mist,
                  child: const Center(child: FungiMark(size: 72)),
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Fotografía de referencia offline (GBIF / iNaturalist CC)',
              style: TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
          ),
          const SizedBox(height: 16),
          FieldNotice(
            title: species.biosecurityAlert
                ? 'Alerta de bioseguridad · No consumir'
                : 'Observa con precaución',
            message: species.safetyNote,
            danger: species.biosecurityAlert,
            icon: Icons.health_and_safety_outlined,
          ),
          const SizedBox(height: 24),
          Text(
            'En territorio colombiano',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.forest_outlined, color: AppTheme.forest),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Hábitat y presencia',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    species.colombiaNotes,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Divider(height: 1),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${species.gbifCoStillImageCount}',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(color: AppTheme.forest),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Text(
                          'registros fotográficos en Colombia\nFuente: GBIF',
                          style: TextStyle(color: AppTheme.muted, height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const FieldNotice(
            title: 'Una guía para aprender',
            message: 'Esta ficha es educativa y de tamizaje. La identificación visual no confirma comestibilidad. Consulta a una persona experta antes de cualquier uso.',
            icon: Icons.menu_book_outlined,
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Volver a explorar'),
          ),
        ],
      ),
    ),
  );
}
