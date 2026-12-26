import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/unified_db.dart';
import '../master_data/master_data_page.dart';
import '../inventory/inventory_page.dart';
import '../sales/sales_page.dart';
import '../damage/damage_page.dart';
import '../accounts/accounts_page.dart';
import '../cash/cash_page.dart';
import '../reports/reports_page.dart';
import '../backup/backup_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Map<String, int> counts = {};
  Map<String, Object?> todayReport = {};
  int frozenQuantity = 0;
  int hotQuantity = 0;
  bool loading = true;
  bool refreshing = false;
  String? loadError;
  final money = NumberFormat('#,##0.##', 'en');
  double amount(String key) => (todayReport[key] as num?)?.toDouble() ?? 0;
  String moneyText(String key) => '${money.format(amount(key))} ريال';
  @override void initState() { super.initState(); load(); }
  Future<void> load() async {
    if (mounted) setState(() { refreshing=true; loadError=null; });
    try {
      final now = DateTime.now();
      final results = await Future.wait([
        UnifiedDb.instance.counts(),
        UnifiedDb.instance.financialReport(from: DateTime(now.year, now.month, now.day), to: now),
        UnifiedDb.instance.stockOverview(),
      ]);
      if (!mounted) return;
      setState(() {
        counts = results[0] as Map<String, int>;
        todayReport = results[1] as Map<String, Object?>;
        final stock = results[2] as List<Map<String, Object?>>>;
        frozenQuantity = stock.where((row) => row['location'] == 'factory' && row['product_state'] == 'ice')
            .fold<int>(0, (sum, row) => sum + ((row['quantity'] as num?)?.toInt() ?? 0));
        hotQuantity = stock.where((row) => row['location'] == 'factory' && row['product_state'] == 'hot')
            .fold<int>(0, (sum, row) => sum + ((row['quantity'] as num?)?.toInt() ?? 0));
        loading = false;
        refreshing = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { loading=false; refreshing=false; loadError='تعذر تحميل ملخص اليوم: $e'; });
    }
  }

  Widget todayMetric(String label, String key, IconData icon, {bool emphasize = false}) =>
      Expanded(child: Card(child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: emphasize ? Colors.teal : Theme.of(context).colorScheme.primary),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(moneyText(key), style: TextStyle(fontWeight: FontWeight.bold,
            fontSize: 15, color: emphasize ? Colors.teal : null)),
        ]),
      )));

  Widget stat(String label, String key, IconData icon) => Card(
    child: ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(label),
      trailing: Text('${counts[key] ?? 0}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
    ),
  );

  Widget _metric(String label, String key, IconData icon, Color color) => Expanded(
    child: Container(
      margin: const EdgeInsets.all(4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color.withOpacity(.10), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 4),
        Text(moneyText(key), style: const TextStyle(fontWeight: FontWeight.bold)),
      ]),
    ),
  );

  Widget _module(String title, IconData icon, Widget page, {String? subtitle}) => InkWell(
    onTap: () async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
      await load();
    },
    borderRadius: BorderRadius.circular(18),
    child: Container(
      constraints: const BoxConstraints(minHeight: 92),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xffdceafa)),
      ),
      child: Row(children: [
        Container(
          width: 48, height: 48,
          decoration: BoxDecoration(color: const Color(0xffeaf4ff), borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: const Color(0xff1769aa)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.black54))],
        ])),
        const Icon(Icons.chevron_left, color: Colors.black38),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ثلاجة المعلا'),
        actions: [IconButton(onPressed: refreshing ? null : load, icon: const Icon(Icons.refresh))],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : loadError != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 48),
                  const SizedBox(height: 12),
                  Text(loadError!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: load, child: const Text('إعادة المحاولة')),
                ])))
              : ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xff1769aa), Color(0xff54b8ff)]),
                  borderRadius: BorderRadius.all(Radius.circular(22)),
                ),
                child: Row(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset('assets/logo_new.png', width: 88, height: 88, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ثلاجة المعلا', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text('أسامة فؤاد', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                  ])),
                  Image.asset('assets/polar_bear.png', width: 72, height: 72),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xff0d47a1), Color(0xff1976d2)]),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.ac_unit, color: Colors.white, size: 34),
                    const SizedBox(height: 8),
                    const Text('المخزون المثلج', style: TextStyle(color: Colors.white70)),
                    Text('$frozenQuantity دبة', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  ]),
                )),
                const SizedBox(width: 10),
                Expanded(child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xffef6c00), Color(0xfffb8c00)]),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.local_fire_department_outlined, color: Colors.white, size: 34),
                    const SizedBox(height: 8),
                    const Text('المخزون الحامي', style: TextStyle(color: Colors.white70)),
                    Text('$hotQuantity دبة', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  ]),
                )),
              ]),
              const SizedBox(height: 14),
              const Text('ملخص اليوم', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Text(DateFormat('yyyy/MM/dd').format(DateTime.now()), style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 6),
              Row(children: [
                _metric('المبيعات', 'net_sales', Icons.point_of_sale, Colors.blue),
                _metric('التحصيل', 'cash_in', Icons.payments_outlined, Colors.teal),
              ]),
              Row(children: [
                _metric('المصروفات', 'cash_out', Icons.outbox_outlined, Colors.orange),
                _metric('الربح', 'estimated_profit', Icons.trending_up, Colors.green),
              ]),
              const SizedBox(height: 14),
              const Text('إدارة المصنع', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              _module('البيانات الأساسية', Icons.tune, const MasterDataPage(), subtitle: 'المنتجات والعملاء والموردون'),
              _module('المخزون والتثليج', Icons.warehouse_outlined, const InventoryPage(), subtitle: 'الأرصدة والملكية والتثليج'),
              _module('المبيعات والتسليمات', Icons.point_of_sale_outlined, const SalesPage(), subtitle: 'المبيعات والمرتجعات'),
              _module('التالف والتعويضات', Icons.health_and_safety_outlined, const DamagePage(), subtitle: 'التالف والتعويضات'),
              _module('الحسابات', Icons.account_balance_outlined, const AccountsPage(), subtitle: 'عملاء وموردون وأرصدة'),
              _module('الصندوق النقدي', Icons.account_balance_wallet_outlined, const CashPage(), subtitle: 'المقبوضات والمصروفات'),
              _module('التقارير', Icons.assessment_outlined, const ReportsPage(), subtitle: 'الأداء والتصدير'),
              _module('النسخ الاحتياطي', Icons.backup_outlined, const BackupPage(), subtitle: 'حفظ واستعادة البيانات'),
            ]),
    );
  }
}
