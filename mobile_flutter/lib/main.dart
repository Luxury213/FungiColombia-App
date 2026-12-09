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
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _catalog.loadFromAsset();
    await _classifier.initialize();
    if (!mounted) return;
    setState(() => _loading = false);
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
                ),
                CatalogScreen(catalog: _catalog),
                HistoryScreen(historyDb: _historyDb),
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
