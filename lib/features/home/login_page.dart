import 'package:flutter/material.dart';
import 'app_shell.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [Color(0xff0d47a1), Color(0xff1769aa), Color(0xff54b8ff)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                ClipRRect(borderRadius: BorderRadius.circular(28), child: Image.asset('assets/logo_new.png', width: 220, height: 220, fit: BoxFit.cover)),
                const SizedBox(height: 18),
                const Text('مرحباً بك في ثلاجة المعلا', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                const Text('أسامة فؤاد', style: TextStyle(color: Colors.white70, fontSize: 16)),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xff1769aa)),
                    onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const AppShell())),
                    icon: const Icon(Icons.login),
                    label: const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('الدخول للنظام')),
                  ),
                ),
                const SizedBox(height: 12),
                Image.asset('assets/polar_bear.png', width: 110, height: 110),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
