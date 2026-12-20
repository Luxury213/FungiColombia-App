import 'package:material_ui/material_ui.dart';

import '../models/fungi_species.dart';
import '../services/catalog_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/field_components.dart';
import 'species_detail_screen.dart';

enum _CatalogFilter { all, alert, confirm, other }

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.catalog});
  final CatalogRepository catalog;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  _CatalogFilter _filter = _CatalogFilter.all;

  String _normalize(String value) => value
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  List<FungiSpecies> get _filtered {
    final query = _normalize(_search.text.trim());
    return widget.catalog.species
        .where((species) {
          final matchesFilter = switch (_filter) {
            _CatalogFilter.all => true,
            _CatalogFilter.alert => species.biosecurityAlert,
            _CatalogFilter.confirm => species.isEdibleConfirm,
            _CatalogFilter.other =>
              !species.biosecurityAlert && !species.isEdibleConfirm,
          };
          return matchesFilter &&
              (query.isEmpty ||
                  _normalize(
                    '${species.scientificName} ${species.commonNamesCo.join(' ')}',
                  ).contains(query));
        })
        .toList(growable: false);
  }

  void _clear() => setState(() {
    _search.clear();
    _filter = _CatalogFilter.all;
  });

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    final labels = {
      _CatalogFilter.all: 'Todas',
      _CatalogFilter.alert: 'Con alerta',
      _CatalogFilter.confirm: 'Requieren confirmación',
      _CatalogFilter.other: 'Otras especies',
    };
    return FieldPage(
      child: CustomScrollView(
        key: const PageStorageKey('catalog-scroll'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: SliverList.list(
              children: [
                FieldHeading(
                  eyebrow: 'EXPLORAR · COLOMBIA',
                  title: 'Guía de campo',
                  description:
                      '${widget.catalog.species.length} especies para conocer el reino fungi.\nSiempre contigo, incluso sin señal.',
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Nombre científico o común',
                    labelText: 'Buscar especie',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Borrar búsqueda',
                            onPressed: () => setState(_search.clear),
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  for (final entry in labels.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(entry.value),
                        selected: _filter == entry.key,
                        onSelected: (_) => setState(() => _filter = entry.key),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${items.length} ${items.length == 1 ? 'especie' : 'especies'}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const Icon(
                    Icons.download_done_rounded,
                    size: 16,
                    color: AppTheme.muted,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Disponible offline',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                ],
              ),
            ),
          ),
          if (items.isEmpty)
            SliverToBoxAdapter(
              child: FieldEmpty(
                title: 'Sin coincidencias',
                message: 'Prueba con otro nombre o cambia los filtros.',
                action: OutlinedButton(
                  onPressed: _clear,
                  child: const Text('Limpiar filtros'),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) =>
                    _speciesCard(context, items[index]),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverToBoxAdapter(
              child: Text(
                widget.catalog.disclaimer,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.muted,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _speciesCard(BuildContext context, FungiSpecies species) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SpeciesDetailScreen(species: species),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 60,
                height: 60,
                child: Image.asset(
                  species.thumbAssetPath,
                  fit: BoxFit.cover,
                  cacheWidth: 160,
                  errorBuilder: (_, _, _) => Container(
                    color: AppTheme.mist,
                    child: const Center(child: FungiMark(size: 36)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    species.scientificName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontStyle: FontStyle.italic,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    species.commonNamesCo.join(' · '),
                    style: const TextStyle(color: AppTheme.muted),
                  ),
                  const SizedBox(height: 10),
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
            const SizedBox(width: 6),
            const Icon(
              Icons.arrow_forward_rounded,
              size: 18,
              color: AppTheme.forest,
            ),
          ],
        ),
      ),
    ),
  );
}
