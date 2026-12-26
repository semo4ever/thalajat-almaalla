import 'package:flutter/material.dart';
import '../../data/unified_db.dart';

class MasterDataPage extends StatefulWidget {
  const MasterDataPage({super.key});

  @override
  State<MasterDataPage> createState() => _MasterDataPageState();
}

class _MasterDataPageState extends State<MasterDataPage>
    with SingleTickerProviderStateMixin {
  final db = UnifiedDb.instance;
  late final TabController tabs;
  List<Map<String, Object?>> types = [],
      products = [],
      customers = [],
      suppliers = [],
      prices = [];
  bool loading = true;
  String? error;
  final search = TextEditingController();

  @override
  void initState() {
    super.initState();
    tabs = TabController(length: 5, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  void dispose() {
    tabs.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final d = await db.database;
      final loadedTypes = await d.query('product_types', orderBy: 'name');
      final loadedProducts = await d.rawQuery('''SELECT p.*, t.name AS type_name
        FROM products p LEFT JOIN product_types t ON t.id=p.type_id ORDER BY p.name''');
      final loadedCustomers = await d.query('customers', orderBy: 'name');
      final loadedSuppliers = await d.query('suppliers', orderBy: 'name');
      final loadedPrices = await d.rawQuery(
          '''SELECT cp.*, c.name AS customer_name, p.name AS product_name
        FROM customer_prices cp JOIN customers c ON c.id=cp.customer_id
        JOIN products p ON p.id=cp.product_id ORDER BY c.name,p.name''');
      if (!mounted) return;
      setState(() {
        types = loadedTypes;
        products = loadedProducts;
        customers = loadedCustomers;
        suppliers = loadedSuppliers;
        prices = loadedPrices;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'تعذر تحميل البيانات الأساسية: $e';
        loading = false;
      });
      return;
    }
  }

  void message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Colors.red.shade700 : null,
    ));
  }

  Future<bool> confirm(String text) async =>
      await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('تأكيد الحذف'),
                content: Text(text),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('حذف')),
                ],
              )) ??
      false;

  String? nameError(String value) =>
      value.trim().isEmpty ? 'الحقل مطلوب' : null;
  double? parsePrice(String value) =>
      value.trim().isEmpty ? 0.0 : double.tryParse(value);

  Future<void> typeDialog([Map<String, Object?>? row]) async {
    final name = TextEditingController(text: '${row?['name'] ?? ''}');
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(row == null ? 'إضافة نوع دبب' : 'تعديل نوع الدبب'),
              content: TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'اسم النوع')),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () => nameError(name.text) == null
                        ? Navigator.pop(ctx, true)
                        : null,
                    child: const Text('حفظ'))
              ],
            ));
    if (ok == true) {
      try {
        if (row == null)
          await db.addProductType(name.text);
        else
          await db.updateProductType(row['id'] as int, name.text);
        await load();
        message(row == null ? 'تمت إضافة النوع.' : 'تم تعديل النوع.');
      } catch (e) {
        message('تعذر الحفظ: $e', error: true);
      }
    }
    name.dispose();
  }

  Future<void> productDialog([Map<String, Object?>? row]) async {
    if (types.isEmpty) {
      message('أضف نوع دبب أولاً.', error: true);
      tabs.animateTo(0);
      return;
    }
    final name = TextEditingController(text: '${row?['name'] ?? ''}');
    final purchase =
        TextEditingController(text: '${row?['purchase_price'] ?? 0}');
    final hot = TextEditingController(text: '${row?['hot_price'] ?? 0}');
    final ice = TextEditingController(text: '${row?['ice_price'] ?? 0}');
    final fee = TextEditingController(text: '${row?['freezing_fee'] ?? 0}');
    int typeId = (row?['type_id'] as int?) ?? types.first['id'] as int;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: Text(row == null ? 'إضافة منتج' : 'تعديل منتج'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: name,
                        decoration:
                            const InputDecoration(labelText: 'اسم المنتج')),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<int>(
                        value: typeId,
                        decoration:
                            const InputDecoration(labelText: 'نوع الدبة'),
                        items: [
                          for (final t in types)
                            DropdownMenuItem(
                                value: t['id'] as int,
                                child: Text('${t['name']}'))
                        ],
                        onChanged: (v) =>
                            setDialog(() => typeId = v ?? typeId)),
                    const SizedBox(height: 8),
                    TextField(
                        controller: purchase,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'سعر التكلفة')),
                    TextField(
                        controller: hot,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'سعر البيع حامي')),
                    TextField(
                        controller: ice,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'سعر البيع مثلج')),
                    TextField(
                        controller: fee,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'سعر التثليج')),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          final values = [
                            purchase.text,
                            hot.text,
                            ice.text,
                            fee.text
                          ].map(parsePrice).toList();
                          if (nameError(name.text) != null ||
                              values.any((v) => v == null || v! < 0)) return;
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('حفظ')),
                  ],
                )));
    if (ok == true) {
      try {
        final values = [purchase.text, hot.text, ice.text, fee.text]
            .map(parsePrice)
            .toList();
        if (row == null)
          await db.addProduct(
              name: name.text,
              purchasePrice: values[0]!,
              hotPrice: values[1]!,
              icePrice: values[2]!,
              freezingFee: values[3]!,
              typeId: typeId);
        else
          await db.updateProduct(
              id: row['id'] as int,
              name: name.text,
              purchasePrice: values[0]!,
              hotPrice: values[1]!,
              icePrice: values[2]!,
              freezingFee: values[3]!,
              typeId: typeId);
        await load();
        message(row == null ? 'تمت إضافة المنتج.' : 'تم تعديل المنتج.');
      } catch (e) {
        message('تعذر الحفظ: $e', error: true);
      }
    }
    for (final c in [name, purchase, hot, ice, fee]) c.dispose();
  }

  Future<void> partyDialog(String kind, [Map<String, Object?>? row]) async {
    final name = TextEditingController(text: '${row?['name'] ?? ''}');
    final phone = TextEditingController(text: '${row?['phone'] ?? ''}');
    final address = TextEditingController(text: '${row?['address'] ?? ''}');
    final supplyType =
        TextEditingController(text: '${row?['supply_type'] ?? ''}');
    final notes = TextEditingController(text: '${row?['notes'] ?? ''}');
    const types = ['معمل تحلية وتعبئة', 'بقالة', 'نقطة بيع', 'بيع مباشر'];
    String customerType = types.contains(row?['customer_type'])
        ? '${row?['customer_type']}'
        : types.first;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: Text(row == null
                      ? (kind == 'customer' ? 'إضافة عميل' : 'إضافة مورد')
                      : (kind == 'customer' ? 'تعديل عميل' : 'تعديل مورد')),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: name,
                        decoration: InputDecoration(
                            labelText: kind == 'customer'
                                ? 'اسم العميل'
                                : 'اسم المورد')),
                    if (kind == 'customer') ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                          value: customerType,
                          decoration:
                              const InputDecoration(labelText: 'نوع العميل'),
                          items: [
                            for (final t in types)
                              DropdownMenuItem(value: t, child: Text(t))
                          ],
                          onChanged: (v) => setDialog(
                              () => customerType = v ?? customerType)),
                    ],
                    TextField(
                        controller: phone,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'رقم الهاتف')),
                    if (kind == 'customer')
                      TextField(
                          controller: address,
                          decoration:
                              const InputDecoration(labelText: 'العنوان'))
                    else ...[
                      TextField(
                          controller: address,
                          decoration:
                              const InputDecoration(labelText: 'العنوان')),
                      TextField(
                          controller: supplyType,
                          decoration:
                              const InputDecoration(labelText: 'نوع التوريد')),
                      TextField(
                          controller: notes,
                          maxLines: 3,
                          decoration:
                              const InputDecoration(labelText: 'ملاحظات')),
                    ],
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => nameError(name.text) == null
                            ? Navigator.pop(ctx, true)
                            : null,
                        child: const Text('حفظ'))
                  ],
                )));
    if (ok == true) {
      try {
        if (kind == 'customer') {
          if (row == null)
            await db.addCustomer(
                name: name.text,
                type: customerType,
                phone: phone.text,
                address: address.text);
          else
            await db.updateCustomer(
                id: row['id'] as int,
                name: name.text,
                type: customerType,
                phone: phone.text,
                address: address.text);
        } else {
          if (row == null) {
            await db.addSupplier(
                name: name.text,
                phone: phone.text,
                address: address.text,
                supplyType: supplyType.text,
                notes: notes.text);
          } else {
            await db.updateSupplier(
                id: row['id'] as int,
                name: name.text,
                phone: phone.text,
                address: address.text,
                supplyType: supplyType.text,
                notes: notes.text);
          }
        }
        await load();
        message(row == null ? 'تمت الإضافة.' : 'تم التعديل.');
      } catch (e) {
        message('تعذر الحفظ: $e', error: true);
      }
    }
    name.dispose();
    phone.dispose();
    address.dispose();
    supplyType.dispose();
    notes.dispose();
  }

  Future<void> deleteRow(String kind, Map<String, Object?> row) async {
    if (!await confirm(
        'سيتم حذف السجل فقط إذا لم يكن مرتبطًا ببيانات أخرى محفوظة.')) return;
    try {
      if (kind == 'type') await db.deleteProductType(row['id'] as int);
      if (kind == 'product') await db.deleteProduct(row['id'] as int);
      if (kind == 'customer') await db.deleteCustomer(row['id'] as int);
      if (kind == 'supplier') await db.deleteSupplier(row['id'] as int);
      if (kind == 'price') {
        final d = await db.database;
        await d
            .delete('customer_prices', where: 'id=?', whereArgs: [row['id']]);
      }
      await load();
      message('تم الحذف.');
    } catch (e) {
      message('$e', error: true);
    }
  }

  Future<void> priceDialog([Map<String, Object?>? row]) async {
    if (customers.isEmpty || products.isEmpty) {
      message('أضف العملاء والمنتجات أولاً.', error: true);
      return;
    }
    int customerId =
        (row?['customer_id'] as int?) ?? customers.first['id'] as int;
    int productId = (row?['product_id'] as int?) ?? products.first['id'] as int;
    final hot = TextEditingController(text: '${row?['hot_price'] ?? ''}');
    final ice = TextEditingController(text: '${row?['ice_price'] ?? ''}');
    final fee = TextEditingController(text: '${row?['freezing_fee'] ?? ''}');
    String errorText = '';
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                  title: const Text('تسعير خاص للعميل'),
                  content: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    DropdownButtonFormField<int>(
                        value: customerId,
                        decoration: const InputDecoration(labelText: 'العميل'),
                        items: [
                          for (final c in customers)
                            DropdownMenuItem(
                                value: c['id'] as int,
                                child: Text('${c['name']}'))
                        ],
                        onChanged: (v) =>
                            setDialog(() => customerId = v ?? customerId)),
                    const SizedBox(height: 8),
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
                            setDialog(() => productId = v ?? productId)),
                    TextField(
                        controller: hot,
                        decoration: const InputDecoration(
                            labelText: 'سعر حامي (فارغ = الأساسي)'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true)),
                    TextField(
                        controller: ice,
                        decoration: const InputDecoration(
                            labelText: 'سعر مثلج (فارغ = الأساسي)'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true)),
                    TextField(
                        controller: fee,
                        decoration: const InputDecoration(
                            labelText: 'التثليج (فارغ = الأساسي)'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true)),
                    if (errorText.isNotEmpty)
                      Text(errorText,
                          style: const TextStyle(color: Colors.red)),
                  ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          for (final v in [hot.text, ice.text, fee.text]) {
                            if (v.trim().isNotEmpty &&
                                (double.tryParse(v) == null ||
                                    double.parse(v) < 0)) {
                              setDialog(() =>
                                  errorText = 'أدخل أسعاراً صحيحة وغير سالبة');
                              return;
                            }
                          }
                          Navigator.pop(ctx, true);
                        },
                        child: const Text('حفظ'))
                  ],
                )));
    if (ok == true) {
      try {
        final d = await db.database;
        final data = <String, Object?>{
          'customer_id': customerId,
          'product_id': productId,
          'hot_price': hot.text.trim().isEmpty ? null : double.parse(hot.text),
          'ice_price': ice.text.trim().isEmpty ? null : double.parse(ice.text),
          'freezing_fee':
              fee.text.trim().isEmpty ? null : double.parse(fee.text),
        };
        final count = await d.update('customer_prices', data,
            where: 'customer_id=? AND product_id=?',
            whereArgs: [customerId, productId]);
        if (count == 0) await d.insert('customer_prices', data);
        await load();
        message('تم حفظ التسعير.');
      } catch (e) {
        message('تعذر الحفظ: $e', error: true);
      }
    }
    hot.dispose();
    ice.dispose();
    fee.dispose();
  }

  bool matches(Map<String, Object?> row) {
    final q = search.text.trim();
    if (q.isEmpty) return true;
    return row.values.any((v) => '${v ?? ''}'.contains(q));
  }

  Widget actions(String kind, Map<String, Object?> row, VoidCallback edit) =>
      PopupMenuButton<String>(
        onSelected: (v) => v == 'edit' ? edit() : deleteRow(kind, row),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('تعديل')),
          PopupMenuItem(value: 'delete', child: Text('حذف'))
        ],
      );

  Widget list(
      List<Map<String, Object?>> rows,
      String Function(Map<String, Object?>) title,
      String Function(Map<String, Object?>) subtitle,
      IconData icon,
      String kind,
      VoidCallback Function(Map<String, Object?>) edit) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null)
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 48),
                const SizedBox(height: 12),
                Text(error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: load, child: const Text('إعادة المحاولة')),
              ])));
    final filtered = rows.where(matches).toList();
    if (filtered.isEmpty) {
      final searching = search.text.trim().isNotEmpty;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(searching ? Icons.search_off : icon,
                size: 68, color: const Color(0xff1769aa).withOpacity(.55)),
            const SizedBox(height: 12),
            Text(
                searching
                    ? 'لا توجد بيانات مطابقة للبحث'
                    : 'لا توجد بيانات بعد',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(searching ? 'جرّب عبارة بحث أخرى.' : 'اضغط زر الإضافة للبدء.',
                textAlign: TextAlign.center),
          ]),
        ),
      );
    }
    return RefreshIndicator(
        onRefresh: load,
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: filtered.length,
          itemBuilder: (_, i) => Card(
              child: ListTile(
            leading: CircleAvatar(child: Icon(icon)),
            title: Text(title(filtered[i]),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(subtitle(filtered[i]), maxLines: 2),
            trailing: actions(kind, filtered[i], edit(filtered[i])),
          )),
        ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('البيانات الأساسية'),
          bottom: TabBar(
            controller: tabs,
            isScrollable: true,
            tabs: const [
              Tab(text: 'أنواع الدبب'),
              Tab(text: 'المنتجات'),
              Tab(text: 'العملاء'),
              Tab(text: 'الموردون'),
              Tab(text: 'تسعير العملاء')
            ],
          )),
      body: Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'بحث في السجل الحالي'),
            )),
        Expanded(
            child: TabBarView(controller: tabs, children: [
          list(types, (r) => '${r['name']}', (_) => 'نوع دبب',
              Icons.category_outlined, 'type', (r) => () => typeDialog(r)),
          list(
              products,
              (r) => '${r['name']}',
              (r) =>
                  '${r['type_name'] ?? 'بدون نوع'} • تكلفة ${r['purchase_price']} • حامي ${r['hot_price']} • مثلج ${r['ice_price']} • تثليج ${r['freezing_fee']}',
              Icons.inventory_2_outlined,
              'product',
              (r) => () => productDialog(r)),
          list(
              customers,
              (r) => '${r['name']}',
              (r) =>
                  '${r['customer_type'] ?? ''}${(r['phone'] ?? '').toString().isEmpty ? '' : ' • ${r['phone']}'}',
              Icons.person_outline,
              'customer',
              (r) => () => partyDialog('customer', r)),
          list(
              suppliers,
              (r) => '${r['name']}',
              (r) => (r['phone'] ?? '').toString().isEmpty
                  ? 'بدون رقم هاتف'
                  : '${r['phone']}',
              Icons.local_shipping_outlined,
              'supplier',
              (r) => () => partyDialog('supplier', r)),
          list(
              prices,
              (r) => '${r['customer_name']} • ${r['product_name']}',
              (r) =>
                  'حامي ${r['hot_price'] ?? 'أساسي'} | مثلج ${r['ice_price'] ?? 'أساسي'} | تثليج ${r['freezing_fee'] ?? 'أساسي'}',
              Icons.price_change_outlined,
              'price',
              (r) => () => priceDialog(r)),
        ])),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => switch (tabs.index) {
          0 => typeDialog(),
          1 => productDialog(),
          2 => partyDialog('customer'),
          3 => partyDialog('supplier'),
          _ => priceDialog(),
        },
        icon: const Icon(Icons.add),
        label: const Text('إضافة'),
      ),
    );
  }
}
