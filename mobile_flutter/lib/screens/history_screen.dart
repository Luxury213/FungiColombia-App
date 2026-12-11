import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/field_observation.dart';
import '../services/dataset_sync_service.dart';
import '../services/local_history_db.dart';
import '../theme/app_theme.dart';
import '../widgets/field_components.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.historyDb,
    required this.contributionConsent,
    required this.onConsentChanged,
    this.historyVersion = 0,
    this.onExplore,
  });
  final LocalHistoryDb historyDb;
  final bool contributionConsent;
  final ValueChanged<bool> onConsentChanged;
  final int historyVersion;
  final VoidCallback? onExplore;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final DatasetSyncService _syncService = DatasetSyncService();
  List<FieldObservation> _items = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.historyVersion != widget.historyVersion) _load();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.historyDb.getAll();
      if (!mounted) return;
      setState(() {
        _items = rows;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No pudimos leer la bitácora local. Desliza hacia abajo para reintentar.';
      });
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _deleteObservation(FieldObservation observation) async {
    final id = observation.id;
    if (id == null || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline, color: AppTheme.warning),
        title: const Text('¿Eliminar este hallazgo?'),
        content: Text(
          'Se eliminarán el registro de ${observation.effectiveSpeciesLabel} y su foto guardada en esta bitácora.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Conservar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.warning),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.historyDb.deleteById(id);
      final image = File(observation.imagePath);
      if (await image.exists()) await image.delete();
      await _load();
    } catch (_) {
      _showError('No se pudo completar la eliminación. Actualiza la bitácora.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Rect? _shareOrigin() {
    final box = context.findRenderObject();
    return box is RenderBox ? box.localToGlobal(Offset.zero) & box.size : null;
  }

  Future<void> _exportCsv() async {
    if (_items.isEmpty || _busy) return;
    final origin = _shareOrigin();
    setState(() => _busy = true);
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: LocalHistoryDb.toCsv(_items),
          subject: 'Bitácora FungiColombia',
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      _showError('No pudimos compartir los registros. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportDatasetZip() async {
    final consented = _items.where((item) => item.contributionConsent).toList();
    if (consented.isEmpty || _busy) return;
    final origin = _shareOrigin();
    setState(() => _busy = true);
    try {
      final bytes = LocalHistoryDb.buildTrainingDatasetZipBytes(_items);
      final directory = await getTemporaryDirectory();
      final file = File(
        p.join(directory.path, 'fungicolombia_contrib_dataset.zip'),
      );
      await file.writeAsBytes(bytes);
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'Aportes FungiColombia (${consented.length} registros)',
          sharePositionOrigin: origin,
        ),
      );
      if (result.status == ShareResultStatus.success) {
        await widget.historyDb.markAsExported(
          consented.map((item) => item.id).whereType<int>().toList(),
        );
        await _load();
      }
    } catch (_) {
      _showError(
        'No pudimos preparar o compartir el archivo. Intenta de nuevo.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncToCloud() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final report = await _syncService.syncPending(widget.historyDb);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(report.message)),
      );
    } catch (_) {
      _showError(
        'No pudimos sincronizar los aportes con la nube. Verifica tu conexión.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return iso.split('T').first;
    const months = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final consentedCount = _items
        .where((item) => item.contributionConsent)
        .length;
    final pendingSyncCount = _items
        .where(
          (item) =>
              item.contributionConsent &&
              item.syncStatus == 'pending_upload',
        )
        .length;
    return FieldPage(
      child: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          key: const PageStorageKey('history-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              sliver: SliverList.list(
                children: [
                  const FieldHeading(
                    eyebrow: 'MEMORIA DEL CAMINO',
                    title: 'Mi bitácora',
                    description: 'Tus encuentros con el reino fungi,\nguardados en tu dispositivo.',
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.forest,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bookmark_border_rounded,
                          color: AppTheme.ochre,
                          size: 32,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_items.length} ${_items.length == 1 ? 'hallazgo' : 'hallazgos'}',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$consentedCount con permiso para contribuir',
                                style: const TextStyle(color: AppTheme.white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile.adaptive(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          activeTrackColor: AppTheme.forest,
                          value: widget.contributionConsent,
                          onChanged: _busy ? null : widget.onConsentChanged,
                          title: const Text(
                            'Aportar a la ciencia',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: const Text(
                            'Permitir exportar próximos hallazgos para mejorar el modelo colombiano.',
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: Text(
                            'Tú decides cuándo compartir. La exportación incluye fotos y ubicación disponible. Esta opción no cambia los registros anteriores.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.muted,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _items.isEmpty || _busy ? null : _exportCsv,
                        icon: const Icon(Icons.ios_share_rounded, size: 20),
                        label: const Text('Registros CSV'),
                      ),
                      OutlinedButton.icon(
                        onPressed: consentedCount == 0 || _busy
                            ? null
                            : _exportDatasetZip,
                        icon: const Icon(Icons.folder_zip_outlined, size: 20),
                        label: Text('Aportes ZIP ($consentedCount)'),
                      ),
                      OutlinedButton.icon(
                        onPressed: pendingSyncCount == 0 || _busy
                            ? null
                            : _syncToCloud,
                        icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                        label: Text('Subir a nube ($pendingSyncCount)'),
                      ),
                    ],
                  ),
                  if (_busy) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(
                      semanticsLabel: 'Procesando registros',
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    FieldNotice(
                      title: 'Bitácora no disponible',
                      message: _error!,
                      danger: true,
                    ),
                    TextButton(
                      onPressed: _load,
                      child: const Text('Reintentar'),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
            if (_items.isEmpty && _error == null)
              SliverToBoxAdapter(
                child: FieldEmpty(
                  title: 'El camino empieza con un hallazgo',
                  message: 'Toma una foto en el escáner y pulsa «Guardar hallazgo». Podrás volver a tus observaciones sin internet.',
                  action: widget.onExplore == null
                      ? null
                      : FilledButton.icon(
                          onPressed: widget.onExplore,
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Explorar con el escáner'),
                        ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList.separated(
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) =>
                      _observationCard(_items[index]),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],
        ),
      ),
    );
  }

  Widget _observationCard(FieldObservation observation) {
    final file = File(observation.imagePath);
    const placeholder = SizedBox(
      width: 64,
      height: 72,
      child: Center(child: FungiMark(size: 40)),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ColoredBox(
                    color: AppTheme.mist,
                    child: file.existsSync()
                        ? Image.file(
                            file,
                            width: 64,
                            height: 72,
                            fit: BoxFit.cover,
                            semanticLabel:
                                'Foto de ${observation.effectiveSpeciesLabel}',
                            errorBuilder: (_, _, _) => placeholder,
                          )
                        : placeholder,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _date(observation.createdAtIso),
                        style: const TextStyle(
                          color: AppTheme.muted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        observation.effectiveSpeciesLabel,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Confianza ${(observation.confidence * 100).toStringAsFixed(1)} %',
                        style: const TextStyle(color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (observation.biosecurityAlert)
                  const FieldBadge(
                    label: 'Alerta · No consumir',
                    danger: true,
                    icon: Icons.warning_amber_rounded,
                  ),
                if (observation.isUnknown)
                  const FieldBadge(
                    label: 'Fuera de catálogo',
                    icon: Icons.help_outline,
                  ),
                FieldBadge(
                  label: !observation.contributionConsent
                      ? 'Solo en mi dispositivo'
                      : observation.syncStatus == 'exported'
                      ? 'Aporte exportado'
                      : 'Con permiso para aportar',
                  icon: observation.contributionConsent
                      ? Icons.eco_outlined
                      : Icons.lock_outline,
                ),
              ],
            ),
            if (observation.notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                observation.notes,
                style: const TextStyle(color: AppTheme.muted),
              ),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: AppTheme.warning),
                onPressed: _busy ? null : () => _deleteObservation(observation),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Eliminar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
