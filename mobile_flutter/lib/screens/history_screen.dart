import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../models/field_observation.dart';
import '../services/local_history_db.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.historyDb});

  final LocalHistoryDb historyDb;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<FieldObservation> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await widget.historyDb.getAll();
    if (!mounted) return;
    setState(() {
      _items = rows;
      _loading = false;
    });
  }

  Future<void> _exportCsv() async {
    if (_items.isEmpty) return;
    final csv = LocalHistoryDb.toCsv(_items);
    await SharePlus.instance.share(
      ShareParams(text: csv, subject: 'Bitácora FungiColombia'),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Registros locales (${_items.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: _items.isEmpty ? null : _exportCsv,
                icon: const Icon(Icons.ios_share),
                label: const Text('Exportar CSV'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _items.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aún no has guardado observaciones.\nEscanea un hongo en campo y pulsa "Guardar hallazgo" para almacenarlo sin internet.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final obs = _items[index];
                      final file = File(obs.imagePath);
                      return Card(
                        child: ListTile(
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: file.existsSync()
                                ? Image.file(
                                    file,
                                    width: 52,
                                    height: 52,
                                    fit: BoxFit.cover,
                                  )
                                : const SizedBox(
                                    width: 52,
                                    height: 52,
                                    child: Icon(Icons.image_not_supported),
                                  ),
                          ),
                          title: Text(
                            obs.isUnknown
                                ? 'Especie desconocida (${obs.predictedSpecies})'
                                : obs.predictedSpecies,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Confianza: ${(obs.confidence * 100).toStringAsFixed(1)}% · ${obs.createdAtIso.split("T").first}'
                            '${obs.notes.isNotEmpty ? "\n${obs.notes}" : ""}',
                          ),
                          trailing: obs.biosecurityAlert
                              ? Icon(
                                  Icons.warning_rounded,
                                  color: Colors.red.shade700,
                                )
                              : null,
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
