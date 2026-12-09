import 'package:material_ui/material_ui.dart';
import 'screens/catalog_screen.dart';
import 'screens/history_screen.dart';
import 'screens/scanner_screen.dart';
import 'services/catalog_repository.dart';
import 'services/classifier_service.dart';
import 'services/local_history_db.dart';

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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B5E20),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const _HomeShell(),
    );
  }
}

class _HomeShell extends StatefulWidget {
  const _HomeShell();

  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  final CatalogRepository _catalog = CatalogRepository();
  final ClassifierService _classifier = ClassifierService();
  final LocalHistoryDb _historyDb = LocalHistoryDb();

  int _tabIndex = 0;
  int _historyVersion = 0;
  bool _loading = true;
  bool _contributionConsent = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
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
  }

  Future<void> _showInitialConsentDialog() async {
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Contribuir a la Ciencia Ciudadana'),
        content: const Text(
          'FungiColombia funciona 100% offline.\n\n'
          '¿Deseas permitir que las fotos que guardes en tu Bitácora (sin datos personales) se preparen para entrenar y mejorar futuras versiones del modelo colombiano cuando decidas exportarlas?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Solo en mi dispositivo'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Aceptar y contribuir'),
          ),
        ],
      ),
    );
    await _updateConsent(accepted ?? false);
  }

  Future<void> _updateConsent(bool allow) async {
    await _historyDb.setContributionConsent(allow);
    if (!mounted) return;
    setState(() => _contributionConsent = allow);
  }

  @override
  void dispose() {
    _classifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('FungiColombia · Offline'),
        centerTitle: false,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(
              index: _tabIndex,
              children: [
                ScannerScreen(
                  catalog: _catalog,
                  classifier: _classifier,
                  historyDb: _historyDb,
                  contributionConsent: _contributionConsent,
                  onObservationSaved: () =>
                      setState(() => _historyVersion += 1),
                ),
                CatalogScreen(catalog: _catalog),
                HistoryScreen(
                  historyDb: _historyDb,
                  contributionConsent: _contributionConsent,
                  onConsentChanged: _updateConsent,
                  historyVersion: _historyVersion,
                ),
              ],
            ),
      bottomNavigationBar: NavigationBar(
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
            label: 'Guía (28)',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: 'Bitácora',
          ),
        ],
      ),
    );
  }
}
