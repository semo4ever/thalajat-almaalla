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
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Map<String, int> counts = {};
  Map<String, Object?> todayReport = {};
  int frozenQuantity = 0;
  int hotQuantity = 0;
  bool loading = true;
  String? loadError;
  final money = NumberFormat('#,##0.##', 'en');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  Future<void> load() async {
    if (mounted)
      setState(() {
        loading = true;
        loadError = null;
      });
    try {
      final now = DateTime.now();
      final results = await Future.wait([
        UnifiedDb.instance.counts(),
        UnifiedDb.instance.financialReport(
            from: DateTime(now.year, now.month, now.day), to: now),
        UnifiedDb.instance.stockOverview(),
      ]);
      if (!mounted) return;
      setState(() {
        counts = results[0] as Map<String, int>;
        todayReport = results[1] as Map<String, Object?>;
        final stock = results[2] as List<Map<String, Object?>>;
        frozenQuantity = stock
            .where((r) =>
                r['location'] == 'factory' && r['product_state'] == 'ice')
            .fold(0, (n, r) => n + ((r['quantity'] as num?)?.toInt() ?? 0));
        hotQuantity = stock
            .where((r) =>
                r['location'] == 'factory' && r['product_state'] == 'hot')
            .fold(0, (n, r) => n + ((r['quantity'] as num?)?.toInt() ?? 0));
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'تعذر تحميل ملخص اليوم: $e';
      });
    }
  }

  double reportAmount(String key) =>
      (todayReport[key] as num?)?.toDouble() ?? 0;
  String reportText(String key) => '${money.format(reportAmount(key))} د';

  Future<void> openPage(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    await load();
  }

  Widget stockCard(
          String title, int quantity, List<Color> colors, IconData icon) =>
      Expanded(
          child: Container(
        height: 112,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
                color: colors.last.withOpacity(.22),
                blurRadius: 12,
                offset: const Offset(0, 6))
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: const Color(0xff1769aa), size: 28),
          const Spacer(),
          Text(title,
              style: const TextStyle(color: Color(0xff16324f), fontSize: 12)),
          Text('$quantity دبة',
              style: const TextStyle(
                  color: Color(0xff16324f),
                  fontSize: 21,
                  fontWeight: FontWeight.w900)),
        ]),
      ));

  Widget metric(String title, String key, IconData icon, Color color) =>
      Expanded(
          child: Container(
        margin: const EdgeInsets.all(4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: color.withOpacity(.10),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(.18)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color),
          const SizedBox(height: 7),
          Text(title,
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 3),
          FittedBox(
              child: Text(reportText(key),
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 16))),
        ]),
      ));

  Widget module(String title, IconData icon, Widget page, Color color) =>
      InkWell(
        onTap: () => openPage(page),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 92,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xffdbeafa)),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                    color: color.withOpacity(.12), shape: BoxShape.circle),
                child: Icon(icon, color: color)),
            const SizedBox(height: 7),
            Text(title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                maxLines: 2),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('ثلاجة المعلا'),
          centerTitle: true,
          actions: [
            IconButton(
                onPressed: load,
                tooltip: 'تحديث',
                icon: const Icon(Icons.refresh)),
          ]),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : loadError != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.error_outline,
                            size: 48, color: Colors.red),
                        const SizedBox(height: 10),
                        Text(loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                            onPressed: load,
                            child: const Text('إعادة المحاولة')),
                      ])))
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    children: [
                      Container(
                        height: 210,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                              colors: [
                                Color(0xff0753a4),
                                Color(0xff42a9ef),
                                Color(0xffdff4ff)
                              ],
                              stops: [
                                0,
                                .72,
                                1
                              ]),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Stack(children: [
                          Positioned(
                              right: 16,
                              top: 22,
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: const [
                                    Text('ثلاجة المعلا',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 29,
                                            fontWeight: FontWeight.w900)),
                                    SizedBox(height: 3),
                                    Text('أسامة فؤاد',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700)),
                                    SizedBox(height: 18),
                                    Text('جودة.. برودة.. ثقة',
                                        style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800)),
                                  ])),
                          Positioned(
                              left: -4,
                              bottom: -26,
                              child: Image.asset('assets/polar_bear.png',
                                  width: 170, height: 170)),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      Row(children: [
                        stockCard(
                            'المخزون المثلج',
                            frozenQuantity,
                            const [Color(0xff82cff8), Color(0xffd7efff)],
                            Icons.ac_unit),
                        const SizedBox(width: 10),
                        stockCard(
                            'المخزون الحامي',
                            hotQuantity,
                            const [Color(0xffefb04b), Color(0xffffe0a8)],
                            Icons.local_fire_department_outlined),
                      ]),
                      const SizedBox(height: 16),
                      Text(
                          'ملخص اليوم • ${DateFormat('yyyy/MM/dd').format(DateTime.now())}',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 6),
                      Row(children: [
                        metric('المبيعات', 'net_sales', Icons.point_of_sale,
                            Colors.blue),
                        metric('التحصيل', 'cash_in', Icons.payments_outlined,
                            Colors.teal),
                      ]),
                      const SizedBox(height: 4),
                      Row(children: [
                        metric('المصروفات', 'cash_out', Icons.outbox_outlined,
                            Colors.orange),
                        metric('الأرباح', 'estimated_profit', Icons.trending_up,
                            Colors.green),
                      ]),
                      const SizedBox(height: 16),
                      const Text('إدارة المصنع',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: .88,
                        children: [
                          module('البيانات الأساسية', Icons.tune,
                              const MasterDataPage(), const Color(0xff1769aa)),
                          module('المخزون والتثليج', Icons.warehouse_outlined,
                              const InventoryPage(), const Color(0xff0277bd)),
                          module('المبيعات', Icons.point_of_sale_outlined,
                              const SalesPage(), const Color(0xff00838f)),
                          module('الحسابات', Icons.account_balance_outlined,
                              const AccountsPage(), const Color(0xff3949ab)),
                          module(
                              'الصندوق والسحوبات',
                              Icons.account_balance_wallet_outlined,
                              const CashPage(),
                              const Color(0xff6d4c41)),
                          module('التالف', Icons.health_and_safety_outlined,
                              const DamagePage(), const Color(0xffef6c00)),
                          module('التقارير', Icons.assessment_outlined,
                              const ReportsPage(), const Color(0xff7b1fa2)),
                          module('النسخ الاحتياطي', Icons.backup_outlined,
                              const BackupPage(), const Color(0xff546e7a)),
                        ],
                      ),
                    ],
                  )),
    );
  }
}
