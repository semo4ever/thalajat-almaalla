import 'dart:io';
import 'package:cross_file/cross_file.dart';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../data/unified_db.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});
  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  DateTime from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime to = DateTime.now();
  Map<String, Object?> report = {};
  bool loading = true, exporting = false;
  String? loadError;
  final money = NumberFormat('#,##0.##', 'en');
  final dates = DateFormat('yyyy/MM/dd');
  double val(String k) => (report[k] as num?)?.toDouble() ?? 0;
  int qty(String k) => (report[k] as num?)?.toInt() ?? 0;
  String fmt(double n) => money.format(n);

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
      final r = await UnifiedDb.instance.financialReport(from: from, to: to);
      if (mounted)
        setState(() {
          report = r;
          loading = false;
          loadError = null;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          loading = false;
          loadError = 'تعذر تحميل التقرير: $e';
        });
    }
  }

  Future<void> chooseDate(bool start) async {
    final selected = await showDatePicker(
        context: context,
        initialDate: start ? from : to,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100));
    if (selected == null) return;
    setState(() {
      if (start) {
        from = selected;
      } else {
        to = selected;
      }
    });
    await load();
  }

  void addSheet(Excel excel, String name, List<String> headers,
      List<Map<String, Object?>> rows, List<String> keys) {
    final sheet = excel[name];
    sheet.appendRow(headers.map((v) => TextCellValue(v)).toList());
    for (final row in rows) {
      sheet.appendRow(keys.map((key) {
        final v = row[key];
        if (v == null) return TextCellValue('');
        if (v is int) return IntCellValue(v);
        if (v is num) return DoubleCellValue(v.toDouble());
        return TextCellValue(v.toString());
      }).toList());
    }
  }

  Future<void> exportExcel() async {
    setState(() => exporting = true);
    try {
      final db = UnifiedDb.instance;
      final sales = await db.salesReportRows(from: from, to: to);
      final returns = await db.returnReportRows(from: from, to: to);
      final purchases = await db.purchaseReportRows(from: from, to: to);
      final supplierPayments =
          await db.supplierPaymentReportRows(from: from, to: to);
      final expenses = await db.expenseReportRows(from: from, to: to);
      final stock = await db.currentStockReportRows();
      final excel = Excel.createExcel();
      final summary = excel['الملخص'];
      summary.appendRow([TextCellValue('تقرير ثلاجة المعلا')]);
      summary
          .appendRow([TextCellValue('من'), TextCellValue(dates.format(from))]);
      summary
          .appendRow([TextCellValue('إلى'), TextCellValue(dates.format(to))]);
      final items = <List<Object>>[
        ['إجمالي إيرادات التسليم (بيع + تثليج)', val('sales')],
        ['منها رسوم تثليج دبب العملاء', val('freezing_revenue')],
        ['المرتجعات', val('returns')],
        ['صافي المبيعات', val('net_sales')],
        ['تكلفة بضاعة المصنع المباعة التقديرية', val('cogs')],
        [
          'عدد المنتجات المباعة بلا تكلفة شراء مسجلة',
          qty('missing_cost_products')
        ],
        ['المصروفات التشغيلية', val('operating_expenses')],
        ['التعويضات النقدية المصروفة', val('cash_compensation')],
        ['تكلفة تعويضات الدبب التقديرية', val('bottle_compensation_cost')],
        ['صافي الربح التقديري', val('estimated_profit')],
        ['المشتريات خلال الفترة', val('purchases')],
        ['قيمة مخزون المصنع الحالية', val('stock_value')],
      ];
      for (final row in items) {
        summary.appendRow([
          TextCellValue(row[0].toString()),
          DoubleCellValue((row[1] as num).toDouble())
        ]);
      }
      addSheet(
          excel,
          'المبيعات',
          [
            'التاريخ',
            'العميل',
            'المنتج',
            'الكمية',
            'الحالة',
            'سعر الوحدة',
            'الإجمالي'
          ],
          sales,
          [
            'date',
            'customer',
            'product',
            'quantity',
            'state',
            'unit_price',
            'total'
          ]);
      addSheet(
          excel,
          'المرتجعات',
          [
            'التاريخ',
            'العميل',
            'المنتج',
            'الكمية',
            'سعر الوحدة',
            'الإجمالي',
            'البيان'
          ],
          returns,
          [
            'date',
            'customer',
            'product',
            'quantity',
            'unit_price',
            'total',
            'note'
          ]);
      addSheet(
          excel,
          'المشتريات',
          [
            'التاريخ',
            'المورد',
            'المنتج',
            'الكمية',
            'سعر الوحدة',
            'الإجمالي',
            'المدفوع عند تسجيل الفاتورة',
            'المتبقي عند تسجيل الفاتورة'
          ],
          purchases,
          [
            'date',
            'supplier',
            'product',
            'quantity',
            'unit_price',
            'total',
            'paid',
            'remaining'
          ]);
      addSheet(
          excel,
          'سداد الموردين',
          ['التاريخ', 'المورد', 'المبلغ', 'البيان'],
          supplierPayments,
          ['date', 'supplier', 'amount', 'note']);
      addSheet(
          excel,
          'المصروفات',
          ['التاريخ', 'التصنيف', 'المبلغ', 'النوع', 'البيان'],
          expenses,
          ['date', 'category', 'amount', 'kind', 'note']);
      addSheet(
          excel,
          'المخزون الحالي',
          [
            'المنتج',
            'الحالة',
            'الموقع',
            'المالك',
            'الكمية',
            'متوسط التكلفة',
            'القيمة التقديرية'
          ],
          stock,
          [
            'product',
            'state',
            'location',
            'owner',
            'quantity',
            'average_cost',
            'estimated_value'
          ]);
      final bytes = excel.encode();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final dir = await getTemporaryDirectory();
      final file = File(
          '${dir.path}/thalajat_report_${DateTime.now().millisecondsSinceEpoch}.xlsx');
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)],
          text:
              'تقرير ثلاجة المعلا من ${dates.format(from)} إلى ${dates.format(to)}');
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('فشل تصدير Excel: $e')));
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Widget metric(String title, String key, IconData icon,
          {bool highlight = false}) =>
      Card(
          child: ListTile(
        leading: Icon(icon, color: highlight ? Colors.teal : null),
        title: Text(title),
        subtitle: Text('${fmt(val(key))} ريال',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: highlight ? Colors.teal : null)),
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('التقارير والأرباح')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : loadError != null
                ? Center(
                    child: Padding(
                        padding: const EdgeInsets.all(24),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.error_outline,
                              color: Colors.red, size: 48),
                          const SizedBox(height: 12),
                          Text(loadError!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton(
                              onPressed: load,
                              child: const Text('إعادة المحاولة')),
                        ])))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('الفترة الزمنية',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    Expanded(
                                        child: OutlinedButton.icon(
                                            onPressed: () => chooseDate(true),
                                            icon: const Icon(
                                                Icons.calendar_today),
                                            label: Text(
                                                'من ${dates.format(from)}'))),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: OutlinedButton.icon(
                                            onPressed: () => chooseDate(false),
                                            icon: const Icon(Icons.event),
                                            label: Text(
                                                'إلى ${dates.format(to)}'))),
                                  ]),
                                  TextButton.icon(
                                      onPressed: load,
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('تحديث التقرير')),
                                ]))),
                    const Text('الأداء المالي للفترة',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                    metric('صافي الربح التقديري', 'estimated_profit',
                        Icons.trending_up,
                        highlight: true),
                    metric('إجمالي إيرادات التسليم (بيع + تثليج)', 'sales',
                        Icons.point_of_sale),
                    metric('منها رسوم تثليج دبب العملاء', 'freezing_revenue',
                        Icons.ac_unit),
                    metric('المرتجعات', 'returns', Icons.assignment_return),
                    metric('صافي المبيعات', 'net_sales', Icons.receipt_long),
                    metric('تكلفة بضاعة المصنع المباعة التقديرية', 'cogs',
                        Icons.inventory_2),
                    metric('المصروفات التشغيلية', 'operating_expenses',
                        Icons.money_off),
                    metric('التعويضات النقدية المصروفة', 'cash_compensation',
                        Icons.payments_outlined),
                    metric('تكلفة تعويضات الدبب التقديرية',
                        'bottle_compensation_cost', Icons.water_drop_outlined),
                    const Divider(height: 28),
                    const Text('المشتريات والصندوق والمخزون',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 18)),
                    metric('المشتريات خلال الفترة', 'purchases',
                        Icons.shopping_cart_outlined),
                    metric('المقبوضات النقدية', 'cash_in', Icons.call_received),
                    metric('المدفوعات النقدية', 'cash_out', Icons.call_made),
                    metric('قيمة مخزون المصنع التقديرية حالياً', 'stock_value',
                        Icons.warehouse_outlined),
                    ListTile(
                        title: const Text('كمية مخزون المصنع الحالية'),
                        trailing: Text('${qty('stock_quantity')} دبة')),
                    if (qty('missing_cost_products') > 0)
                      Card(
                          child: ListTile(
                              leading: const Icon(Icons.warning_amber,
                                  color: Colors.orange),
                              title: const Text('تنبيه: تكلفة شراء غير مسجلة'),
                              subtitle: Text(
                                  'يوجد ${qty('missing_cost_products')} منتج مباع دون سجل مشتريات سابق؛ قد يكون الربح التقديري أعلى من الحقيقي.'))),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                        onPressed: exporting ? null : exportExcel,
                        icon: exporting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.file_download_outlined),
                        label: Text(exporting
                            ? 'جارٍ تجهيز Excel...'
                            : 'تصدير التقارير إلى Excel')),
                    const SizedBox(height: 12),
                    const Text(
                        'ملاحظة: الربح تقديري ويستخدم متوسط تكلفة الشراء المسجلة لكل منتج حتى نهاية الفترة. قيمة المخزون تخص الرصيد الحالي وليست رصيداً تاريخياً. لا تُعد المشتريات كلها مصروفاً على الربح؛ تُحسب تكلفة الكمية المباعة والتعويضات بالدبب فقط. للحصول على ربح محاسبي دقيق يلزم تسجيل كل المشتريات والتكاليف دون نقص.',
                        style: TextStyle(color: Colors.grey)),
                  ]),
      );
}
