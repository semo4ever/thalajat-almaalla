import 'package:flutter/material.dart';
import '../../data/unified_db.dart';

class MasterDataPage extends StatefulWidget {
  const MasterDataPage({super.key});
  @override State<MasterDataPage> createState() => _MasterDataPageState();
}

class _MasterDataPageState extends State<MasterDataPage> with SingleTickerProviderStateMixin {
  final db = UnifiedDb.instance;
  late final TabController tabs;
  List<Map<String, Object?>> products = [];
  List<Map<String, Object?>> customers = [];
  List<Map<String, Object?>> suppliers = [];
  List<Map<String, Object?>> customerPrices = [];
  bool loading = true;
  String? loadError;

  @override void initState() {
    super.initState();
    tabs = TabController(length: 4, vsync: this);
    load();
  }
  @override void dispose() { tabs.dispose(); super.dispose(); }

  Future<void> load() async {
    if (mounted) setState(() { loading=true; loadError=null; });
    try {
      final d = await db.database;
      final p = await d.query('products', orderBy: 'name');
      final c = await d.query('customers', orderBy: 'name');
      final s = await d.query('suppliers', orderBy: 'name');
      final cp = await d.rawQuery('''SELECT cp.*, c.name AS customer_name, p.name AS product_name
        FROM customer_prices cp JOIN customers c ON c.id=cp.customer_id
        JOIN products p ON p.id=cp.product_id ORDER BY c.name, p.name''');
      if (!mounted) return;
      setState(() { products=p; customers=c; suppliers=s; customerPrices=cp; loading=false; loadError=null; });
    } catch (e) {
      if (!mounted) return;
      setState(() { loading=false; loadError='تعذر تحميل البيانات الأساسية: $e'; });
    }
  }

  Future<void> addProduct() async {
    final name=TextEditingController();
    final purchase=TextEditingController(text:'0');
    final hot=TextEditingController(text:'0');
    final ice=TextEditingController(text:'0');
    final fee=TextEditingController(text:'0');
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('إضافة منتج'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'اسم المنتج')),
        TextField(controller:purchase,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'سعر الشراء')),
        TextField(controller:hot,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'سعر البيع حامي')),
        TextField(controller:ice,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'سعر البيع ثلج')),
        TextField(controller:fee,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'سعر التثليج')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حفظ'))],
    ));
    if(ok==true){
      try {
        await db.addProduct(name:name.text,purchasePrice:double.parse(purchase.text),hotPrice:double.parse(hot.text),icePrice:double.parse(ice.text),freezingFee:double.parse(fee.text));
        await load();
      } catch(e) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الحفظ: $e'))); }
    }
    name.dispose();purchase.dispose();hot.dispose();ice.dispose();fee.dispose();
  }

  Future<void> addCustomer() async {
    final name=TextEditingController(), phone=TextEditingController(), address=TextEditingController();
    const types=['معمل تحلية وتعبئة','بقالة','نقطة بيع','بيع مباشر'];
    String type=types.first;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:const Text('إضافة عميل'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'اسم العميل')),
        DropdownButtonFormField<String>(value:type,decoration:const InputDecoration(labelText:'نوع العميل'),items:[for(final t in types) DropdownMenuItem(value:t,child:Text(t))],onChanged:(v)=>setDialog(()=>type=v??types.first)),
        TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'رقم الهاتف')),
        TextField(controller:address,decoration:const InputDecoration(labelText:'العنوان')),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حفظ'))],
    )));
    if(ok==true){
      try { await db.addCustomer(name:name.text,type:type,phone:phone.text,address:address.text); await load(); }
      catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الحفظ: $e')));}
    }
    name.dispose();phone.dispose();address.dispose();
  }

  Future<void> addSupplier() async {
    final name=TextEditingController(), phone=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('إضافة مورد'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:const InputDecoration(labelText:'اسم المورد')),
        TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'رقم الهاتف')),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('حفظ'))],
    ));
    if(ok==true){
      try { await db.addSupplier(name:name.text,phone:phone.text); await load(); }
      catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('تعذر الحفظ: $e')));}
    }
    name.dispose();phone.dispose();
  }


  Future<void> editProduct(Map<String, Object?> row) async {
    final id = row['id'] as int;
    final name = TextEditingController(text: '${row['name']}');
    final purchase = TextEditingController(text: '${row['purchase_price']}');
    final hot = TextEditingController(text: '${row['hot_price']}');
    final ice = TextEditingController(text: '${row['ice_price']}');
    final fee = TextEditingController(text: '${row['freezing_fee']}');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تعديل المنتج'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المنتج')),
        TextField(controller: purchase, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر الشراء')),
        TextField(controller: hot, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر البيع حامي')),
        TextField(controller: ice, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر البيع ثلج')),
        TextField(controller: fee, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر التثليج')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ التعديلات'))],
    ));
    if (ok == true) {
      try {
        await db.updateProduct(id: id, name: name.text,
          purchasePrice: double.parse(purchase.text), hotPrice: double.parse(hot.text),
          icePrice: double.parse(ice.text), freezingFee: double.parse(fee.text));
        await load();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تعديل المنتج.')));
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر التعديل: $e'))); }
    }
    name.dispose(); purchase.dispose(); hot.dispose(); ice.dispose(); fee.dispose();
  }

  Future<void> editCustomer(Map<String, Object?> row) async {
    final id = row['id'] as int;
    final name = TextEditingController(text: '${row['name']}');
    final phone = TextEditingController(text: '${row['phone'] ?? ''}');
    final address = TextEditingController(text: '${row['address'] ?? ''}');
    const types = ['معمل تحلية وتعبئة', 'بقالة', 'نقطة بيع', 'بيع مباشر'];
    String type = types.contains(row['customer_type']) ? '${row['customer_type']}' : types.first;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
      title: const Text('تعديل بيانات العميل'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم العميل')),
        DropdownButtonFormField<String>(value: type, decoration: const InputDecoration(labelText: 'نوع العميل'),
          items: [for (final t in types) DropdownMenuItem(value: t, child: Text(t))],
          onChanged: (v) => setDialog(() => type = v ?? types.first)),
        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
        TextField(controller: address, decoration: const InputDecoration(labelText: 'العنوان')),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ التعديلات'))],
    )));
    if (ok == true) {
      try {
        await db.updateCustomer(id: id, name: name.text, type: type,
          phone: phone.text, address: address.text);
        await load();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تعديل بيانات العميل.')));
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر التعديل: $e'))); }
    }
    name.dispose(); phone.dispose(); address.dispose();
  }

  Future<void> editSupplier(Map<String, Object?> row) async {
    final id = row['id'] as int;
    final name = TextEditingController(text: '${row['name']}');
    final phone = TextEditingController(text: '${row['phone'] ?? ''}');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تعديل بيانات المورد'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المورد')),
        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ التعديلات'))],
    ));
    if (ok == true) {
      try {
        await db.updateSupplier(id: id, name: name.text, phone: phone.text);
        await load();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تعديل بيانات المورد.')));
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر التعديل: $e'))); }
    }
    name.dispose(); phone.dispose();
  }

  Future<void> addCustomerPrice() async {
    if (customers.isEmpty || products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أضف العملاء والمنتجات أولاً.')));
      return;
    }
    int customerId = customers.first['id'] as int;
    int productId = products.first['id'] as int;
    final hot = TextEditingController();
    final ice = TextEditingController();
    final fee = TextEditingController();
    String? error;
    final existing = customerPrices.where((r) => r['customer_id'] == customerId && r['product_id'] == productId).toList();
    void fillExisting() {
      final row = customerPrices.where((r) => r['customer_id'] == customerId && r['product_id'] == productId).toList();
      hot.text = row.isEmpty || row.first['hot_price'] == null ? '' : '${row.first['hot_price']}';
      ice.text = row.isEmpty || row.first['ice_price'] == null ? '' : '${row.first['ice_price']}';
      fee.text = row.isEmpty || row.first['freezing_fee'] == null ? '' : '${row.first['freezing_fee']}';
    }
    if (existing.isNotEmpty) fillExisting();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
      title: const Text('تسعير خاص لعميل'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<int>(value: customerId, isExpanded: true, decoration: const InputDecoration(labelText: 'العميل'),
          items: [for (final c in customers) DropdownMenuItem(value: c['id'] as int, child: Text('${c['name']}'))],
          onChanged: (v) => setDialog(() { customerId = v ?? customerId; fillExisting(); })),
        DropdownButtonFormField<int>(value: productId, isExpanded: true, decoration: const InputDecoration(labelText: 'المنتج'),
          items: [for (final p in products) DropdownMenuItem(value: p['id'] as int, child: Text('${p['name']}'))],
          onChanged: (v) => setDialog(() { productId = v ?? productId; fillExisting(); })),
        TextField(controller: hot, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر البيع حامي (اتركه فارغاً لاستخدام الأساسي)')),
        TextField(controller: ice, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر البيع ثلج (اتركه فارغاً لاستخدام الأساسي)')),
        TextField(controller: fee, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'رسوم التثليج (اتركه فارغاً لاستخدام الأساسي)')),
        const Padding(padding: EdgeInsets.only(top: 8), child: Text('القيمة الفارغة تعني الرجوع إلى سعر المنتج الأساسي.', style: TextStyle(fontSize: 12))),
        if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () {
          final values = [hot.text.trim(), ice.text.trim(), fee.text.trim()];
          if (values.any((v) => v.isNotEmpty && (double.tryParse(v) == null || double.parse(v) < 0))) {
            setDialog(() => error = 'أدخل أسعاراً صحيحة وغير سالبة، أو اترك الحقل فارغاً.'); return;
          }
          if (values.every((v) => v.isEmpty)) { setDialog(() => error = 'أدخل سعراً واحداً على الأقل.'); return; }
          Navigator.pop(ctx, true);
        }, child: const Text('حفظ التسعير')),
      ],
    )));
    if (ok == true) {
      try {
        final d = await db.database;
        final where = 'customer_id=? AND product_id=?';
        final args = [customerId, productId];
        final row = <String, Object?>{
          'customer_id': customerId, 'product_id': productId,
          'hot_price': hot.text.trim().isEmpty ? null : double.parse(hot.text.trim()),
          'ice_price': ice.text.trim().isEmpty ? null : double.parse(ice.text.trim()),
          'freezing_fee': fee.text.trim().isEmpty ? null : double.parse(fee.text.trim()),
        };
        final count = await d.update('customer_prices', row, where: where, whereArgs: args);
        if (count == 0) await d.insert('customer_prices', row);
        await load();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ أسعار العميل الخاصة.')));
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حفظ التسعير: $e'))); }
    }
    hot.dispose(); ice.dispose(); fee.dispose();
  }

  Widget customerPriceList() => _list(customerPrices,
    (r) => '${r['customer_name']} • ${r['product_name']}',
    (r) => 'حامي: ${r['hot_price'] ?? 'أساسي'}  |  ثلج: ${r['ice_price'] ?? 'أساسي'}  |  تثليج: ${r['freezing_fee'] ?? 'أساسي'}',
    Icons.price_change_outlined);

  Widget productList()=>_list(products, (r)=>'${r['name']}', (r)=>'شراء ${r['purchase_price']}  |  حامي ${r['hot_price']}  |  ثلج ${r['ice_price']}  |  تثليج ${r['freezing_fee']}', Icons.inventory_2_outlined, onTap: editProduct);
  Widget customerList()=>_list(customers, (r)=>'${r['name']}', (r)=>'${r['customer_type']}${r['phone']==null||r['phone']==''?'':'  •  ${r['phone']}' }', Icons.person_outline, onTap: editCustomer);
  Widget supplierList()=>_list(suppliers, (r)=>'${r['name']}', (r)=>'${r['phone']??'لا يوجد رقم هاتف'}', Icons.local_shipping_outlined, onTap: editSupplier);

  Widget _list(List<Map<String,Object?>> rows,String Function(Map<String,Object?>) title,String Function(Map<String,Object?>) subtitle,IconData icon,{Future<void> Function(Map<String,Object?>)? onTap}){
    if(loading)return const Center(child:CircularProgressIndicator());
    if(loadError!=null)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.error_outline,color:Colors.red,size:48),const SizedBox(height:12),Text(loadError!,textAlign:TextAlign.center),const SizedBox(height:12),FilledButton(onPressed:load,child:const Text('إعادة المحاولة'))])));
    if(rows.isEmpty)return const Center(child:Text('لا توجد بيانات بعد. اضغط زر الإضافة للبدء.'));
    return RefreshIndicator(
      onRefresh: load,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: rows.length,
        itemBuilder: (ctx, i) => Card(
          child: ListTile(
            leading: Icon(icon),
            title: Text(title(rows[i])),
            subtitle: Text(subtitle(rows[i])),
            trailing: onTap == null ? null : const Icon(Icons.edit_outlined),
            onTap: onTap == null ? null : () => onTap(rows[i]),
          ),
        ),
      ),
    );
  }

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('البيانات الأساسية'),bottom:TabBar(controller:tabs,tabs:const[
      Tab(text:'المنتجات'),Tab(text:'العملاء'),Tab(text:'الموردون'),Tab(text:'تسعير العملاء')
    ])),
    body:TabBarView(controller:tabs,children:[productList(),customerList(),supplierList(),customerPriceList()]),
    floatingActionButton:FloatingActionButton.extended(
      onPressed:()=>switch(tabs.index){0=>addProduct(),1=>addCustomer(),2=>addSupplier(),_=>addCustomerPrice()},
      icon:const Icon(Icons.add),label:const Text('إضافة'),
    ),
  );
}
