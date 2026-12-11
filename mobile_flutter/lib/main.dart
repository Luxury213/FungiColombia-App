import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/catalog_screen.dart';
import 'screens/history_screen.dart';
import 'screens/info_screen.dart';
import 'screens/scanner_screen.dart';
import 'services/catalog_repository.dart';
import 'services/classifier_service.dart';
import 'services/dataset_sync_service.dart';
import 'services/local_history_db.dart';
import 'theme/app_theme.dart';
import 'widgets/field_components.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FungiColombiaApp());
}

class FungiColombiaApp extends StatelessWidget {
  const FungiColombiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FungiColombia',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const _HomeShell(),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell();

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> with WidgetsBindingObserver {
  final CatalogRepository _catalog = CatalogRepository();
  final ClassifierService _classifier = ClassifierService();
  final LocalHistoryDb _historyDb = LocalHistoryDb();
  final DatasetSyncService _syncService = DatasetSyncService();

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  int _tabIndex = 0;
  int _historyVersion = 0;
  bool _loading = true;
  bool _contributionConsent = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((r) => r != ConnectivityResult.none)) {
        unawaited(_triggerSilentSync());
      }
    });
    _bootstrap();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_triggerSilentSync());
    }
  }

  Future<void> _triggerSilentSync() async {
    final uploaded = await _syncService.syncPendingSilently(_historyDb);
    if (uploaded > 0 && mounted) {
      setState(() => _historyVersion += 1);
    }
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      await _catalog.loadFromAsset();
      await _classifier.initialize();
      final savedConsent = await _historyDb.getContributionConsent();
      if (!mounted) return;
      setState(() {
        _contributionConsent = savedConsent ?? false;
        _loading = false;
      });
      if (savedConsent == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showInitialConsentDialog();
        });
      }
      unawaited(_triggerSilentSync());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError =
            'No pudimos abrir la guía o la bitácora local. Intenta de nuevo.';
      });
    }
  }

  Future<void> _showInitialConsentDialog() async {
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.eco_outlined, color: AppTheme.forest),
        title: const Text('Tu exploración puede aportar'),
        content: const Text(
          'FungiColombia funciona sin internet. Si decides contribuir, tus próximos hallazgos se guardan en tu teléfono y se envían automáticamente cuando vuelvas a tener conexión a internet.\n\n'
          'Solo incluye fotos, especie y ubicación disponible (sin datos personales). Puedes apagarlo cuando quieras en Info o Bitácora.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Solo en mi dispositivo'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Quiero contribuir'),
          ),
        ],
      ),
    );
    await _updateConsent(accepted ?? false);
  }

  Future<void> _updateConsent(bool allow) async {
    try {
      await _historyDb.setContributionConsent(allow);
      if (!mounted) return;
      setState(() => _contributionConsent = allow);
      if (allow) unawaited(_triggerSilentSync());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo guardar tu preferencia. Intenta de nuevo.'),
        ),
      );
    }
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _classifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const FungiMark(size: 34),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'FungiColombia',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppTheme.forest,
                    fontSize: 20,
                    letterSpacing: -0.6,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: Tooltip(
              message: 'Guía y análisis sin internet',
              child: FieldBadge(label: 'Offline', icon: Icons.wifi_off_rounded),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FungiMark(size: 64),
                  SizedBox(height: 24),
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Abriendo tu guía de campo…'),
                ],
              ),
            )
          : _loadError != null
          ? FieldEmpty(
              title: 'La guía no pudo abrirse',
              message: _loadError!,
              action: FilledButton(
                onPressed: _bootstrap,
                child: const Text('Reintentar'),
              ),
            )
          : IndexedStack(
              index: _tabIndex,
              children: [
                ScannerScreen(
                  catalog: _catalog,
                  classifier: _classifier,
                  historyDb: _historyDb,
                  contributionConsent: _contributionConsent,
                  onObservationSaved: () {
                    setState(() => _historyVersion += 1);
                    unawaited(_triggerSilentSync());
                  },
                ),
                CatalogScreen(catalog: _catalog),
                HistoryScreen(
                  historyDb: _historyDb,
                  contributionConsent: _contributionConsent,
                  onConsentChanged: _updateConsent,
                  historyVersion: _historyVersion,
                  onExplore: () => setState(() => _tabIndex = 0),
                ),
                InfoScreen(
                  catalog: _catalog,
                  contributionConsent: _contributionConsent,
                  onConsentChanged: _updateConsent,
                ),
              ],
            ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppTheme.line)),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.document_scanner_outlined),
              selectedIcon: Icon(Icons.document_scanner),
              label: 'Escáner',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Guía',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history),
              label: 'Bitácora',
            ),
            NavigationDestination(
              icon: Icon(Icons.info_outline),
              selectedIcon: Icon(Icons.info),
              label: 'Info',
            ),
          ],
        ),
      ),
    );
  }
}
