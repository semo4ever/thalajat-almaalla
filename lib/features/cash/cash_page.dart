import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/unified_db.dart';

class CashPage extends StatefulWidget {
  const CashPage({super.key});
  @override
  State<CashPage> createState() => _CashPageState();
}

class _CashPageState extends State<CashPage> {
  final db = UnifiedDb.instance;
  final money = NumberFormat('#,##0.##', 'en');
  List<Map<String, Object?>> rows = [];
  List<Map<String, Object?>> withdrawals = [];
  double incoming = 0, outgoing = 0;
  double todayWithdrawals = 0, monthWithdrawals = 0;
  bool loading = true;
  String? loadError;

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
      final d = await db.database;
      final data = await d.query('cash_transactions',
          orderBy: 'created_at DESC, id DESC');
      final withdrawalData =
          await d.query('withdrawals', orderBy: 'created_at DESC, id DESC');
      final totals = await d.rawQuery(
          "SELECT COALESCE(SUM(CASE WHEN direction='in' THEN amount ELSE 0 END),0) AS incoming, COALESCE(SUM(CASE WHEN direction='out' THEN amount ELSE 0 END),0) AS outgoing FROM cash_transactions");
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day).toIso8601String();
      final month = DateTime(now.year, now.month, 1).toIso8601String();
      final daily = await d.rawQuery(
          "SELECT COALESCE(SUM(amount),0) AS total FROM withdrawals WHERE created_at>=?",
          [today]);
      final monthly = await d.rawQuery(
          "SELECT COALESCE(SUM(amount),0) AS total FROM withdrawals WHERE created_at>=?",
          [month]);
      if (!mounted) return;
      setState(() {
        rows = data;
        withdrawals = withdrawalData;
        incoming = (totals.first['incoming'] as num).toDouble();
        outgoing = (totals.first['outgoing'] as num).toDouble();
        todayWithdrawals = (daily.first['total'] as num).toDouble();
        monthWithdrawals = (monthly.first['total'] as num).toDouble();
        loading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'تعذر تحميل الصندوق: $e';
      });
    }
  }

  Future<void> withdrawalDialog([Map<String, Object?>? row]) async {
    final amount = TextEditingController(text: '${row?['amount'] ?? ''}');
    final recipient = TextEditingController(text: '${row?['recipient'] ?? ''}');
    final reason = TextEditingController(text: '${row?['reason'] ?? ''}');
    final notes = TextEditingController(text: '${row?['notes'] ?? ''}');
    DateTime date;
    try {
      date =
          row == null ? DateTime.now() : DateTime.parse('${row['created_at']}');
    } catch (_) {
      date = DateTime.now();
    }
    String? error;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: Text(row == null ? 'تسجيل سحب نقدي' : 'تعديل السحب'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: amount,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(labelText: 'المبلغ')),
                    TextField(
                        controller: recipient,
                        decoration:
                            const InputDecoration(labelText: 'اسم المستلم')),
                    TextField(
                        controller: reason,
                        decoration:
                            const InputDecoration(labelText: 'سبب السحب')),
                    TextField(
                        controller: notes,
                        maxLines: 3,
                        decoration:
                            const InputDecoration(labelText: 'ملاحظات')),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                            context: ctx,
                            initialDate: date,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2100));
                        if (picked != null) setDialog(() => date = picked);
                      },
                      icon: const Icon(Icons.calendar_today),
                      label: Text(DateFormat('yyyy/MM/dd').format(date)),
                    ),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          final value = double.tryParse(amount.text.trim());
                          if (value == null ||
                              value <= 0 ||
                              recipient.text.trim().isEmpty ||
                              reason.text.trim().isEmpty) {
                            setDialog(() => error =
                                'أدخل المبلغ والمستلم والسبب بشكل صحيح.');
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('حفظ')),
                  ],
                )));
    if (ok == true) {
      try {
        final value = double.parse(amount.text.trim());
        if (row == null) {
          await db.recordWithdrawal(
              amount: value,
              recipient: recipient.text,
              reason: reason.text,
              notes: notes.text,
              date: date);
        } else {
          await db.updateWithdrawal(
              id: row['id'] as int,
              amount: value,
              recipient: recipient.text,
              reason: reason.text,
              notes: notes.text,
              createdAt: date.toIso8601String());
        }
        await load();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content:
                  Text(row == null ? 'تم تسجيل السحب.' : 'تم تعديل السحب.')));
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('تعذر حفظ السحب: $e')));
      }
    }
    amount.dispose();
    recipient.dispose();
    reason.dispose();
    notes.dispose();
  }

  Future<void> deleteWithdrawal(Map<String, Object?> row) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('حذف السحب'),
              content: const Text('سيتم حذف السحب وحركته من صندوق المصنع.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('حذف')),
              ],
            ));
    if (ok == true) {
      await db.deleteWithdrawal(row['id'] as int);
      await load();
    }
  }

  Future<void> addMovement(String direction) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: Text(direction == 'in'
                      ? 'تسجيل إيراد نقدي'
                      : 'تسجيل مصروف نقدي'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: amount,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'المبلغ بالريال')),
                    TextField(
                        controller: note,
                        decoration:
                            const InputDecoration(labelText: 'البيان / السبب')),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          final a = double.tryParse(amount.text.trim());
                          if (a == null || a <= 0 || note.text.trim().isEmpty) {
                            setDialog(() =>
                                error = 'أدخل مبلغاً صحيحاً وبياناً للحركة.');
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('حفظ')),
                  ],
                )));
    if (ok == true) {
      try {
        await db.recordCashMovement(
            direction: direction,
            amount: double.parse(amount.text.trim()),
            note: note.text.trim());
        await load();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم تسجيل حركة الصندوق.')));
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('تعذر الحفظ: $e')));
      }
    }
    amount.dispose();
    note.dispose();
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الصندوق النقدي')),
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
                : RefreshIndicator(
                    onRefresh: load,
                    child:
                        ListView(padding: const EdgeInsets.all(12), children: [
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(children: [
                                const Text('الرصيد الحالي للصندوق',
                                    style: TextStyle(fontSize: 16)),
                                const SizedBox(height: 6),
                                Text(
                                    '${money.format(incoming - outgoing)} ريال',
                                    style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        color: incoming >= outgoing
                                            ? Colors.green.shade700
                                            : Colors.red.shade700)),
                                const Divider(height: 24),
                                Row(children: [
                                  Expanded(
                                      child: _total('إجمالي المقبوضات',
                                          incoming, Colors.green)),
                                  Expanded(
                                      child: _total('إجمالي المصروفات',
                                          outgoing, Colors.red))
                                ]),
                              ]))),
                      Row(children: [
                        Expanded(
                            child: FilledButton.icon(
                                onPressed: () => addMovement('in'),
                                icon: const Icon(Icons.add),
                                label: const Text('إيراد يدوي'))),
                        const SizedBox(width: 8),
                        Expanded(
                            child: OutlinedButton.icon(
                                onPressed: () => addMovement('out'),
                                icon: const Icon(Icons.remove),
                                label: const Text('مصروف يدوي'))),
                      ]),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                          onPressed: () => withdrawalDialog(),
                          icon: const Icon(Icons.payments_outlined),
                          label: const Text('تسجيل سحب نقدي')),
                      const SizedBox(height: 12),
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(children: [
                                const Text('السحوبات النقدية',
                                    style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Row(children: [
                                  Expanded(
                                      child: _total('اليوم', todayWithdrawals,
                                          Colors.blue)),
                                  Expanded(
                                      child: _total('هذا الشهر',
                                          monthWithdrawals, Colors.indigo)),
                                ]),
                              ]))),
                      if (withdrawals.isEmpty)
                        const Card(
                            child: Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(
                                    child: Text('لا توجد سحوبات مسجلة بعد.'))))
                      else
                        for (final r in withdrawals)
                          Card(
                              child: ListTile(
                            leading: const CircleAvatar(
                                child: Icon(Icons.payments_outlined)),
                            title: Text(
                                '${r['recipient']} • ${money.format((r['amount'] as num).toDouble())} ريال'),
                            subtitle:
                                Text('${r['reason']} • ${r['created_at']}'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) => v == 'edit'
                                  ? withdrawalDialog(r)
                                  : deleteWithdrawal(r),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                    value: 'edit', child: Text('تعديل')),
                                PopupMenuItem(
                                    value: 'delete', child: Text('حذف')),
                              ],
                            ),
                          )),
                      const Padding(
                          padding: EdgeInsets.only(top: 18, bottom: 8),
                          child: Text('حركات الصندوق',
                              style: TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.bold))),
                      if (rows.isEmpty)
                        const Card(
                            child: Padding(
                                padding: EdgeInsets.all(20),
                                child: Center(
                                    child: Text(
                                        'لا توجد حركات نقدية مسجلة بعد.')))),
                      for (var i = 0; i < rows.length; i++)
                        Builder(builder: (_) {
                          final r = rows[i];
                          var newerNet = 0.0;
                          for (var j = 0; j < i; j++) {
                            final newer = rows[j];
                            final value = (newer['amount'] as num).toDouble();
                            newerNet +=
                                newer['direction'] == 'in' ? value : -value;
                          }
                          final balanceAfter = incoming - outgoing - newerNet;
                          return Card(
                              child: ListTile(
                            leading: CircleAvatar(
                                backgroundColor: r['direction'] == 'in'
                                    ? Colors.green.withOpacity(.12)
                                    : Colors.red.withOpacity(.12),
                                child: Icon(
                                    r['direction'] == 'in'
                                        ? Icons.south_west
                                        : Icons.north_east,
                                    color: r['direction'] == 'in'
                                        ? Colors.green
                                        : Colors.red)),
                            title: Text(
                                (r['note'] as String?)?.isNotEmpty == true
                                    ? r['note'] as String
                                    : sourceLabel(r['source_type'])),
                            subtitle: Text(
                                '${sourceLabel(r['source_type'])} • ${r['created_at']}\nالرصيد بعد الحركة: ${money.format(balanceAfter)} ريال'),
                            isThreeLine: true,
                            trailing: Text(
                                '${r['direction'] == 'in' ? '+' : '-'}${money.format((r['amount'] as num).toDouble())}',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: r['direction'] == 'in'
                                        ? Colors.green
                                        : Colors.red)),
                          ));
                        }),
                    ]),
                  ),
      );

  Widget _total(String label, double value, Color color) => Column(children: [
        Text(label, style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 4),
        Text('${money.format(value)} ريال',
            style: TextStyle(fontWeight: FontWeight.bold, color: color))
      ]);
}
