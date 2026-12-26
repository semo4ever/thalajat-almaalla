import 'package:flutter/material.dart';
import '../../data/unified_db.dart';

class InventoryPage extends StatefulWidget {
  const InventoryPage({super.key});
  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  final db = UnifiedDb.instance;
  List<Map<String, Object?>> balances = [],
      products = [],
      customers = [],
      movements = [],
      stocktakes = [];
  bool loading = true;
  String? loadError;
  final TextEditingController searchController = TextEditingController();
  String searchText = '';

  List<Map<String, Object?>> get filteredBalances {
    final q = searchText.trim().toLowerCase();
    if (q.isEmpty) return balances;
    return balances.where((b) {
      final text = [
        b['product_name'],
        b['owner_name'],
        b['location'],
        b['product_state'],
        b['quantity'],
        stateName('${b['product_state']}'),
        locationName('${b['location']}'),
      ].join(' ').toLowerCase();
      return text.contains(q);
    }).toList();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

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
      final database = await db.database;
      final b = await db.stockOverview();
      final p =
          await database.query('products', where: 'active=1', orderBy: 'name');
      final c = await database.query('customers', orderBy: 'name');
      final m = await db.stockMovementHistory(limit: 100);
      final s = await db.stocktakeHistory(limit: 100);
      if (!mounted) return;
      setState(() {
        balances = b;
        products = p;
        customers = c;
        movements = m;
        stocktakes = s;
        loading = false;
        loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = 'تعذر تحميل المخزون: $e';
      });
    }
  }

  int totalWhere(bool Function(Map<String, Object?>) test) => balances
      .where(test)
      .fold<int>(0, (sum, row) => sum + (row['quantity'] as int));

  String stateName(String value) => switch (value) {
        'hot' => 'حامي',
        'freezing' => 'تحت التثليج',
        'ice' => 'ثلج جاهز',
        'damaged' => 'تالف',
        _ => value,
      };
  String locationName(String value) =>
      value == 'factory' ? 'داخل المصنع' : 'مع العميل';
  String movementName(String value) => switch (value) {
        'purchase' => 'شراء للمصنع',
        'delivery' => 'تسليم للعميل',
        'return' => 'مرتجع من العميل',
        'compensation' => 'تعويض بالدبب',
        'freezing_start' => 'بدء التثليج',
        'freezing_complete' => 'إنهاء التثليج',
        'ice_handover' => 'تسليم الثلج',
        'damage_during_freezing' => 'تلف أثناء التثليج',
        'damaged_customer_incoming' => 'استلام دبب تالفة من العميل',
        'stocktake_increase' => 'زيادة حسب الجرد',
        'stocktake_decrease' => 'نقص حسب الجرد',
        _ => value,
      };

  Future<void> operation(int mode) async {
    if (products.isEmpty || (mode == 2 && customers.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أضف المنتجات والعملاء أولاً.')));
      return;
    }
    int productId = products.first['id'] as int;
    int customerId = customers.isEmpty ? 0 : customers.first['id'] as int;
    String ownerType = mode == 2 ? 'customer' : 'factory';
    final quantity = TextEditingController();
    final note = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
              builder: (ctx, setDialog) => AlertDialog(
                title: Text(switch (mode) {
                  0 => 'إدخال الدبب للتثليج',
                  1 => 'إنهاء التثليج',
                  _ => 'تسليم الدبب المثلجة للعميل'
                }),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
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
                      onChanged: (v) =>
                          setDialog(() => productId = v ?? productId)),
                  if (mode != 2)
                    DropdownButtonFormField<String>(
                        value: ownerType,
                        decoration:
                            const InputDecoration(labelText: 'ملكية الدبب'),
                        items: const [
                          DropdownMenuItem(
                              value: 'factory', child: Text('مخزون المصنع')),
                          DropdownMenuItem(
                              value: 'customer',
                              child: Text('دبب مملوكة لعميل'))
                        ],
                        onChanged: (v) =>
                            setDialog(() => ownerType = v ?? ownerType)),
                  if (mode == 2 || ownerType == 'customer')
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
                        onChanged: (v) =>
                            setDialog(() => customerId = v ?? customerId)),
                  TextField(
                      controller: quantity,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'الكمية بالدبب')),
                  Builder(builder: (_) {
                    final sourceLocation = mode == 0
                        ? (ownerType == 'factory' ? 'factory' : 'customer')
                        : 'factory';
                    final sourceState = mode == 0
                        ? 'hot'
                        : mode == 1
                            ? 'freezing'
                            : 'ice';
                    final available = balances
                        .where((b) =>
                            b['product_id'] == productId &&
                            b['owner_type'] ==
                                (mode == 2 ? 'customer' : ownerType) &&
                            (mode == 2
                                ? b['owner_id'] == customerId
                                : ownerType == 'factory' ||
                                    b['owner_id'] == customerId) &&
                            b['location'] == sourceLocation &&
                            b['product_state'] == sourceState)
                        .fold<int>(0, (sum, b) => sum + (b['quantity'] as int));
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('الرصيد المتاح لهذه العملية: $available دبة',
                          style: TextStyle(
                              color: available > 0
                                  ? Colors.blue.shade700
                                  : Colors.red.shade700)),
                    );
                  }),
                  TextField(
                      controller: note,
                      decoration:
                          const InputDecoration(labelText: 'ملاحظة (اختياري)')),
                  if (error != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(error!,
                            style: const TextStyle(color: Colors.red))),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        final q = int.tryParse(quantity.text.trim());
                        if (q == null || q <= 0) {
                          setDialog(
                              () => error = 'أدخل كمية صحيحة أكبر من صفر');
                          return;
                        }
                        Navigator.pop(ctx, true);
                      },
                      child: const Text('تنفيذ')),
                ],
              ),
            ));
    if (ok == true) {
      try {
        final q = int.parse(quantity.text.trim());
        if (mode == 0) {
          await db.startFreezing(
              productId: productId,
              ownerType: ownerType,
              ownerId: ownerType == 'factory' ? 0 : customerId,
              quantity: q,
              note: note.text);
        } else if (mode == 1) {
          await db.finishFreezing(
              productId: productId,
              ownerType: ownerType,
              ownerId: ownerType == 'factory' ? 0 : customerId,
              quantity: q,
              note: note.text);
        } else {
          await db.handoverIceToCustomer(
              productId: productId,
              customerId: customerId,
              quantity: q,
              note: note.text);
        }
        await load();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم تسجيل حركة المخزون بنجاح.')));
      } catch (e) {
        if (!mounted) return;
        final message = e is StateError
            ? e.message.toString()
            : e is ArgumentError
                ? (e.message?.toString() ?? 'بيانات العملية غير صحيحة')
                : 'تعذر تنفيذ العملية، راجع الكمية والرصيد ثم حاول مرة أخرى';
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    }
    quantity.dispose();
    note.dispose();
  }

  Future<void> stocktake() async {
    if (products.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('أضف المنتجات أولاً.')));
      return;
    }
    int productId = products.first['id'] as int;
    String ownerType = 'factory', location = 'factory', state = 'hot';
    int customerId = customers.isEmpty ? 0 : customers.first['id'] as int;
    final actual = TextEditingController();
    final note = TextEditingController();
    String? error;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
              builder: (ctx, setDialog) => AlertDialog(
                title: const Text('الجرد الفعلي وتسوية المخزون'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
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
                      onChanged: (v) =>
                          setDialog(() => productId = v ?? productId)),
                  DropdownButtonFormField<String>(
                      value: ownerType,
                      decoration:
                          const InputDecoration(labelText: 'ملكية الدبب'),
                      items: const [
                        DropdownMenuItem(
                            value: 'factory', child: Text('مخزون المصنع')),
                        DropdownMenuItem(
                            value: 'customer', child: Text('دبب مملوكة لعميل'))
                      ],
                      onChanged: (v) => setDialog(() {
                            ownerType = v ?? ownerType;
                            if (ownerType == 'factory')
                              customerId = 0;
                            else if (customerId == 0 && customers.isNotEmpty)
                              customerId = customers.first['id'] as int;
                          })),
                  if (ownerType == 'customer')
                    DropdownButtonFormField<int>(
                        value: customerId == 0 ? null : customerId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'العميل'),
                        items: [
                          for (final c in customers)
                            DropdownMenuItem(
                                value: c['id'] as int,
                                child: Text('${c['name']}'))
                        ],
                        onChanged: (v) =>
                            setDialog(() => customerId = v ?? customerId)),
                  DropdownButtonFormField<String>(
                      value: location,
                      decoration: const InputDecoration(labelText: 'الموقع'),
                      items: const [
                        DropdownMenuItem(
                            value: 'factory', child: Text('داخل المصنع')),
                        DropdownMenuItem(
                            value: 'customer',
                            child: Text('خارج المصنع / مع العميل'))
                      ],
                      onChanged: (v) =>
                          setDialog(() => location = v ?? location)),
                  DropdownButtonFormField<String>(
                      value: state,
                      decoration:
                          const InputDecoration(labelText: 'حالة الدبب'),
                      items: const [
                        DropdownMenuItem(value: 'hot', child: Text('حامي')),
                        DropdownMenuItem(
                            value: 'freezing', child: Text('تحت التثليج')),
                        DropdownMenuItem(value: 'ice', child: Text('ثلج جاهز')),
                        DropdownMenuItem(value: 'damaged', child: Text('تالف'))
                      ],
                      onChanged: (v) => setDialog(() => state = v ?? state)),
                  TextField(
                      controller: actual,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'الكمية الفعلية بعد العد')),
                  TextField(
                      controller: note,
                      decoration:
                          const InputDecoration(labelText: 'ملاحظة (اختياري)')),
                  if (error != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(error!,
                            style: const TextStyle(color: Colors.red))),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        final q = int.tryParse(actual.text.trim());
                        if (q == null || q < 0) {
                          setDialog(
                              () => error = 'أدخل كمية صحيحة (صفر أو أكثر)');
                          return;
                        }
                        if (ownerType == 'customer' && customerId == 0) {
                          setDialog(() => error = 'اختر العميل');
                          return;
                        }
                        if ((ownerType == 'factory' &&
                                location == 'customer') ||
                            (ownerType == 'customer' &&
                                location == 'customer' &&
                                state == 'freezing')) {
                          // Allowed combinations remain explicit; no implicit ownership changes.
                        }
                        Navigator.pop(ctx, true);
                      },
                      child: const Text('حفظ الجرد وتسوية الرصيد')),
                ],
              ),
            ));
    if (ok == true) {
      try {
        await db.recordStocktake(
            productId: productId,
            ownerType: ownerType,
            ownerId: ownerType == 'factory' ? 0 : customerId,
            location: location,
            state: state,
            actualQuantity: int.parse(actual.text.trim()),
            note: note.text);
        await load();
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('تم حفظ الجرد وتسوية المخزون.')));
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('لم يتم حفظ الجرد: $e')));
      }
    }
    actual.dispose();
    note.dispose();
  }

  Widget summaryTile(String label, int value, IconData icon) => Card(
        child: ListTile(
            leading: Icon(icon),
            title: Text(label),
            trailing: Text('$value دبة',
                style: const TextStyle(fontWeight: FontWeight.bold))),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المخزون والتثليج'), actions: [
          IconButton(onPressed: load, icon: const Icon(Icons.refresh))
        ]),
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
                      const Card(
                          child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                  'الأرصدة مفصولة حسب مالك الدبب ومكانها وحالتها. دبب العميل الموجودة داخل المصنع لا تُحسب ضمن مخزون المصنع المملوك له.'))),
                      const Padding(
                          padding: EdgeInsets.fromLTRB(4, 8, 4, 4),
                          child: Text('ملخص الكميات الحالية',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.bold))),
                      summaryTile(
                          'مخزون المصنع المملوك له',
                          totalWhere((b) =>
                              b['owner_type'] == 'factory' &&
                              b['location'] == 'factory'),
                          Icons.inventory_2_outlined),
                      summaryTile(
                          'دبب العملاء داخل المصنع',
                          totalWhere((b) =>
                              b['owner_type'] == 'customer' &&
                              b['location'] == 'factory'),
                          Icons.store_outlined),
                      summaryTile(
                          'دبب العملاء خارج المصنع',
                          totalWhere((b) =>
                              b['owner_type'] == 'customer' &&
                              b['location'] == 'customer'),
                          Icons.people_outline),
                      summaryTile(
                          'تحت التثليج داخل المصنع',
                          totalWhere((b) =>
                              b['location'] == 'factory' &&
                              b['product_state'] == 'freezing'),
                          Icons.ac_unit),
                      summaryTile(
                          'ثلج جاهز داخل المصنع',
                          totalWhere((b) =>
                              b['location'] == 'factory' &&
                              b['product_state'] == 'ice'),
                          Icons.ac_unit),
                      summaryTile(
                          'دبب تالفة داخل المصنع',
                          totalWhere((b) =>
                              b['location'] == 'factory' &&
                              b['product_state'] == 'damaged'),
                          Icons.warning_amber_outlined),
                      const Divider(height: 28),
                      const Padding(
                          padding: EdgeInsets.fromLTRB(4, 0, 4, 4),
                          child: Text('تفصيل الأرصدة حسب المالك والحالة',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.bold))),
                      TextField(
                        controller: searchController,
                        onChanged: (value) =>
                            setState(() => searchText = value),
                        decoration: InputDecoration(
                          hintText: 'ابحث عن منتج أو عميل أو حالة أو موقع...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: searchText.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    searchController.clear();
                                    setState(() => searchText = '');
                                  },
                                  icon: const Icon(Icons.close),
                                  tooltip: 'مسح البحث',
                                ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (balances.isEmpty)
                        const Card(
                            child: Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('لا توجد أرصدة مخزون مسجلة بعد.'))),
                      if (balances.isNotEmpty && filteredBalances.isEmpty)
                        const Card(
                            child: Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('لا توجد أرصدة تطابق البحث.'))),
                      for (final b in filteredBalances)
                        Card(
                            child: ListTile(
                          leading: const Icon(Icons.inventory_2_outlined),
                          title: Text(
                              '${b['product_name']}  •  ${b['quantity']} دبة',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                              '${b['owner_name']}  |  ${locationName('${b['location']}')}  |  ${stateName('${b['product_state']}')}'),
                        )),
                      const Divider(height: 28),
                      const Padding(
                          padding: EdgeInsets.fromLTRB(4, 0, 4, 4),
                          child: Text('آخر عمليات الجرد الفعلي',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.bold))),
                      if (stocktakes.isEmpty)
                        const Card(
                            child: Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('لا توجد عمليات جرد مسجلة.'))),
                      for (final s in stocktakes)
                        Card(
                            child: ListTile(
                          leading: Icon((s['difference'] as int) == 0
                              ? Icons.check_circle_outline
                              : Icons.tune),
                          title: Text(
                              '${s['product_name']} • ${s['actual_quantity']} دبة فعلية',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                              'النظام: ${s['system_quantity']} | الفرق: ${s['difference']} | ${s['owner_name']} | ${locationName('${s['location']}')} | ${stateName('${s['product_state']}')}\\n${s['created_at']}'),
                          isThreeLine: true,
                        )),
                      const Divider(height: 28),
                      const Padding(
                          padding: EdgeInsets.fromLTRB(4, 0, 4, 4),
                          child: Text('آخر 100 حركة مخزون',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.bold))),
                      if (movements.isEmpty)
                        const Card(
                            child: Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('لا توجد حركات مخزون مسجلة.'))),
                      for (final m in movements)
                        Card(
                            child: ListTile(
                          leading: const Icon(Icons.swap_horiz),
                          title: Text(
                              '${movementName('${m['movement_type']}')} • ${m['product_name']}'),
                          subtitle: Text(
                              '${m['quantity']} دبة | من: ${m['from_owner_name']} (${m['from_location'] ?? '—'}) إلى: ${m['to_owner_name']} (${m['to_location'] ?? '—'})\n${m['created_at']}'),
                          isThreeLine: true,
                        )),
                    ]),
                  ),
        bottomNavigationBar: SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                            onPressed: stocktake,
                            icon: const Icon(Icons.fact_check_outlined),
                            label: const Text('الجرد الفعلي وتسوية المخزون'))),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: FilledButton.icon(
                              onPressed: () => operation(0),
                              icon: const Icon(Icons.ac_unit),
                              label: const Text('بدء التثليج'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: FilledButton.tonalIcon(
                              onPressed: () => operation(1),
                              icon: const Icon(Icons.done),
                              label: const Text('إنهاء التثليج')))
                    ]),
                    const SizedBox(height: 8),
                    SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                            onPressed: () => operation(2),
                            icon: const Icon(Icons.outbox),
                            label: const Text('تسليم الثلج للعميل'))),
                  ],
                ))),
      );
}
