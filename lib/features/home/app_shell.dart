import 'package:flutter/material.dart';
import '../accounts/accounts_page.dart';
import '../backup/backup_page.dart';
import '../cash/cash_page.dart';
import '../damage/damage_page.dart';
import '../inventory/inventory_page.dart';
import '../master_data/master_data_page.dart';
import '../reports/reports_page.dart';
import '../sales/sales_page.dart';
import 'home_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = 0;

  void open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  Widget more() => Scaffold(
        appBar: AppBar(title: const Text('المزيد')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          _moreTile('البيانات الأساسية', Icons.tune, const MasterDataPage()),
          _moreTile('التالف والتعويضات', Icons.health_and_safety_outlined, const DamagePage()),
          _moreTile('الصندوق والمصروفات', Icons.account_balance_wallet_outlined, const CashPage()),
          _moreTile('التقارير والأرباح', Icons.assessment_outlined, const ReportsPage()),
          _moreTile('النسخ الاحتياطي', Icons.backup_outlined, const BackupPage()),
        ]),
      );

  Widget _moreTile(String title, IconData icon, Widget page) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: CircleAvatar(backgroundColor: const Color(0xffeaf4ff), child: Icon(icon, color: const Color(0xff1769aa))),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => open(page),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[const HomePage(), const InventoryPage(), const SalesPage(), const AccountsPage(), more()];
    return Scaffold(
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (v) => setState(() => index = v),
        indicatorColor: const Color(0xffdff3ff),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), selectedIcon: Icon(Icons.inventory_2), label: 'المخزون'),
          NavigationDestination(icon: Icon(Icons.point_of_sale_outlined), selectedIcon: Icon(Icons.point_of_sale), label: 'المبيعات'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'الحسابات'),
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view), label: 'المزيد'),
        ],
      ),
    );
  }
}
