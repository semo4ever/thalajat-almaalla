import 'dart:io';
import 'package:cross_file/cross_file.dart';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../data/unified_db.dart';

class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key});
  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage>
    with SingleTickerProviderStateMixin {
  final db = UnifiedDb.instance;
  late final TabController tabs;
  List<Map<String, Object?>> customers = [],
      suppliers = [],
      products = [],
      rows = [];
  int? selectedId;
  double balance = 0;
  bool loading = true, exporting = false;
  String? loadError;
  bool get isCustomer => tabs.index == 0;
  @override
  void initState() {
    super.initState();
    tabs = TabController(length: 2, vsync: this)..addListener(() => load());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (mounted)
      setState(() {
        loading = true;
        loadError = null;
      });
    try {
      final d = await db.database;
      final c = await d.query('customers', orderBy: 'name');
      final s = await d.query('suppliers', orderBy: 'name');
      final p = await d.query('products', orderBy: 'name');
      final list = tabs.index == 0 ? c : s;
      int? id = selectedId;
      if (id == null || !list.any((x) => x['id'] == id))
        id = list.isEmpty ? null : list.first['id'] as int;
      List<Map<String, Object?>> ledger = [];
      double b = 0;
      if (id != null) {
        ledger = tabs.index == 0
            ? await db.customerLedger(id)
            : await db.supplierLedger(id);
        b = tabs.index == 0
            ? await db.customerBalance(id)
            : await db.supplierBalance(id);
      }
      if (!mounted) return;
      setState(() {
        customers = c;
        suppliers = s;
        products = p;
        selectedId = id;
        rows = ledger;
        balance = b;
        loading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'تعذر تحميل الحسابات: $e';
      });
    }
  }

  Future<void> addPurchase() async {
    if (selectedId == null || products.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('أضف منتجات أولاً لتسجيل فاتورة شراء.')));
      }
      return;
    }
    int productId = products.first['id'] as int;
    final quantity = TextEditingController();
    final unitPrice = TextEditingController();
    final paid = TextEditingController(text: '0');
    final note = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: const Text('تسجيل فاتورة شراء'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    DropdownButtonFormField<int>(
                      value: productId,
                      decoration: const InputDecoration(labelText: 'المنتج'),
                      items: [
                        for (final p in products)
                          DropdownMenuItem(
                              value: p['id'] as int,
                              child: Text('${p['name']}'))
                      ],
                      onChanged: (v) =>
                          setDialog(() => productId = v ?? productId),
                    ),
                    TextField(
                        controller: quantity,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'الكمية')),
                    TextField(
                        controller: unitPrice,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'سعر الوحدة')),
                    TextField(
                        controller: paid,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'المدفوع الآن')),
                    TextField(
                        controller: note,
                        decoration:
                            const InputDecoration(labelText: 'ملاحظات')),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          final q = int.tryParse(quantity.text.trim());
                          final u = double.tryParse(unitPrice.text.trim());
                          final p = double.tryParse(paid.text.trim());
                          if (q == null ||
                              q <= 0 ||
                              u == null ||
                              u < 0 ||
                              p == null ||
                              p < 0 ||
                              p > q * u) {
                            setDialog(() =>
                                error = 'تحقق من الكمية والسعر والمدفوع.');
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('حفظ')),
                  ],
                )));
    if (ok == true) {
      try {
        await db.recordPurchase(
          supplierId: selectedId!,
          productId: productId,
          quantity: int.parse(quantity.text.trim()),
          unitPrice: double.parse(unitPrice.text.trim()),
          paid: double.parse(paid.text.trim()),
          note: note.text.trim().isEmpty ? null : note.text.trim(),
        );
        await load();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('تم تسجيل فاتورة الشراء وتحديث الحساب والمخزون.')));
        }
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('تعذر حفظ الشراء: $e')));
      }
    }
    quantity.dispose();
    unitPrice.dispose();
    paid.dispose();
    note.dispose();
  }

  Future<void> addPayment() async {
    if (selectedId == null) return;
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(
                  isCustomer ? 'تسجيل تحصيل من العميل' : 'تسجيل سداد للمورد'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: amount,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'المبلغ بالريال')),
                TextField(
                    controller: note,
                    decoration:
                        const InputDecoration(labelText: 'ملاحظات (اختياري)')),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('حفظ'))
              ],
            ));
    if (ok == true) {
      try {
        final value = double.parse(amount.text.trim());
        if (isCustomer) {
          await db.recordCustomerPayment(
              customerId: selectedId!,
              amount: value,
              note: note.text.trim().isEmpty ? null : note.text.trim());
        } else {
          await db.recordSupplierPayment(
              supplierId: selectedId!,
              amount: value,
              note: note.text.trim().isEmpty ? null : note.text.trim());
        }
        await load();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('تم تسجيل الحركة وتحديث الصندوق وكشف الحساب.')));
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e')));
      }
    }
    amount.dispose();
    note.dispose();
  }

  Future<void> exportStatement() async {
    if (selectedId == null || exporting) return;
    setState(() => exporting = true);
    try {
      final partyName = (tabs.index == 0 ? customers : suppliers)
          .firstWhere((x) => x['id'] == selectedId)['name']
          .toString();
      final excel = Excel.createExcel();
      final sheet = excel['كشف الحساب'];
      sheet.appendRow([TextCellValue('ثلاجة المعلا - كشف حساب')]);
      sheet.appendRow([
        TextCellValue(isCustomer ? 'العميل' : 'المورد'),
        TextCellValue(partyName)
      ]);
      sheet.appendRow(
          [TextCellValue('الرصيد الحالي'), DoubleCellValue(balance)]);
      sheet.appendRow([
        TextCellValue('التاريخ'),
        TextCellValue('الحركة'),
        TextCellValue('التفاصيل'),
        TextCellValue('الكمية'),
        TextCellValue('عليه'),
        TextCellValue('له')
      ]);
      for (final r in rows) {
        final debit = (r['debit'] as num?)?.toDouble() ?? 0;
        final credit = (r['credit'] as num?)?.toDouble() ?? 0;
        final quantity = (r['quantity'] as num?)?.toInt() ?? 0;
        sheet.appendRow([
          TextCellValue('${r['date'] ?? ''}'),
          TextCellValue('${r['title'] ?? ''}'),
          TextCellValue('${r['details'] ?? ''}'),
          IntCellValue(quantity),
          DoubleCellValue(debit),
          DoubleCellValue(credit),
        ]);
      }
      final bytes = excel.encode();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final dir = await getTemporaryDirectory();
      final safeName = partyName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final file = File(
          '${dir.path}/كشف_حساب_${safeName}_${DateTime.now().millisecondsSinceEpoch}.xlsx');
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(file.path)],
          text: 'كشف حساب ${isCustomer ? 'العميل' : 'المورد'}: $partyName');
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر تصدير كشف الحساب: $e')));
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: const Text('حسابات العملاء والموردين'),
            bottom: TabBar(
                controller: tabs,
                tabs: const [Tab(text: 'العملاء'), Tab(text: 'الموردون')])),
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
                : Builder(builder: (context) {
                    final list = tabs.index == 0 ? customers : suppliers;
                    if (list.isEmpty)
                      return Center(
                          child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                        isCustomer
                                            ? Icons.people_outline
                                            : Icons.local_shipping_outlined,
                                        size: 64,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary),
                                    const SizedBox(height: 12),
                                    Text(
                                        isCustomer
                                            ? 'لا يوجد عملاء بعد'
                                            : 'لا يوجد موردون بعد',
                                        style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 6),
                                    Text(
                                        isCustomer
                                            ? 'أضف عملاً من البيانات الأساسية ليظهر هنا.'
                                            : 'أضف مورداً من البيانات الأساسية ليظهر هنا.',
                                        textAlign: TextAlign.center),
                                  ])));
                    return Column(children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                          child: DropdownButtonFormField<int>(
                              value: selectedId,
                              isExpanded: true,
                              decoration: InputDecoration(
                                  labelText: isCustomer
                                      ? 'اختر العميل'
                                      : 'اختر المورد'),
                              items: [
                                for (final x in list)
                                  DropdownMenuItem(
                                      value: x['id'] as int,
                                      child: Text('${x['name']}'))
                              ],
                              onChanged: (v) async {
                                selectedId = v;
                                await load();
                              })),
                      Card(
                          margin: const EdgeInsets.all(12),
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(children: [
                                Text(
                                    isCustomer
                                        ? 'الرصيد على العميل'
                                        : 'الرصيد المستحق للمورد',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                const SizedBox(height: 6),
                                Text('${balance.toStringAsFixed(2)} ريال',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                            color: balance > 0
                                                ? Theme.of(context)
                                                    .colorScheme
                                                    .primary
                                                : null)),
                                Text(
                                    balance > 0
                                        ? (isCustomer
                                            ? 'العميل مدين للمصنع'
                                            : 'المصنع مدين للمورد')
                                        : balance < 0
                                            ? (isCustomer
                                                ? 'رصيد دائن للعميل'
                                                : 'رصيد مدفوع مقدماً للمورد')
                                            : 'الحساب متوازن',
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                              ]))),
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Wrap(
                              alignment: WrapAlignment.start,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                const Text('كشف الحساب',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 17)),
                                IconButton(
                                    onPressed:
                                        exporting ? null : exportStatement,
                                    tooltip: 'تصدير كشف الحساب Excel',
                                    icon: exporting
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2))
                                        : const Icon(
                                            Icons.file_download_outlined)),
                                if (!isCustomer)
                                  OutlinedButton.icon(
                                      onPressed: addPurchase,
                                      icon: const Icon(
                                          Icons.shopping_cart_outlined),
                                      label: const Text('فاتورة شراء')),
                                FilledButton.icon(
                                    onPressed: addPayment,
                                    icon: const Icon(Icons.add),
                                    label: Text(isCustomer
                                        ? 'تسجيل تحصيل'
                                        : 'تسجيل سداد')),
                              ])),
                      const Divider(),
                      Expanded(
                          child: rows.isEmpty
                              ? const Center(
                                  child: Text('لا توجد حركات مالية مسجلة.'))
                              : RefreshIndicator(
                                  onRefresh: load,
                                  child: ListView.builder(
                                      itemCount: rows.length,
                                      itemBuilder: (ctx, i) {
                                        final r = rows[i];
                                        final debit =
                                            (r['debit'] as num).toDouble();
                                        final credit =
                                            (r['credit'] as num).toDouble();
                                        return ListTile(
                                            dense: true,
                                            leading: Icon(
                                                debit > 0
                                                    ? Icons.arrow_upward
                                                    : Icons.arrow_downward,
                                                color: debit > 0
                                                    ? Colors.orange
                                                    : Colors.green),
                                            title: Text(
                                                '${r['title']} • ${r['details']}'),
                                            subtitle: Text(
                                                '${r['date']}${(r['quantity'] as num) != 0 ? ' • الكمية: ${r['quantity']}' : ''}'),
                                            trailing: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                children: [
                                                  if (debit > 0)
                                                    Text(
                                                        'عليه ${debit.toStringAsFixed(2)}',
                                                        style: const TextStyle(
                                                            color:
                                                                Colors.orange)),
                                                  if (credit > 0)
                                                    Text(
                                                        'له ${credit.toStringAsFixed(2)}',
                                                        style: const TextStyle(
                                                            color:
                                                                Colors.green))
                                                ]));
                                      }))),
                    ]);
                  }),
      );
}
