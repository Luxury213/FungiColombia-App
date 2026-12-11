import 'package:material_ui/material_ui.dart';

import '../services/catalog_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/field_components.dart';

class InfoScreen extends StatelessWidget {
  const InfoScreen({
    super.key,
    required this.catalog,
    required this.contributionConsent,
    required this.onConsentChanged,
  });

  final CatalogRepository catalog;
  final bool contributionConsent;
  final ValueChanged<bool> onConsentChanged;

  @override
  Widget build(BuildContext context) {
    return FieldPage(
      child: ListView(
        key: const PageStorageKey('info-scroll'),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          const FieldHeading(
            eyebrow: 'ACERCA DE LA APP',
            title: 'Cómo usar\nFungiColombia',
            description:
                'Consejos de captura, bioseguridad y cómo tus fotos ayudan a construir el dataset colombiano.',
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Una buena foto hace la diferencia',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  const _InfoStep(
                    number: '01',
                    title: 'Acércate al sombrero',
                    message:
                        'Centra el hongo en el encuadre y evita mostrar demasiado fondo lejano.',
                  ),
                  const _InfoStep(
                    number: '02',
                    title: 'Usa luz natural',
                    message:
                        'Evita sombras duras o flash directo que quemen los colores reales.',
                  ),
                  const _InfoStep(
                    number: '03',
                    title: 'Muestra láminas o poros',
                    message:
                        'Si puedes, incluye un ángulo inferior o el sustrato (tronco, suelo o prado).',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Modelo offline y bioseguridad',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'El análisis corre 100% en tu celular con inteligencia artificial sin consumir datos ni internet, sobre un catálogo actual de ${catalog.species.length} especies frecuentes en Colombia.',
                    style: const TextStyle(height: 1.5),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '• Filtro Open-Set: si la confianza máxima es menor al 65 %, la app responde "Fuera de catálogo" en vez de adivinar.\n'
                    '• Alerta roja prioritaria: si entre las 3 primeras opciones aparece una especie tóxica o psicoactiva (≥ 15 %), se muestra advertencia inmediata.',
                    style: TextStyle(color: AppTheme.muted, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
                  child: Text(
                    'Dataset colaborativo Colombia (v2)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(18, 0, 18, 8),
                  child: Text(
                    'Cuando guardas hallazgos con permiso activo, se almacenan offline en tu teléfono y se envían automáticamente en segundo plano al recuperar conexión a internet (sin presionar botones) para revisión micológica y entrenamiento de futuras versiones. También puedes exportar un ZIP manual desde la Bitácora.',
                    style: TextStyle(color: AppTheme.muted, height: 1.5),
                  ),
                ),
                SwitchListTile.adaptive(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 4,
                  ),
                  activeTrackColor: AppTheme.forest,
                  value: contributionConsent,
                  onChanged: onConsentChanged,
                  title: const Text(
                    'Aportar fotos al dataset',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Sin datos personales. Puedes activarlo o apagarlo cuando quieras.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FieldNotice(
            title: 'Observar también es cuidar',
            message: catalog.disclaimer,
            icon: Icons.health_and_safety_outlined,
          ),
        ],
      ),
    );
  }
}

class _InfoStep extends StatelessWidget {
  const _InfoStep({
    required this.number,
    required this.title,
    required this.message,
  });

  final String number;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          number,
          style: const TextStyle(
            color: AppTheme.earth,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(message, style: const TextStyle(color: AppTheme.muted)),
            ],
          ),
        ),
      ],
    ),
  );
}
