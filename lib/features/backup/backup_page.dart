import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:cross_file/cross_file.dart';
import 'package:share_plus/share_plus.dart';
import '../../data/unified_db.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});
  @override State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool busy = false;

  Future<void> exportBackup() async {
    setState(() => busy = true);
    try {
      final file = await UnifiedDb.instance.createBackupFile();
      await Share.shareXFiles([XFile(file.path)], text: 'النسخة الاحتياطية لبيانات ثلاجة المعلا');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تجهيز النسخة الاحتياطية للمشاركة أو الحفظ')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء النسخة الاحتياطية: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> importBackup() async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('استعادة نسخة احتياطية'),
      content: const Text('ستُستبدل البيانات الحالية بالبيانات الموجودة في النسخة المختارة. يُفضّل تصدير نسخة من بياناتك الحالية أولاً. هل تريد المتابعة؟'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('متابعة'))],
    ));
    if (confirmed != true) return;
    setState(() => busy = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['db', 'sqlite'], withData: true);
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) throw StateError('تعذر قراءة الملف المحدد');
      await UnifiedDb.instance.restoreBackupBytes(bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة الاحتياطية بنجاح. أعد فتح التطبيق لتحديث جميع الشاشات.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('فشلت الاستعادة ولم تُقبل النسخة: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Icon(Icons.backup_outlined, size: 64),
      const SizedBox(height: 12),
      const Text('حافظ على بيانات المصنع', textAlign: TextAlign.center,
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('أنشئ نسخة من قاعدة البيانات تشمل المنتجات والعملاء والموردين والمخزون والمبيعات والحسابات والصندوق. احفظها خارج الهاتف أو انقلها إلى هاتف آخر.', textAlign: TextAlign.center),
      const SizedBox(height: 24),
      FilledButton.icon(onPressed: busy ? null : exportBackup,
        icon: const Icon(Icons.save_alt), label: const Text('إنشاء نسخة احتياطية')),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: busy ? null : importBackup,
        icon: const Icon(Icons.restore), label: const Text('استعادة نسخة احتياطية')),
      if (busy) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
      const SizedBox(height: 20),
      const Card(child: Padding(padding: EdgeInsets.all(12), child: Text('مهم: الاستعادة تستبدل البيانات الموجودة حالياً. لا تحذف التطبيق أو بياناته قبل التأكد من حفظ نسخة احتياطية خارج الهاتف. النسخة الاحتياطية تحتوي بيانات حسابات المصنع؛ احتفظ بها في مكان آمن.'))),
    ]),
  );
}
