import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/unified_db.dart';

class CashPage extends StatefulWidget {
  const CashPage({super.key});
  @override State<CashPage> createState() => _CashPageState();
}

class _CashPageState extends State<CashPage> {
  final db = UnifiedDb.instance;
  final money = NumberFormat('#,##0.##', 'en');
  List<Map<String, Object?>> rows = [];
  double incoming = 0, outgoing = 0;
  bool loading = true;

  @override void initState() { super.initState(); load(); }

  Future<void> load() async {
    final d = await db.database;
    final data = await d.query('cash_transactions', orderBy: 'created_at DESC, id DESC');
    final totals = await d.rawQuery("SELECT COALESCE(SUM(CASE WHEN direction='in' THEN amount ELSE 0 END),0) AS incoming, COALESCE(SUM(CASE WHEN direction='out' THEN amount ELSE 0 END),0) AS outgoing FROM cash_transactions");
    if (!mounted) return;
    setState(() {
      rows = data;
      incoming = (totals.first['incoming'] as num).toDouble();
      outgoing = (totals.first['outgoing'] as num).toDouble();
      loading = false;
    });
  }

  Future<void> addMovement(String direction) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
      title: Text(direction == 'in' ? 'تسجيل إيراد نقدي' : 'تسجيل مصروف نقدي'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'المبلغ بالريال')),
        TextField(controller: note, decoration: const InputDecoration(labelText: 'البيان / السبب')),
        if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () {
          final a = double.tryParse(amount.text.trim());
          if (a == null || a <= 0 || note.text.trim().isEmpty) { setDialog(() => error = 'أدخل مبلغاً صحيحاً وبياناً للحركة.'); return; }
          Navigator.pop(ctx, true);
        }, child: const Text('حفظ')),
      ],
    )));
    if (ok == true) {
      try {
        await db.recordCashMovement(direction: direction, amount: double.parse(amount.text.trim()), note: note.text.trim());
        await load();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تسجيل حركة الصندوق.')));
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e'))); }
    }
    amount.dispose(); note.dispose();
  }

  String sourceLabel(Object? source) => switch (source) {
    'customer_payment' => 'تحصيل من عميل',
    'supplier_payment' => 'سداد لمورد',
    'compensation' => 'تعويض نقدي',
    'operating_expense' => 'مصروف تشغيلي',
    'non_operating_payment' => 'مصروف / دفعة أخرى',
    'purchase_payment' => 'دفعة شراء',
    'manual' => 'حركة يدوية',
    _ => 'حركة صندوق',
  };

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الصندوق النقدي')),
    body: loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
      onRefresh: load,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
          const Text('الرصيد الحالي للصندوق', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 6),
          Text('${money.format(incoming - outgoing)} ريال', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: incoming >= outgoing ? Colors.green.shade700 : Colors.red.shade700)),
          const Divider(height: 24),
          Row(children: [Expanded(child: _total('إجمالي المقبوضات', incoming, Colors.green)), Expanded(child: _total('إجمالي المصروفات', outgoing, Colors.red))]),
        ]))),
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: () => addMovement('in'), icon: const Icon(Icons.add), label: const Text('إيراد يدوي'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(onPressed: () => addMovement('out'), icon: const Icon(Icons.remove), label: const Text('مصروف يدوي'))),
        ]),
        const Padding(padding: EdgeInsets.only(top: 18, bottom: 8), child: Text('حركات الصندوق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        if (rows.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(20), child: Center(child: Text('لا توجد حركات نقدية مسجلة بعد.')))),
        for (final r in rows) Card(child: ListTile(
          leading: CircleAvatar(backgroundColor: r['direction'] == 'in' ? Colors.green.withOpacity(.12) : Colors.red.withOpacity(.12), child: Icon(r['direction'] == 'in' ? Icons.south_west : Icons.north_east, color: r['direction'] == 'in' ? Colors.green : Colors.red)),
          title: Text((r['note'] as String?)?.isNotEmpty == true ? r['note'] as String : sourceLabel(r['source_type'])),
          subtitle: Text('${sourceLabel(r['source_type'])} • ${r['created_at']}'),
          trailing: Text('${r['direction'] == 'in' ? '+' : '-'}${money.format((r['amount'] as num).toDouble())}', style: TextStyle(fontWeight: FontWeight.bold, color: r['direction'] == 'in' ? Colors.green : Colors.red)),
        )),
      ]),
    ),
  );

  Widget _total(String label, double value, Color color) => Column(children: [Text(label, style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), Text('${money.format(value)} ريال', style: TextStyle(fontWeight: FontWeight.bold, color: color))]);
}
