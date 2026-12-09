import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/field_observation.dart';
import '../models/fungi_species.dart';
import '../models/prediction_result.dart';
import '../services/catalog_repository.dart';
import '../services/classifier_service.dart';
import '../services/local_history_db.dart';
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
  String? _selectedPath;
  PredictionResult? _result;
  String? _error;
  String? _confirmedLabel;
  bool _running = false;
  bool _saved = false;

  Future<void> _pickAndClassify(ImageSource source) async {
    setState(() {
      _error = null;
      _saved = false;
    });

    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1280,
      imageQuality: 90,
    );
    if (picked == null) return;

    final bytes = await picked.readAsBytes();
    setState(() {
      _selectedBytes = bytes;
      _selectedPath = picked.path;
      _result = null;
      _running = true;
    });

    if (!widget.classifier.isReady) {
      setState(() {
        _running = false;
        _error = widget.classifier.loadError ??
            'Modelo ONNX aún no empaquetado en assets/models/.';
      });
      return;
    }

    try {
      final speciesMap = <String, FungiSpecies>{
        for (final sp in widget.catalog.species)
          sp.scientificName.toLowerCase(): sp,
      };
      final prediction = await widget.classifier.classifyBytes(
        imageBytes: bytes,
        speciesByName: speciesMap,
      );
      if (!mounted) return;
      setState(() {
        _result = prediction;
        _confirmedLabel = prediction.isUnknownOpenSet
            ? 'Fuera de catálogo'
            : prediction.topCandidate?.scientificName;
        _running = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = 'Error al analizar la imagen: $e';
      });
    }
  }

  Future<void> _saveObservation() async {
    final res = _result;
    final bytes = _selectedBytes;
    if (res == null || bytes == null) return;

    final docsDir = await getApplicationDocumentsDirectory();
    final filename = 'obs_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final savedFile = File(p.join(docsDir.path, filename));
    await savedFile.writeAsBytes(bytes);

    double? lat;
    double? lon;
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse) {
        final pos = await Geolocator.getLastKnownPosition();
        lat = pos?.latitude;
        lon = pos?.longitude;
      }
    } catch (_) {}

    final top = res.topCandidate;
    final consent = widget.contributionConsent;
    await widget.historyDb.insert(
      FieldObservation(
        createdAtIso: DateTime.now().toIso8601String(),
        imagePath: savedFile.path,
        predictedSpecies: top?.scientificName ?? 'Desconocida',
        confirmedSpecies: _confirmedLabel,
        confidence: res.maxProbability,
        isUnknown: res.isUnknownOpenSet,
        biosecurityAlert: res.hasBiosecurityAlert,
        notes: _selectedPath != null ? 'Captura móvil offline' : '',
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
              ? 'Hallazgo guardado y marcado para dataset de entrenamiento.'
              : 'Hallazgo guardado solo en tu dispositivo.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!widget.classifier.isReady)
          Card(
            color: Colors.amber.shade50,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.amber.shade900),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.classifier.loadError ??
                          'Modelo ONNX pendiente de empaquetar en assets/models/.',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _running
                    ? null
                    : () => _pickAndClassify(ImageSource.camera),
                icon: const Icon(Icons.camera_alt),
                label: const Text('Tomar foto'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _running
                    ? null
                    : () => _pickAndClassify(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('Galería'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_selectedBytes != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(
              _selectedBytes!,
              height: 240,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          )
        else
          Container(
            height: 200,
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.forest, size: 52, color: Colors.teal),
                SizedBox(height: 10),
                Text(
                  'Escáner Micológico 100% Offline\n28 especies de Colombia',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        if (_running) const Center(child: CircularProgressIndicator()),
        if (_error != null)
          Card(
            color: Colors.red.shade50,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, style: TextStyle(color: Colors.red.shade900)),
            ),
          ),
        if (_result != null) _buildResultSection(context, _result!),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            widget.catalog.disclaimer,
            style: const TextStyle(fontSize: 12, color: Colors.black87),
          ),
        ),
      ],
    );
  }

  Widget _buildResultSection(BuildContext context, PredictionResult res) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (res.hasBiosecurityAlert)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.red.shade700,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_rounded, color: Colors.white, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ALERTA DE BIOSEGURIDAD: Posible especie tóxica o psicoactiva (${res.biosecurityMatches.map((m) => m.scientificName).join(", ")}). NO CONSUMIR.',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (res.isUnknownOpenSet)
          Card(
            color: Colors.orange.shade50,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Especie desconocida / Fuera de catálogo',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.orange.shade900,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Confianza máxima ${(res.maxProbability * 100).toStringAsFixed(1)}% < umbral ${(res.openSetThreshold * 100).toStringAsFixed(0)}%. Toma una foto más cercana del sombrero y láminas.',
                  ),
                ],
              ),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Top-3 Candidatos (${res.inferenceTimeMs} ms offline)',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 10),
                for (final cand in res.topCandidates) ...[
                  InkWell(
                    onTap: cand.species == null
                        ? null
                        : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    SpeciesDetailScreen(species: cand.species!),
                              ),
                            ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                cand.scientificName,
                                style: const TextStyle(
                                  fontStyle: FontStyle.italic,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${(cand.probability * 100).toStringAsFixed(1)}%',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(value: cand.probability),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _confirmedLabel,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Confirmar o corregir especie (para bitácora / v2)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: 'Fuera de catálogo',
                      child: Text('Fuera de catálogo / Desconocida'),
                    ),
                    ...widget.catalog.species.map(
                      (sp) => DropdownMenuItem(
                        value: sp.scientificName,
                        child: Text(sp.scientificName),
                      ),
                    ),
                  ],
                  onChanged: _saved
                      ? null
                      : (val) => setState(() => _confirmedLabel = val),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saved ? null : _saveObservation,
                    icon: Icon(_saved ? Icons.check : Icons.bookmark_add),
                    label: Text(
                      _saved ? 'Guardado en bitácora' : 'Guardar hallazgo',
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
}
