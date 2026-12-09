import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/field_observation.dart';
import '../services/local_history_db.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.historyDb,
    required this.contributionConsent,
    required this.onConsentChanged,
    this.historyVersion = 0,
  });

  final LocalHistoryDb historyDb;
  final bool contributionConsent;
  final ValueChanged<bool> onConsentChanged;
  final int historyVersion;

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

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.historyVersion != widget.historyVersion) {
      _load();
    }
  }

  Future<void> _deleteObservation(FieldObservation obs) async {
    final obsId = obs.id;
    if (obsId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar observación'),
        content: Text(
          '¿Deseas eliminar "${obs.effectiveSpeciesLabel}" de tu bitácora local?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.historyDb.deleteById(obsId);
    final imgFile = File(obs.imagePath);
    if (imgFile.existsSync()) {
      await imgFile.delete();
    }
    await _load();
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

  Future<void> _exportDatasetZip() async {
    final consented = _items.where((o) => o.contributionConsent).toList();
    if (consented.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay fotos marcadas con consentimiento todavía.'),
        ),
      );
      return;
    }

    final zipBytes = LocalHistoryDb.buildTrainingDatasetZipBytes(_items);
    final tempDir = await getTemporaryDirectory();
    final zipFile = File(p.join(tempDir.path, 'fungicolombia_contrib_dataset.zip'));
    await zipFile.writeAsBytes(zipBytes);

    final ids = consented.map((e) => e.id).whereType<int>().toList();
    await widget.historyDb.markAsExported(ids);
    await _load();

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(zipFile.path)],
        subject: 'Dataset FungiColombia (${consented.length} fotos)',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final consentedCount = _items.where((o) => o.contributionConsent).length;

    return Column(
      children: [
        SwitchListTile(
          value: widget.contributionConsent,
          onChanged: widget.onConsentChanged,
          title: const Text('Contribuir fotos anónimas para IA v2'),
          subtitle: Text(
            widget.contributionConsent
                ? 'Activado: tus hallazgos guardados se incluyen al exportar el dataset.'
                : 'Desactivado: tus fotos permanecen solo privadas en este dispositivo.',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Registros (${_items.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _items.isEmpty ? null : _exportCsv,
                icon: const Icon(Icons.table_view, size: 18),
                label: const Text('CSV'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: consentedCount == 0 ? null : _exportDatasetZip,
                icon: const Icon(Icons.archive_outlined, size: 18),
                label: Text('Dataset ($consentedCount)'),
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
                            obs.effectiveSpeciesLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            'Confianza: ${(obs.confidence * 100).toStringAsFixed(1)}% · ${obs.createdAtIso.split("T").first}'
                            '${obs.contributionConsent ? " · Dataset (${obs.syncStatus})" : ""}'
                            '${obs.notes.isNotEmpty ? "\n${obs.notes}" : ""}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (obs.biosecurityAlert)
                                Padding(
                                  padding: const EdgeInsets.only(right: 4),
                                  child: Icon(
                                    Icons.warning_rounded,
                                    color: Colors.red.shade700,
                                  ),
                                ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: 'Eliminar',
                                onPressed: () => _deleteObservation(obs),
                              ),
                            ],
                          ),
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
