import 'package:flutter/material.dart';
import 'data/unified_db.dart';
import 'app_theme.dart';
import 'features/home/login_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await UnifiedDb.instance.database;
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
    home: const LoginPage(),
  );
}
