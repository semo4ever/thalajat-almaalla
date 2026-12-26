import 'package:flutter/material.dart';
import '../../data/unified_db.dart';

class DamagePage extends StatefulWidget {
  const DamagePage({super.key});
  @override
  State<DamagePage> createState() => _DamagePageState();
}

class _DamagePageState extends State<DamagePage> {
  final db = UnifiedDb.instance;
  List<Map<String, Object?>> products = [], customers = [], events = [];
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
      final p = await d.query('products', where: 'active=1', orderBy: 'name');
      final c = await d.query('customers', orderBy: 'name');
      final e = await d.rawQuery(
          "SELECT x.*, p.name AS product_name, c.name AS customer_name, COALESCE((SELECT SUM(quantity) FROM compensations WHERE damage_id=x.id AND method='bottles'),0) AS bottles_compensated, COALESCE((SELECT SUM(amount) FROM compensations WHERE damage_id=x.id AND method='cash'),0) AS cash_compensation, COALESCE((SELECT SUM(amount) FROM compensations WHERE damage_id=x.id AND method='cash' AND status='pending'),0) AS pending_cash_amount, (SELECT id FROM compensations WHERE damage_id=x.id AND method='cash' AND status='pending' ORDER BY id LIMIT 1) AS pending_cash_id FROM damage_events x JOIN products p ON p.id=x.product_id JOIN customers c ON c.id=x.customer_id ORDER BY x.id DESC");
      if (!mounted) return;
      setState(() {
        products = p;
        customers = c;
        events = e;
        loading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'تعذر تحميل سجل التالف: $e';
      });
    }
  }

  Future<void> addDamage() async {
    if (products.isEmpty || customers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أضف المنتجات والعملاء أولاً.')));
      return;
    }
    int productId = products.first['id'] as int,
        customerId = customers.first['id'] as int;
    String source = 'customer_incoming';
    final qty = TextEditingController(), note = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: const Text('تسجيل دبب تالفة'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    DropdownButtonFormField<int>(
                        value: customerId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'العميل صاحب الدبب'),
                        items: [
                          for (final c in customers)
                            DropdownMenuItem(
                                value: c['id'] as int,
                                child: Text('${c['name']}'))
                        ],
                        onChanged: (v) =>
                            setDialog(() => customerId = v ?? customerId)),
                    DropdownButtonFormField<int>(
                        value: productId,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'نوع الدبب'),
                        items: [
                          for (final p in products)
                            DropdownMenuItem(
                                value: p['id'] as int,
                                child: Text('${p['name']}'))
                        ],
                        onChanged: (v) =>
                            setDialog(() => productId = v ?? productId)),
                    DropdownButtonFormField<String>(
                        value: source,
                        decoration:
                            const InputDecoration(labelText: 'متى حصل التلف؟'),
                        items: const [
                          DropdownMenuItem(
                              value: 'customer_incoming',
                              child: Text('وصلت تالفة من العميل')),
                          DropdownMenuItem(
                              value: 'during_freezing',
                              child: Text('تلفت أثناء التثليج في المصنع')),
                        ],
                        onChanged: (v) =>
                            setDialog(() => source = v ?? source)),
                    TextField(
                        controller: qty,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'عدد الدبب التالفة')),
                    TextField(
                        controller: note,
                        decoration:
                            const InputDecoration(labelText: 'ملاحظات')),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                    const Text(
                        'تلف التثليج يخصم من رصيد العميل تحت التثليج وينقل إلى تالف. الدبب التالفة الواردة من العميل تُسجل ضمن دبب العميل الموجودة داخل المصنع، ولا تُضاف إلى ملكية المصنع.',
                        style: TextStyle(fontSize: 12)),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          final n = int.tryParse(qty.text.trim());
                          if (n == null || n <= 0) {
                            setDialog(
                                () => error = 'أدخل كمية صحيحة أكبر من صفر.');
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('حفظ التلف'))
                  ],
                )));
    if (ok == true) {
      try {
        await db.recordDamage(
            customerId: customerId,
            productId: productId,
            quantity: int.parse(qty.text.trim()),
            source: source,
            note: note.text.trim().isEmpty ? null : note.text.trim());
        await load();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم تسجيل واقعة التلف.')));
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('لم يتم الحفظ: $e')));
      }
    }
    qty.dispose();
    note.dispose();
  }

  Future<void> payCashCompensation(int compensationId) async {
    try {
      await db.markCashCompensationPaid(compensationId);
      await load();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم صرف التعويض وتسجيل خروجه من الصندوق.')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر صرف التعويض: $e')));
    }
  }

  Future<void> compensate(Map<String, Object?> e) async {
    if (e['source'] != 'during_freezing') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('التعويض متاح للتلف أثناء التثليج فقط في هذه النسخة.')));
      return;
    }
    final id = e['id'] as int,
        total = e['quantity'] as int,
        done = (e['bottles_compensated'] as num).toInt();
    final remaining = total - done;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تعويض كمية التلف بالدبب بالكامل.')));
      return;
    }
    final choice = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
                child: Wrap(children: [
              ListTile(
                  leading: const Icon(Icons.water_drop_outlined),
                  title: const Text('تعويض بدبب حامي'),
                  subtitle: Text('المتبقي: $remaining دبة'),
                  onTap: () => Navigator.pop(ctx, 'bottles')),
              ListTile(
                  leading: const Icon(Icons.payments_outlined),
                  title: const Text('تسجيل تعويض نقدي مستحق'),
                  subtitle: const Text(
                      'يسجل كمستحق غير مصروف، ولا يخصم من الصندوق الآن'),
                  onTap: () => Navigator.pop(ctx, 'cash')),
            ])));
    if (choice == null) return;
    if (choice == 'bottles') {
      final q = TextEditingController(text: remaining.toString());
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تعويض بالدبب'),
                  content: TextField(
                      controller: q,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                          labelText: 'عدد الدبب (حتى $remaining)')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد'))
                  ]));
      if (ok == true) {
        try {
          await db.compensateWithBottles(
              damageId: id, quantity: int.parse(q.text.trim()));
          await load();
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('تم تسجيل التعويض وتحديث ملكية المخزون.')));
        } catch (ex) {
          if (mounted)
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text('تعذر التعويض: $ex')));
        }
      }
      q.dispose();
    } else {
      final amount = TextEditingController();
      final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تعويض نقدي مستحق'),
                  content: TextField(
                      controller: amount,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration:
                          const InputDecoration(labelText: 'المبلغ بالريال')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تسجيل كمستحق'))
                  ]));
      if (ok == true) {
        try {
          await db.compensateWithCash(
              damageId: id,
              amount: double.parse(amount.text.trim()),
              status: 'pending',
              note: 'تعويض نقدي مستحق - لم يصرف بعد');
          await load();
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('تم تسجيل التعويض كمستحق غير مصروف.')));
        } catch (ex) {
          if (mounted)
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text('تعذر التسجيل: $ex')));
        }
      }
      amount.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('التالف والتعويضات')),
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
                : events.isEmpty
                    ? const Center(child: Text('لا توجد وقائع تلف مسجلة بعد.'))
                    : RefreshIndicator(
                        onRefresh: load,
                        child: ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: events.length,
                            itemBuilder: (ctx, i) {
                              final e = events[i];
                              final during = e['source'] == 'during_freezing';
                              final q = e['quantity'];
                              final bottles = e['bottles_compensated'];
                              final cash =
                                  (e['cash_compensation'] as num).toDouble();
                              return Card(
                                  child: Column(children: [
                                ListTile(
                                    leading: Icon(Icons.warning_amber_rounded,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error),
                                    title: Text(
                                        '${e['customer_name']} • ${e['product_name']}'),
                                    subtitle: Text(
                                        '${during ? 'تلف أثناء التثليج' : 'وصلت تالفة من العميل'} • الكمية: $q دبة\nتعويض بالدبب: $bottles • تعويض نقدي مسجل: ${cash.toStringAsFixed(0)} ريال'),
                                    isThreeLine: true),
                                if (during)
                                  Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 0, 16, 10),
                                      child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: OutlinedButton.icon(
                                              onPressed: () => compensate(e),
                                              icon: const Icon(Icons
                                                  .volunteer_activism_outlined),
                                              label:
                                                  const Text('تسجيل تعويض')))),
                                if (e['pending_cash_id'] != null)
                                  Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 0, 16, 10),
                                      child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: FilledButton.tonalIcon(
                                              onPressed: () =>
                                                  payCashCompensation(
                                                      e['pending_cash_id']
                                                          as int),
                                              icon: const Icon(
                                                  Icons.payments_outlined),
                                              label: Text(
                                                  'صرف مستحق نقدي: ${(e['pending_cash_amount'] as num).toStringAsFixed(2)} ريال'))))
                              ]));
                            })),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: addDamage,
            icon: const Icon(Icons.add),
            label: const Text('تسجيل تلف')),
      );
}
