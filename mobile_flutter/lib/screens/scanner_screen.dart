import 'dart:io';
import 'dart:typed_data';

import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/field_observation.dart';
import '../models/fungi_species.dart';
import '../models/prediction_result.dart';
import '../services/catalog_repository.dart';
import '../services/classifier_service.dart';
import '../services/local_history_db.dart';
import '../theme/app_theme.dart';
import '../widgets/field_components.dart';
import 'species_detail_screen.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({
    super.key,
    required this.catalog,
    required this.classifier,
    required this.historyDb,
    required this.contributionConsent,
    this.onObservationSaved,
  });

  final CatalogRepository catalog;
  final ClassifierService classifier;
  final LocalHistoryDb historyDb;
  final bool contributionConsent;
  final VoidCallback? onObservationSaved;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _selectedBytes;
  PredictionResult? _result;
  String? _error;
  String? _confirmedLabel;
  bool _running = false;
  bool _saving = false;
  bool _saved = false;

  Future<void> _pickAndClassify(ImageSource source) async {
    if (_running || _saving) return;
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 90,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _selectedBytes = bytes;
        _result = null;
        _confirmedLabel = null;
        _saved = false;
      });
      if (!widget.classifier.isReady) {
        setState(
          () => _error =
              'El modelo no está disponible en esta instalación. Consulta las fichas en Guía de campo.',
        );
        return;
      }
      final prediction = await widget.classifier.classifyBytes(
        imageBytes: bytes,
        speciesByName: <String, FungiSpecies>{
          for (final species in widget.catalog.species)
            species.scientificName.toLowerCase(): species,
        },
      );
      if (!mounted) return;
      final label = prediction.topCandidate?.scientificName;
      setState(() {
        _result = prediction;
        _confirmedLabel =
            prediction.isUnknownOpenSet ||
                !widget.catalog.species.any((s) => s.scientificName == label)
            ? 'Fuera de catálogo'
            : label;
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error =
            'No pudimos abrir o analizar la foto. Revisa el permiso de cámara o galería e intenta de nuevo.',
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  void _resetScanner() {
    if (_running || _saving) return;
    setState(() {
      _selectedBytes = null;
      _result = null;
      _error = null;
      _confirmedLabel = null;
      _saved = false;
    });
  }

  Future<void> _saveObservation() async {
    final result = _result;
    final bytes = _selectedBytes;
    if (result == null || bytes == null || _saving || _saved) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final docs = await getApplicationDocumentsDirectory();
      final file = File(
        p.join(docs.path, 'obs_${DateTime.now().millisecondsSinceEpoch}.jpg'),
      );
      await file.writeAsBytes(bytes);
      double? lat;
      double? lon;
      try {
        final permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.always ||
            permission == LocationPermission.whileInUse) {
          final position = await Geolocator.getLastKnownPosition();
          lat = position?.latitude;
          lon = position?.longitude;
        }
      } catch (_) {
        /* La ubicación es opcional. */
      }
      final consent = widget.contributionConsent;
      await widget.historyDb.insert(
        FieldObservation(
          createdAtIso: DateTime.now().toIso8601String(),
          imagePath: file.path,
          predictedSpecies:
              result.topCandidate?.scientificName ?? 'Desconocida',
          confirmedSpecies: _confirmedLabel,
          confidence: result.maxProbability,
          isUnknown: result.isUnknownOpenSet,
          biosecurityAlert: result.hasBiosecurityAlert,
          notes: 'Captura móvil offline',
          contributionConsent: consent,
          syncStatus: consent ? 'pending_upload' : 'local_only',
          latitude: lat,
          longitude: lon,
        ),
      );
      if (!mounted) return;
      widget.onObservationSaved?.call();
      setState(() => _saved = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            consent
                ? 'Hallazgo guardado para el dataset y bitácora.'
                : 'Hallazgo guardado en tu dispositivo.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'No pudimos guardar el hallazgo. Intenta de nuevo.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _running || _saving;

    if (_selectedBytes == null) {
      return FieldPage(
        child: Center(
          child: SingleChildScrollView(
            key: const PageStorageKey('scanner-empty-scroll'),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: FungiMark(size: 76)),
                const SizedBox(height: 20),
                Text(
                  'Escanea un hongo',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 28),
                FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => _pickAndClassify(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Tomar foto'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => _pickAndClassify(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galería'),
                ),
                if (_running) ...[
                  const SizedBox(height: 20),
                  const LinearProgressIndicator(),
                ],
                if (!widget.classifier.isReady) ...[
                  const SizedBox(height: 20),
                  const FieldNotice(
                    title: 'Análisis no disponible',
                    message:
                        'El modelo ONNX no está cargado. Consulta la guía de campo en la siguiente pestaña.',
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  FieldNotice(
                    title: 'Algo salió mal',
                    message: _error!,
                    danger: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return FieldPage(
      child: ListView(
        key: const PageStorageKey('scanner-result-scroll'),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              alignment: Alignment.topRight,
              children: [
                Image.memory(
                  _selectedBytes!,
                  height: 250,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  semanticLabel: 'Fotografía seleccionada para el análisis',
                  errorBuilder: (_, _, _) => const SizedBox(
                    height: 200,
                    child: Center(child: Text('No se pudo mostrar la foto')),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: IconButton.filledTonal(
                    onPressed: busy ? null : _resetScanner,
                    tooltip: 'Limpiar foto',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => _pickAndClassify(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Tomar foto'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => _pickAndClassify(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galería'),
                ),
              ),
            ],
          ),
          if (_running) ...[
            const SizedBox(height: 18),
            const Column(
              children: [
                LinearProgressIndicator(),
                SizedBox(height: 10),
                Text('Analizando fotografía…'),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            FieldNotice(
              title: 'Algo salió mal',
              message: _error!,
              danger: true,
            ),
          ],
          if (_result != null) ...[
            const SizedBox(height: 20),
            _resultSection(context, _result!),
          ],
        ],
      ),
    );
  }

  Widget _resultSection(
    BuildContext context,
    PredictionResult result,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (result.hasBiosecurityAlert) ...[
        FieldNotice(
          title: 'Alerta de bioseguridad · NO CONSUMIR',
          danger: true,
          icon: Icons.warning_amber_rounded,
          message:
              'Posible especie tóxica o psicoactiva: ${result.biosecurityMatches.map((m) => m.scientificName).join(', ')}.',
        ),
        const SizedBox(height: 16),
      ],
      if (result.isUnknownOpenSet) ...[
        FieldNotice(
          title: 'Fuera de catálogo / Especie desconocida',
          message:
              'Confianza máxima ${(result.maxProbability * 100).toStringAsFixed(1)} % (< ${(result.openSetThreshold * 100).toStringAsFixed(0)} %).',
        ),
        const SizedBox(height: 16),
      ],
      Text(
        'Posibles coincidencias',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 4),
      Text(
        'Offline · ${result.inferenceTimeMs} ms',
        style: const TextStyle(color: AppTheme.muted, fontSize: 12),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              for (final candidate in result.topCandidates)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: candidate.species == null
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SpeciesDetailScreen(
                                species: candidate.species!,
                              ),
                            ),
                          ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  candidate.scientificName,
                                  style: const TextStyle(
                                    fontStyle: FontStyle.italic,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '${(candidate.probability * 100).toStringAsFixed(1)} %',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (candidate.species != null)
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: candidate.probability.clamp(0, 1),
                            minHeight: 5,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                key: ValueKey(result),
                initialValue: _confirmedLabel,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Etiqueta para la bitácora',
                  alignLabelWithHint: true,
                ),
                items: [
                  const DropdownMenuItem(
                    value: 'Fuera de catálogo',
                    child: Text('Fuera de catálogo'),
                  ),
                  ...widget.catalog.species.map(
                    (s) => DropdownMenuItem(
                      value: s.scientificName,
                      child: Text(s.scientificName),
                    ),
                  ),
                ],
                onChanged: _saved || _saving
                    ? null
                    : (value) => setState(() => _confirmedLabel = value),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saved || _saving ? null : _saveObservation,
                  icon: Icon(
                    _saved ? Icons.check_rounded : Icons.bookmark_add_outlined,
                  ),
                  label: Text(
                    _saved
                        ? 'Guardado en bitácora'
                        : _saving
                        ? 'Guardando…'
                        : 'Guardar hallazgo',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
