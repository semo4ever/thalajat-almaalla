import 'package:flutter/material.dart';
import 'data/unified_db.dart';
import 'features/home/home_page.dart';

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
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff1769aa)),
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xfff4f8fc),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xff1769aa),
        elevation: 0,
        centerTitle: true,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    home: const HomePage(),
  );
}
