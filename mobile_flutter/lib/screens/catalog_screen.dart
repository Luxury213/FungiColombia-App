import 'package:material_ui/material_ui.dart';
import '../models/fungi_species.dart';
import '../services/catalog_repository.dart';
import 'species_detail_screen.dart';

enum _CatalogFilter { all, toxic, edible, woodyNative }

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.catalog});

  final CatalogRepository catalog;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  String _query = '';
  _CatalogFilter _filter = _CatalogFilter.all;

  List<FungiSpecies> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.catalog.species.where((sp) {
      final matchesFilter = switch (_filter) {
        _CatalogFilter.all => true,
        _CatalogFilter.toxic => sp.biosecurityAlert,
        _CatalogFilter.edible => sp.isEdibleConfirm,
        _CatalogFilter.woodyNative =>
          !sp.biosecurityAlert && !sp.isEdibleConfirm,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return sp.scientificName.toLowerCase().contains(q) ||
          sp.commonNamesCo.any((n) => n.toLowerCase().contains(q));
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Buscar especie o nombre común (ej. Orellana)...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              _FilterChip(
                label: 'Todas (${widget.catalog.species.length})',
                selected: _filter == _CatalogFilter.all,
                onTap: () => setState(() => _filter = _CatalogFilter.all),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Alerta Tóxica',
                selected: _filter == _CatalogFilter.toxic,
                onTap: () => setState(() => _filter = _CatalogFilter.toxic),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Comestible / Agro',
                selected: _filter == _CatalogFilter.edible,
                onTap: () => setState(() => _filter = _CatalogFilter.edible),
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Políporos / Nativas',
                selected: _filter == _CatalogFilter.woodyNative,
                onTap: () =>
                    setState(() => _filter = _CatalogFilter.woodyNative),
              ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('No hay especies que coincidan con el filtro.'),
                      TextButton(
                        onPressed: () => setState(() {
                          _query = '';
                          _filter = _CatalogFilter.all;
                        }),
                        child: const Text('Limpiar filtros'),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final sp = items[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: sp.biosecurityAlert
                              ? Colors.red.shade100
                              : sp.isEdibleConfirm
                                  ? Colors.teal.shade100
                                  : Colors.amber.shade100,
                          child: Icon(
                            sp.biosecurityAlert
                                ? Icons.warning_rounded
                                : Icons.eco_outlined,
                            color: sp.biosecurityAlert
                                ? Colors.red.shade800
                                : sp.isEdibleConfirm
                                    ? Colors.teal.shade800
                                    : Colors.amber.shade900,
                          ),
                        ),
                        title: Text(
                          sp.scientificName,
                          style: const TextStyle(
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${sp.commonNamesCo.join(", ")} · ${sp.riskBadgeLabel}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SpeciesDetailScreen(species: sp),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}
