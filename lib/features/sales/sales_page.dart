import 'package:flutter/material.dart';
import '../../data/unified_db.dart';

class SalesPage extends StatefulWidget {
  const SalesPage({super.key});
  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage>
    with SingleTickerProviderStateMixin {
  final db = UnifiedDb.instance;
  late final TabController tabs;
  List<Map<String, Object?>> products = [],
      customers = [],
      deliveries = [],
      returns = [];
  bool loading = true;
  String? loadError;

  @override
  void initState() {
    super.initState();
    tabs = TabController(length: 3, vsync: this);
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
      final p = await d.query('products', where: 'active=1', orderBy: 'name');
      final c = await d.query('customers', orderBy: 'name');
      final ds = await d.rawQuery(
          'SELECT d.*, p.name AS product_name, c.name AS customer_name, (d.quantity-d.returned_quantity) AS net_quantity, (d.quantity-d.returned_quantity)*d.unit_price AS net_total FROM deliveries d JOIN products p ON p.id=d.product_id JOIN customers c ON c.id=d.customer_id ORDER BY d.id DESC LIMIT 100');
      final rs = await d.rawQuery(
          'SELECT r.*, p.name AS product_name, c.name AS customer_name FROM returns r JOIN products p ON p.id=(SELECT product_id FROM deliveries WHERE id=r.delivery_id) JOIN customers c ON c.id=r.customer_id ORDER BY r.id DESC LIMIT 100');
      if (!mounted) return;
      setState(() {
        products = p;
        customers = c;
        deliveries = ds;
        returns = rs;
        loading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'تعذر تحميل المبيعات والتسليمات: $e';
      });
    }
  }

  double _num(Object? v) => (v as num?)?.toDouble() ?? 0;
  Future<double> _suggestedPrice(int customerId, int productId, String state,
      {String ownerType = 'factory'}) async {
    final priceField = ownerType == 'customer'
        ? 'freezing_fee'
        : (state == 'hot' ? 'hot_price' : 'ice_price');
    final d = await db.database;
    final custom = await d.query('customer_prices',
        where: 'customer_id=? AND product_id=?',
        whereArgs: [customerId, productId],
        limit: 1);
    if (custom.isNotEmpty) {
      final v = custom.first[priceField];
      if (v != null) return _num(v);
    }
    final p = products.firstWhere((x) => x['id'] == productId);
    return _num(p[priceField]);
  }

  Future<void> addDelivery() async {
    if (products.isEmpty || customers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أضف المنتجات والعملاء أولاً من البيانات الأساسية.')));
      return;
    }
    int productId = products.first['id'] as int,
        customerId = customers.first['id'] as int;
    String state = 'hot', ownerType = 'factory';
    final qty = TextEditingController(),
        price = TextEditingController(),
        note = TextEditingController();
    String? error;
    price.text = (await _suggestedPrice(customerId, productId, state,
            ownerType: ownerType))
        .toStringAsFixed(2);
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: const Text('تسجيل بيع / تسليم'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    DropdownButtonFormField<int>(
                        value: customerId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'العميل'),
                        items: [
                          for (final c in customers)
                            DropdownMenuItem(
                                value: c['id'] as int,
                                child: Text('${c['name']}'))
                        ],
                        onChanged: (v) async {
                          customerId = v ?? customerId;
                          final suggested = await _suggestedPrice(
                              customerId, productId, state,
                              ownerType: ownerType);
                          setDialog(
                              () => price.text = suggested.toStringAsFixed(2));
                        }),
                    DropdownButtonFormField<int>(
                        value: productId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'المنتج'),
                        items: [
                          for (final p in products)
                            DropdownMenuItem(
                                value: p['id'] as int,
                                child: Text('${p['name']}'))
                        ],
                        onChanged: (v) async {
                          productId = v ?? productId;
                          final suggested = await _suggestedPrice(
                              customerId, productId, state,
                              ownerType: ownerType);
                          setDialog(
                              () => price.text = suggested.toStringAsFixed(2));
                        }),
                    DropdownButtonFormField<String>(
                        value: state,
                        decoration:
                            const InputDecoration(labelText: 'حالة المنتج'),
                        items: const [
                          DropdownMenuItem(value: 'hot', child: Text('حامي')),
                          DropdownMenuItem(value: 'ice', child: Text('ثلج'))
                        ],
                        onChanged: (v) async {
                          state = v ?? state;
                          final suggested = await _suggestedPrice(
                              customerId, productId, state,
                              ownerType: ownerType);
                          setDialog(
                              () => price.text = suggested.toStringAsFixed(2));
                        }),
                    DropdownButtonFormField<String>(
                        value: ownerType,
                        decoration: const InputDecoration(
                            labelText: 'ملكية الدبب المسلّمة'),
                        items: const [
                          DropdownMenuItem(
                              value: 'factory', child: Text('من مخزون المصنع')),
                          DropdownMenuItem(
                              value: 'customer',
                              child: Text('من دبب العميل الموجودة في المصنع'))
                        ],
                        onChanged: (v) async {
                          ownerType = v ?? ownerType;
                          final suggested = await _suggestedPrice(
                              customerId, productId, state,
                              ownerType: ownerType);
                          setDialog(
                              () => price.text = suggested.toStringAsFixed(2));
                        }),
                    TextField(
                        controller: qty,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'الكمية بالدبب')),
                    TextField(
                        controller: price,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                            labelText: ownerType == 'customer'
                                ? 'رسوم التثليج للدبة'
                                : 'سعر البيع للدبة')),
                    TextField(
                        controller: note,
                        decoration: const InputDecoration(
                            labelText: 'ملاحظة (اختياري)')),
                    if (error != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(error!,
                              style: const TextStyle(color: Colors.red))),
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                            ownerType == 'customer'
                                ? 'لدبب العميل: يُستخدم سعر التثليج المخصص للعميل أو السعر الأساسي، ويمكن تعديله.'
                                : 'لدبب المصنع: يُستخدم سعر بيع الحامي أو الثلج المخصص للعميل، ويمكن تعديله.',
                            style: const TextStyle(fontSize: 12))),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          final q = int.tryParse(qty.text.trim());
                          final v = double.tryParse(price.text.trim());
                          if (q == null || q <= 0 || v == null || v < 0) {
                            setDialog(() =>
                                error = 'أدخل كمية صحيحة وسعراً غير سالب.');
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('تسجيل'))
                  ],
                )));
    if (ok == true) {
      try {
        await db.recordDelivery(
            customerId: customerId,
            productId: productId,
            quantity: int.parse(qty.text.trim()),
            unitPrice: double.parse(price.text.trim()),
            state: state,
            ownerType: ownerType,
            ownerId: ownerType == 'factory' ? 0 : customerId);
        await load();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('تم تسجيل التسليم وتحديث ملكية المخزون.')));
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('لم يتم التسجيل: $e')));
      }
    }
    qty.dispose();
    price.dispose();
    note.dispose();
  }

  Future<void> addReturn() async {
    final available = deliveries
        .where((d) => (d['quantity'] as int) > (d['returned_quantity'] as int))
        .toList();
    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('لا توجد تسليمات عليها كمية متبقية للترجيع.')));
      return;
    }
    int deliveryId = available.first['id'] as int;
    final qty = TextEditingController(), note = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: const Text('تسجيل مرتجع'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    DropdownButtonFormField<int>(
                        value: deliveryId,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'التسليم الأصلي'),
                        items: [
                          for (final d in available)
                            DropdownMenuItem(
                                value: d['id'] as int,
                                child: Text(
                                    '#${d['id']} • ${d['customer_name']} • ${d['product_name']} • متبقي ${(d['quantity'] as int) - (d['returned_quantity'] as int)}'))
                        ],
                        onChanged: (v) =>
                            setDialog(() => deliveryId = v ?? deliveryId)),
                    TextField(
                        controller: qty,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'كمية المرتجع')),
                    TextField(
                        controller: note,
                        decoration: const InputDecoration(
                            labelText: 'ملاحظة (اختياري)')),
                    if (error != null)
                      Text(error!, style: const TextStyle(color: Colors.red)),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          final q = int.tryParse(qty.text.trim());
                          final d = available
                              .firstWhere((x) => x['id'] == deliveryId);
                          final remaining = (d['quantity'] as int) -
                              (d['returned_quantity'] as int);
                          if (q == null || q <= 0 || q > remaining) {
                            setDialog(() => error =
                                'الكمية غير صحيحة أو أكبر من المتبقي ($remaining).');
                            return;
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('تأكيد المرتجع'))
                  ],
                )));
    if (ok == true) {
      try {
        await db.recordReturn(
            deliveryId: deliveryId,
            quantity: int.parse(qty.text.trim()),
            note: note.text);
        await load();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content:
                  Text('تم تسجيل المرتجع وإعادة الكمية إلى رصيد مالكها.')));
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('لم يتم تسجيل المرتجع: $e')));
      }
    }
    qty.dispose();
    note.dispose();
  }

  double totalNet() => deliveries.fold<double>(
      0,
      (s, d) =>
          s +
          ((d['quantity'] as int) - (d['returned_quantity'] as int)) *
              _num(d['unit_price']));
  Widget deliveryList() {
    if (deliveries.isEmpty)
      return const Center(child: Text('لا توجد تسليمات مسجلة بعد.'));
    return ListView.builder(
        padding: const EdgeInsets.all(10),
        itemCount: deliveries.length,
        itemBuilder: (ctx, i) {
          final d = deliveries[i];
          final qty = d['quantity'] as int;
          final ret = d['returned_quantity'] as int;
          return Card(
              child: ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text('#${d['id']} • ${d['customer_name']}'),
                  subtitle: Text(
                      '${d['owner_type'] == 'customer' ? 'تثليج' : 'بيع'} • ${d['product_name']} • ${d['product_state'] == 'hot' ? 'حامي' : 'ثلج'} • إجمالي $qty • مرتجع $ret • صافي ${qty - ret}'),
                  trailing: Text(
                      '${(_num(d['unit_price']) * (qty - ret)).toStringAsFixed(0)} ريال',
                      textAlign: TextAlign.end)));
        });
  }

  Widget returnList() {
    if (returns.isEmpty)
      return const Center(child: Text('لا توجد مرتجعات مسجلة بعد.'));
    return ListView.builder(
        padding: const EdgeInsets.all(10),
        itemCount: returns.length,
        itemBuilder: (ctx, i) {
          final r = returns[i];
          return Card(
              child: ListTile(
                  leading: const Icon(Icons.assignment_return_outlined),
                  title: Text('${r['customer_name']} • ${r['product_name']}'),
                  subtitle: Text(
                      'مرتجع من التسليم #${r['delivery_id']} • ${r['quantity']} دبة'),
                  trailing:
                      Text('${_num(r['total']).toStringAsFixed(0)} ريال')));
        });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: const Text('المبيعات والتسليمات'),
            bottom: TabBar(controller: tabs, tabs: const [
              Tab(text: 'التسليمات'),
              Tab(text: 'المرتجعات'),
              Tab(text: 'ملخص')
            ])),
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
                : TabBarView(controller: tabs, children: [
                    deliveryList(),
                    returnList(),
                    ListView(padding: const EdgeInsets.all(16), children: [
                      Card(
                          child: ListTile(
                              title: const Text('عدد عمليات التسليم المعروضة'),
                              trailing: Text('${deliveries.length}'))),
                      Card(
                          child: ListTile(
                              title:
                                  const Text('عدد عمليات المرتجعات المعروضة'),
                              trailing: Text('${returns.length}'))),
                      Card(
                          child: ListTile(
                              title: const Text(
                                  'قيمة المبيعات ورسوم التثليج الصافية المعروضة'),
                              trailing: Text(
                                  '${totalNet().toStringAsFixed(0)} ريال'))),
                      const Card(
                          child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                  'تُضاف قيمة التسليم تلقائياً إلى كشف حساب العميل، ويُسجل المرتجع كرصيد دائن، كما تُخصم التحصيلات والتعويضات النقدية المصروفة من رصيده. راجع شاشة الحسابات للحصول على الرصيد التفصيلي.'))),
                    ])
                  ]),
        floatingActionButton: AnimatedBuilder(
            animation: tabs,
            builder: (context, child) => tabs.index == 1
                ? FloatingActionButton.extended(
                    onPressed: addReturn,
                    icon: const Icon(Icons.assignment_return),
                    label: const Text('مرتجع'))
                : tabs.index == 0
                    ? FloatingActionButton.extended(
                        onPressed: addDelivery,
                        icon: const Icon(Icons.add_shopping_cart),
                        label: const Text('تسليم / بيع'))
                    : const SizedBox.shrink()),
      );
}
