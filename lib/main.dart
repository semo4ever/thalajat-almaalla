import 'package:flutter/material.dart';
import 'data/unified_db.dart';
import 'app_theme.dart';
import 'features/home/login_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AlmaallaApp());
}

class AlmaallaApp extends StatelessWidget {
  const AlmaallaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ثلاجة المعلا',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    theme: AppTheme.theme,
    home: const DatabaseStartupGate(),
  );
}

class DatabaseStartupGate extends StatefulWidget {
  const DatabaseStartupGate({super.key});

  @override
  State<DatabaseStartupGate> createState() => _DatabaseStartupGateState();
}

class _DatabaseStartupGateState extends State<DatabaseStartupGate> {
  late Future<void> _startup;

  @override
  void initState() {
    super.initState();
    _startup = UnifiedDb.instance.database.then((_) {});
  }

  void retry() {
    setState(() {
      _startup = UnifiedDb.instance.database.then((_) {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline,
                        color: Colors.red, size: 56),
                    const SizedBox(height: 12),
                    const Text(
                      'تعذر فتح قاعدة بيانات التطبيق',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text('${snapshot.error}',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: retry, child: const Text('إعادة المحاولة')),
                  ],
                ),
              ),
            ),
          );
        }
        return const LoginPage();
      },
    );
  }
}
