import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class UnifiedDb {
  UnifiedDb._();
  static final instance = UnifiedDb._();
  Database? _db;

  Future<void> _ensureColumns(
      Database db, String table, Map<String, String> required) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final existing = info.map((row) => row['name'] as String).toSet();
    for (final entry in required.entries) {
      if (!existing.contains(entry.key)) {
        await db.execute(
            'ALTER TABLE $table ADD COLUMN ${entry.key} ${entry.value}');
      }
    }
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    final path = join(await getDatabasesPath(), 'almaalla_unified_v11.db');
    _db = await openDatabase(
      path,
      version: 1,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onOpen: (db) async {
        await db.execute('''CREATE TABLE IF NOT EXISTS product_types(
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, created_at TEXT NOT NULL)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS products(
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
          image_path TEXT, active INTEGER NOT NULL DEFAULT 1,
          purchase_price REAL NOT NULL DEFAULT 0,
          hot_price REAL NOT NULL DEFAULT 0, ice_price REAL NOT NULL DEFAULT 0,
          freezing_fee REAL NOT NULL DEFAULT 0, type_id INTEGER REFERENCES product_types(id), created_at TEXT NOT NULL)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS customers(
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
          customer_type TEXT NOT NULL, phone TEXT, address TEXT, notes TEXT,
          created_at TEXT NOT NULL)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS suppliers(
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
          phone TEXT, address TEXT, notes TEXT, supply_type TEXT, created_at TEXT NOT NULL)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS customer_prices(
          id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id),
          product_id INTEGER NOT NULL REFERENCES products(id),
          hot_price REAL, ice_price REAL, freezing_fee REAL,
          UNIQUE(customer_id, product_id))''');
        await db.execute('''CREATE TABLE IF NOT EXISTS purchase_batches(
          id INTEGER PRIMARY KEY AUTOINCREMENT, supplier_id INTEGER NOT NULL REFERENCES suppliers(id),
          product_id INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0),
          unit_price REAL NOT NULL CHECK(unit_price>=0), total REAL NOT NULL,
          paid REAL NOT NULL DEFAULT 0, remaining REAL NOT NULL,
          created_at TEXT NOT NULL, notes TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS stock_balances(
          id INTEGER PRIMARY KEY AUTOINCREMENT, product_id INTEGER NOT NULL REFERENCES products(id),
          owner_type TEXT NOT NULL CHECK(owner_type IN ('factory','customer')),
          owner_id INTEGER NOT NULL DEFAULT 0,
          location TEXT NOT NULL CHECK(location IN ('factory','customer')),
          product_state TEXT NOT NULL CHECK(product_state IN ('hot','freezing','ice','damaged')),
          quantity INTEGER NOT NULL DEFAULT 0 CHECK(quantity>=0),
          UNIQUE(product_id, owner_type, owner_id, location, product_state))''');
        await db.execute('''CREATE TABLE IF NOT EXISTS stock_movements(
          id INTEGER PRIMARY KEY AUTOINCREMENT, product_id INTEGER NOT NULL REFERENCES products(id),
          quantity INTEGER NOT NULL, from_owner_type TEXT, from_owner_id INTEGER,
          to_owner_type TEXT, to_owner_id INTEGER, from_location TEXT, to_location TEXT,
          product_state TEXT NOT NULL, movement_type TEXT NOT NULL,
          reference_type TEXT, reference_id INTEGER, created_at TEXT NOT NULL, note TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS deliveries(
          id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id),
          product_id INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0),
          unit_price REAL NOT NULL, product_state TEXT NOT NULL, owner_type TEXT NOT NULL,
          owner_id INTEGER NOT NULL, created_at TEXT NOT NULL, returned_quantity INTEGER NOT NULL DEFAULT 0)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS returns(
          id INTEGER PRIMARY KEY AUTOINCREMENT, delivery_id INTEGER NOT NULL REFERENCES deliveries(id),
          customer_id INTEGER NOT NULL REFERENCES customers(id), quantity INTEGER NOT NULL CHECK(quantity>0),
          unit_price REAL NOT NULL, total REAL NOT NULL, created_at TEXT NOT NULL, note TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS damage_events(
          id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id),
          product_id INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0),
          source TEXT NOT NULL CHECK(source IN ('customer_incoming','during_freezing')),
          created_at TEXT NOT NULL, note TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS compensations(
          id INTEGER PRIMARY KEY AUTOINCREMENT, damage_id INTEGER NOT NULL REFERENCES damage_events(id),
          customer_id INTEGER NOT NULL REFERENCES customers(id), method TEXT NOT NULL CHECK(method IN ('cash','bottles')),
          quantity INTEGER NOT NULL DEFAULT 0, amount REAL NOT NULL DEFAULT 0,
          status TEXT NOT NULL DEFAULT 'pending', created_at TEXT NOT NULL, note TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS customer_payments(
          id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id),
          amount REAL NOT NULL CHECK(amount>0), method TEXT NOT NULL DEFAULT 'cash',
          created_at TEXT NOT NULL, note TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS supplier_payments(
          id INTEGER PRIMARY KEY AUTOINCREMENT, supplier_id INTEGER NOT NULL REFERENCES suppliers(id),
          amount REAL NOT NULL CHECK(amount>0), method TEXT NOT NULL DEFAULT 'cash',
          created_at TEXT NOT NULL, note TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS expenses(
          id INTEGER PRIMARY KEY AUTOINCREMENT, category TEXT NOT NULL,
          amount REAL NOT NULL CHECK(amount>0), is_operating INTEGER NOT NULL,
          created_at TEXT NOT NULL, note TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS cash_transactions(
          id INTEGER PRIMARY KEY AUTOINCREMENT, direction TEXT NOT NULL CHECK(direction IN ('in','out')),
          amount REAL NOT NULL CHECK(amount>0), source_type TEXT NOT NULL,
          source_id INTEGER, created_at TEXT NOT NULL, note TEXT)''');
        await db.execute('''CREATE TABLE IF NOT EXISTS audit_log(
          id INTEGER PRIMARY KEY AUTOINCREMENT, entity_type TEXT NOT NULL,
          entity_id INTEGER NOT NULL, action TEXT NOT NULL, created_at TEXT NOT NULL,
          details TEXT)''');
        final typeCount =
            await db.rawQuery('SELECT COUNT(*) AS n FROM product_types');
        if ((typeCount.first['n'] as int) == 0) {
          await db.insert(
              'product_types', {'name': 'دبة مياه', 'created_at': _now()});
        }
        final productColumns = await db.rawQuery('PRAGMA table_info(products)');
        final productColumnNames =
            productColumns.map((r) => r['name'] as String).toSet();
        if (!productColumnNames.contains('type_id')) {
          await db.execute(
              'ALTER TABLE products ADD COLUMN type_id INTEGER REFERENCES product_types(id)');
        }
        if (!productColumnNames.contains('active')) {
          await db.execute(
              'ALTER TABLE products ADD COLUMN active INTEGER NOT NULL DEFAULT 1');
        }
        if (!productColumnNames.contains('purchase_price')) {
          await db.execute(
              'ALTER TABLE products ADD COLUMN purchase_price REAL NOT NULL DEFAULT 0');
        }
        if (!productColumnNames.contains('hot_price')) {
          await db.execute(
              'ALTER TABLE products ADD COLUMN hot_price REAL NOT NULL DEFAULT 0');
        }
        if (!productColumnNames.contains('ice_price')) {
          await db.execute(
              'ALTER TABLE products ADD COLUMN ice_price REAL NOT NULL DEFAULT 0');
        }
        if (!productColumnNames.contains('freezing_fee')) {
          await db.execute(
              'ALTER TABLE products ADD COLUMN freezing_fee REAL NOT NULL DEFAULT 0');
        }
        if (!productColumnNames.contains('created_at')) {
          await db.execute('ALTER TABLE products ADD COLUMN created_at TEXT');
        }
        final customerColumns =
            (await db.rawQuery('PRAGMA table_info(customers)'))
                .map((r) => r['name'] as String)
                .toSet();
        if (!customerColumns.contains('customer_type')) {
          await db.execute(
              "ALTER TABLE customers ADD COLUMN customer_type TEXT NOT NULL DEFAULT 'عميل'");
        }
        if (!customerColumns.contains('phone')) {
          await db.execute('ALTER TABLE customers ADD COLUMN phone TEXT');
        }
        if (!customerColumns.contains('address')) {
          await db.execute('ALTER TABLE customers ADD COLUMN address TEXT');
        }
        if (!customerColumns.contains('notes')) {
          await db.execute('ALTER TABLE customers ADD COLUMN notes TEXT');
        }
        if (!customerColumns.contains('created_at')) {
          await db.execute('ALTER TABLE customers ADD COLUMN created_at TEXT');
        }
        final supplierColumns =
            (await db.rawQuery('PRAGMA table_info(suppliers)'))
                .map((r) => r['name'] as String)
                .toSet();
        if (!supplierColumns.contains('phone')) {
          await db.execute('ALTER TABLE suppliers ADD COLUMN phone TEXT');
        }
        if (!supplierColumns.contains('address')) {
          await db.execute('ALTER TABLE suppliers ADD COLUMN address TEXT');
        }
        if (!supplierColumns.contains('notes')) {
          await db.execute('ALTER TABLE suppliers ADD COLUMN notes TEXT');
        }
        if (!supplierColumns.contains('supply_type')) {
          await db.execute('ALTER TABLE suppliers ADD COLUMN supply_type TEXT');
        }
        if (!supplierColumns.contains('created_at')) {
          await db.execute('ALTER TABLE suppliers ADD COLUMN created_at TEXT');
        }
        await db.execute(
            "UPDATE products SET created_at=? WHERE created_at IS NULL",
            [_now()]);
        await db.execute(
            "UPDATE customers SET created_at=? WHERE created_at IS NULL",
            [_now()]);
        await db.execute(
            "UPDATE suppliers SET created_at=? WHERE created_at IS NULL",
            [_now()]);
        await db.execute('''CREATE TABLE IF NOT EXISTS withdrawals(
          id INTEGER PRIMARY KEY AUTOINCREMENT, amount REAL NOT NULL CHECK(amount>0),
          recipient TEXT NOT NULL, reason TEXT NOT NULL, notes TEXT,
          created_at TEXT NOT NULL)''');
        await db.execute(
            '''CREATE TABLE IF NOT EXISTS stocktakes(id INTEGER PRIMARY KEY AUTOINCREMENT, product_id INTEGER NOT NULL REFERENCES products(id), owner_type TEXT NOT NULL, owner_id INTEGER NOT NULL, location TEXT NOT NULL, product_state TEXT NOT NULL, system_quantity INTEGER NOT NULL, actual_quantity INTEGER NOT NULL, difference INTEGER NOT NULL, note TEXT, created_at TEXT NOT NULL)''');

        await _ensureColumns(db, 'products', {
          'name': 'TEXT',
          'image_path': 'TEXT',
          'active': 'INTEGER NOT NULL DEFAULT 1',
          'purchase_price': 'REAL NOT NULL DEFAULT 0',
          'hot_price': 'REAL NOT NULL DEFAULT 0',
          'ice_price': 'REAL NOT NULL DEFAULT 0',
          'freezing_fee': 'REAL NOT NULL DEFAULT 0',
          'type_id': 'INTEGER',
          'created_at': 'TEXT',
        });
        await _ensureColumns(db, 'customers', {
          'name': 'TEXT',
          'customer_type': "TEXT NOT NULL DEFAULT 'عميل'",
          'phone': 'TEXT',
          'address': 'TEXT',
          'notes': 'TEXT',
          'created_at': 'TEXT',
        });
        await _ensureColumns(db, 'suppliers', {
          'name': 'TEXT',
          'phone': 'TEXT',
          'address': 'TEXT',
          'notes': 'TEXT',
          'supply_type': 'TEXT',
          'created_at': 'TEXT',
        });
        await _ensureColumns(db, 'customer_prices', {
          'customer_id': 'INTEGER',
          'product_id': 'INTEGER',
          'hot_price': 'REAL',
          'ice_price': 'REAL',
          'freezing_fee': 'REAL',
        });
        await _ensureColumns(db, 'purchase_batches', {
          'supplier_id': 'INTEGER',
          'product_id': 'INTEGER',
          'quantity': 'INTEGER',
          'unit_price': 'REAL',
          'total': 'REAL',
          'paid': 'REAL NOT NULL DEFAULT 0',
          'remaining': 'REAL',
          'created_at': 'TEXT',
          'notes': 'TEXT',
        });
        await _ensureColumns(db, 'cash_transactions', {
          'direction': 'TEXT',
          'amount': 'REAL',
          'source_type': 'TEXT',
          'source_id': 'INTEGER',
          'created_at': 'TEXT',
          'note': 'TEXT',
        });
        await _ensureColumns(db, 'withdrawals', {
          'amount': 'REAL',
          'recipient': 'TEXT',
          'reason': 'TEXT',
          'notes': 'TEXT',
          'created_at': 'TEXT',
        });
        await _ensureColumns(db, 'stocktakes', {
          'product_id': 'INTEGER',
          'owner_type': 'TEXT',
          'owner_id': 'INTEGER',
          'location': 'TEXT',
          'product_state': 'TEXT',
          'system_quantity': 'INTEGER',
          'actual_quantity': 'INTEGER',
          'difference': 'INTEGER',
          'note': 'TEXT',
          'created_at': 'TEXT',
        });
      },
      onCreate: (db, version) async {
        final sql = <String>[
          '''CREATE TABLE product_types(
            id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, created_at TEXT NOT NULL)''',
          '''CREATE TABLE products(
            id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
            image_path TEXT, active INTEGER NOT NULL DEFAULT 1,
            purchase_price REAL NOT NULL DEFAULT 0,
            hot_price REAL NOT NULL DEFAULT 0, ice_price REAL NOT NULL DEFAULT 0,
            freezing_fee REAL NOT NULL DEFAULT 0, type_id INTEGER REFERENCES product_types(id), created_at TEXT NOT NULL)''',
          '''CREATE TABLE customers(
            id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
            customer_type TEXT NOT NULL, phone TEXT, address TEXT, notes TEXT,
            created_at TEXT NOT NULL)''',
          '''CREATE TABLE customer_prices(
            id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id),
            product_id INTEGER NOT NULL REFERENCES products(id),
            hot_price REAL, ice_price REAL, freezing_fee REAL,
            UNIQUE(customer_id, product_id))''',
          '''CREATE TABLE suppliers(
            id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
            phone TEXT, address TEXT, notes TEXT, supply_type TEXT, created_at TEXT NOT NULL)''',
          '''CREATE TABLE purchase_batches(
            id INTEGER PRIMARY KEY AUTOINCREMENT, supplier_id INTEGER NOT NULL REFERENCES suppliers(id),
            product_id INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0),
            unit_price REAL NOT NULL CHECK(unit_price>=0), total REAL NOT NULL,
            paid REAL NOT NULL DEFAULT 0, remaining REAL NOT NULL,
            created_at TEXT NOT NULL, notes TEXT)''',
          '''CREATE TABLE stock_balances(
            id INTEGER PRIMARY KEY AUTOINCREMENT, product_id INTEGER NOT NULL REFERENCES products(id),
            owner_type TEXT NOT NULL CHECK(owner_type IN ('factory','customer')),
            owner_id INTEGER NOT NULL DEFAULT 0,
            location TEXT NOT NULL CHECK(location IN ('factory','customer')),
            product_state TEXT NOT NULL CHECK(product_state IN ('hot','freezing','ice','damaged')),
            quantity INTEGER NOT NULL DEFAULT 0 CHECK(quantity>=0),
            UNIQUE(product_id, owner_type, owner_id, location, product_state))''',
          '''CREATE TABLE stock_movements(
            id INTEGER PRIMARY KEY AUTOINCREMENT, product_id INTEGER NOT NULL REFERENCES products(id),
            quantity INTEGER NOT NULL, from_owner_type TEXT, from_owner_id INTEGER,
            to_owner_type TEXT, to_owner_id INTEGER, from_location TEXT, to_location TEXT,
            product_state TEXT NOT NULL, movement_type TEXT NOT NULL,
            reference_type TEXT, reference_id INTEGER, created_at TEXT NOT NULL, note TEXT)''',
          '''CREATE TABLE stocktakes(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            product_id INTEGER NOT NULL REFERENCES products(id),
            owner_type TEXT NOT NULL, owner_id INTEGER NOT NULL,
            location TEXT NOT NULL, product_state TEXT NOT NULL,
            system_quantity INTEGER NOT NULL, actual_quantity INTEGER NOT NULL,
            difference INTEGER NOT NULL, note TEXT, created_at TEXT NOT NULL)''',
          '''CREATE TABLE deliveries(
            id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id),
            product_id INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0),
            unit_price REAL NOT NULL, product_state TEXT NOT NULL, owner_type TEXT NOT NULL,
            owner_id INTEGER NOT NULL, created_at TEXT NOT NULL, returned_quantity INTEGER NOT NULL DEFAULT 0)''',
          '''CREATE TABLE returns(
            id INTEGER PRIMARY KEY AUTOINCREMENT, delivery_id INTEGER NOT NULL REFERENCES deliveries(id),
            customer_id INTEGER NOT NULL REFERENCES customers(id), quantity INTEGER NOT NULL CHECK(quantity>0),
            unit_price REAL NOT NULL, total REAL NOT NULL, created_at TEXT NOT NULL, note TEXT)''',
          '''CREATE TABLE damage_events(
            id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id),
            product_id INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK(quantity>0),
            source TEXT NOT NULL CHECK(source IN ('customer_incoming','during_freezing')),
            created_at TEXT NOT NULL, note TEXT)''',
          '''CREATE TABLE compensations(
            id INTEGER PRIMARY KEY AUTOINCREMENT, damage_id INTEGER NOT NULL REFERENCES damage_events(id),
            customer_id INTEGER NOT NULL REFERENCES customers(id), method TEXT NOT NULL CHECK(method IN ('cash','bottles')),
            quantity INTEGER NOT NULL DEFAULT 0, amount REAL NOT NULL DEFAULT 0,
            status TEXT NOT NULL DEFAULT 'pending', created_at TEXT NOT NULL, note TEXT)''',
          '''CREATE TABLE customer_payments(
            id INTEGER PRIMARY KEY AUTOINCREMENT, customer_id INTEGER NOT NULL REFERENCES customers(id),
            amount REAL NOT NULL CHECK(amount>0), method TEXT NOT NULL DEFAULT 'cash',
            created_at TEXT NOT NULL, note TEXT)''',
          '''CREATE TABLE supplier_payments(
            id INTEGER PRIMARY KEY AUTOINCREMENT, supplier_id INTEGER NOT NULL REFERENCES suppliers(id),
            amount REAL NOT NULL CHECK(amount>0), method TEXT NOT NULL DEFAULT 'cash',
            created_at TEXT NOT NULL, note TEXT)''',
          '''CREATE TABLE expenses(
            id INTEGER PRIMARY KEY AUTOINCREMENT, category TEXT NOT NULL,
            amount REAL NOT NULL CHECK(amount>0), is_operating INTEGER NOT NULL,
            created_at TEXT NOT NULL, note TEXT)''',
          '''CREATE TABLE cash_transactions(
            id INTEGER PRIMARY KEY AUTOINCREMENT, direction TEXT NOT NULL CHECK(direction IN ('in','out')),
            amount REAL NOT NULL CHECK(amount>0), source_type TEXT NOT NULL,
            source_id INTEGER, created_at TEXT NOT NULL, note TEXT)''',
          '''CREATE TABLE audit_log(
            id INTEGER PRIMARY KEY AUTOINCREMENT, entity_type TEXT NOT NULL,
            entity_id INTEGER NOT NULL, action TEXT NOT NULL, created_at TEXT NOT NULL,
            details TEXT)'''
        ];
        for (final statement in sql) {
          await db.execute(statement);
        }
      },
    );
    return _db!;
  }

  String _now() => DateTime.now().toIso8601String();

  static const String databaseFileName = 'almaalla_unified_v11.db';

  Future<File> createBackupFile() async {
    final db = await database;
    // Move all committed WAL pages into the main database before copying it.
    final checkpoint = await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    if (checkpoint.isNotEmpty && (checkpoint.first['busy'] as num? ?? 0) != 0) {
      throw StateError('قاعدة البيانات مشغولة؛ تعذر تجهيز نسخة آمنة الآن');
    }

    final sourcePath = join(await getDatabasesPath(), databaseFileName);
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw StateError('ملف قاعدة البيانات غير موجود');
    }

    // Close the connection before copying so a concurrent write cannot make
    // the copied main file differ from the checkpointed database.
    await db.close();
    _db = null;
    try {
      final tempDir = await Directory.systemTemp.createTemp('almaalla_backup_');
      final target = File(join(tempDir.path,
          'thalajat_almaalla_backup_${DateTime.now().millisecondsSinceEpoch}.db'));
      final backup = await source.copy(target.path);
      final verify = await openDatabase(backup.path, readOnly: true);
      try {
        final result = await verify.rawQuery('PRAGMA integrity_check');
        if (result.isEmpty || result.first.values.first != 'ok') {
          throw FormatException('تعذر التحقق من سلامة النسخة الاحتياطية');
        }
      } finally {
        await verify.close();
      }
      return backup;
    } finally {
      // Reopen the live database even if copying or verification fails.
      await database;
    }
  }

  Future<void> _validateBackupDatabase(Database candidate) async {
    final integrity = await candidate.rawQuery('PRAGMA integrity_check');
    if (integrity.isEmpty || integrity.first.values.first != 'ok') {
      throw FormatException('ملف النسخة الاحتياطية تالف');
    }

    final tables = await candidate
        .rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
    final names = tables.map((r) => r['name'] as String).toSet();
    const requiredTables = {
      'products',
      'customers',
      'customer_prices',
      'suppliers',
      'purchase_batches',
      'stock_balances',
      'stock_movements',
      'deliveries',
      'returns',
      'damage_events',
      'compensations',
      'customer_payments',
      'supplier_payments',
      'expenses',
      'cash_transactions',
      'audit_log'
    };
    if (!names.containsAll(requiredTables)) {
      throw FormatException(
          'هذه النسخة ليست كاملة أو لا تتوافق مع إصدار ثلاجة المعلا');
    }

    // Check the columns used by the application, not just table names.
    const requiredColumns = <String, Set<String>>{
      'products': {
        'id',
        'name',
        'purchase_price',
        'hot_price',
        'ice_price',
        'freezing_fee'
      },
      'customers': {'id', 'name', 'customer_type'},
      'customer_prices': {
        'customer_id',
        'product_id',
        'hot_price',
        'ice_price',
        'freezing_fee'
      },
      'suppliers': {'id', 'name'},
      'purchase_batches': {
        'id',
        'supplier_id',
        'product_id',
        'quantity',
        'unit_price',
        'total',
        'paid',
        'remaining'
      },
      'stock_balances': {
        'product_id',
        'owner_type',
        'owner_id',
        'location',
        'product_state',
        'quantity'
      },
      'stock_movements': {
        'id',
        'product_id',
        'quantity',
        'movement_type',
        'created_at'
      },
      'deliveries': {
        'id',
        'customer_id',
        'product_id',
        'quantity',
        'unit_price',
        'owner_type',
        'owner_id',
        'returned_quantity'
      },
      'returns': {
        'id',
        'delivery_id',
        'customer_id',
        'quantity',
        'unit_price',
        'total'
      },
      'damage_events': {
        'id',
        'customer_id',
        'product_id',
        'quantity',
        'source'
      },
      'compensations': {
        'id',
        'damage_id',
        'customer_id',
        'method',
        'quantity',
        'amount',
        'status'
      },
      'customer_payments': {'id', 'customer_id', 'amount', 'created_at'},
      'supplier_payments': {'id', 'supplier_id', 'amount', 'created_at'},
      'expenses': {'id', 'category', 'amount', 'is_operating'},
      'cash_transactions': {
        'id',
        'direction',
        'amount',
        'source_type',
        'source_id'
      },
      'audit_log': {'id', 'entity_type', 'entity_id', 'action', 'created_at'},
    };
    for (final entry in requiredColumns.entries) {
      final info = await candidate.rawQuery('PRAGMA table_info(${entry.key})');
      final columns = info.map((r) => r['name'] as String).toSet();
      if (!columns.containsAll(entry.value)) {
        throw FormatException('بنية جدول ${entry.key} غير متوافقة مع التطبيق');
      }
    }

    final foreignKeyErrors =
        await candidate.rawQuery('PRAGMA foreign_key_check');
    if (foreignKeyErrors.isNotEmpty) {
      throw FormatException('النسخة تحتوي سجلات مرتبطة بمراجع مفقودة');
    }
  }

  Future<void> restoreBackupBytes(List<int> bytes) async {
    if (bytes.isEmpty) throw ArgumentError('ملف النسخة الاحتياطية فارغ');
    final dbDir = await getDatabasesPath();
    final targetPath = join(dbDir, databaseFileName);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final tempPath = join(dbDir, 'almaalla_restore_check_$stamp.db');
    final safetyPath = join(dbDir, 'almaalla_before_restore_$stamp.db');
    final tempFile = File(tempPath);
    final target = File(targetPath);
    final safety = File(safetyPath);
    await tempFile.writeAsBytes(bytes, flush: true);

    Database? checkDb;
    try {
      checkDb = await openDatabase(tempPath, readOnly: true);
      await _validateBackupDatabase(checkDb);
    } finally {
      await checkDb?.close();
    }

    // Checkpoint the currently installed database before preserving it as the
    // rollback copy; otherwise committed WAL pages could be lost with sidecars.
    final current = await database;
    final currentCheckpoint =
        await current.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    if (currentCheckpoint.isNotEmpty &&
        (currentCheckpoint.first['busy'] as num? ?? 0) != 0) {
      throw StateError(
          'قاعدة البيانات الحالية مشغولة؛ أُلغيت الاستعادة دون تغييرها');
    }
    await current.close();
    _db = null;

    final wal = File('$targetPath-wal');
    final shm = File('$targetPath-shm');
    var movedCurrentToSafety = false;
    var installedNewDatabase = false;
    try {
      // Sidecars belong to the old database and must never be replayed on the
      // restored file.
      if (await wal.exists()) await wal.delete();
      if (await shm.exists()) await shm.delete();
      if (await target.exists()) {
        await target.rename(safetyPath);
        movedCurrentToSafety = true;
      }
      // Rename within the database directory (same filesystem) rather than
      // copying over the live database, minimizing the partial-write window.
      await tempFile.rename(targetPath);
      installedNewDatabase = true;

      final restored = await openDatabase(
        targetPath,
        version: 1,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      );
      try {
        await _validateBackupDatabase(restored);
      } catch (_) {
        await restored.close();
        rethrow;
      }
      _db = restored;
      // The restored file has passed integrity, schema, and FK checks.
      // A failure to clean up the private rollback copy must not undo success.
      if (movedCurrentToSafety && await safety.exists()) {
        try {
          await safety.delete();
        } catch (_) {/* retain safety copy */}
      }
    } catch (_) {
      final opened = _db;
      if (opened != null) {
        await opened.close();
        _db = null;
      }
      if (await wal.exists()) await wal.delete();
      if (await shm.exists()) await shm.delete();
      if (installedNewDatabase && await target.exists()) {
        await target.delete();
      }
      if (movedCurrentToSafety && await safety.exists()) {
        await safety.rename(targetPath);
      }
      rethrow;
    } finally {
      if (await tempFile.exists()) await tempFile.delete();
      // If there was no previous database, leave the restored DB installed;
      // otherwise the previous file is deleted only after post-install checks.
    }
  }

  Future<int> addProduct({
    required String name,
    double purchasePrice = 0,
    double hotPrice = 0,
    double icePrice = 0,
    double freezingFee = 0,
    int? typeId,
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('اسم المنتج مطلوب');
    return (await database).insert('products', {
      'name': name.trim(),
      'purchase_price': purchasePrice,
      'hot_price': hotPrice,
      'ice_price': icePrice,
      'freezing_fee': freezingFee,
      'type_id': typeId,
      'created_at': _now(),
    });
  }

  Future<int> addCustomer(
      {required String name,
      required String type,
      String? phone,
      String? address}) async {
    if (name.trim().isEmpty) throw ArgumentError('اسم العميل مطلوب');
    return (await database).insert('customers', {
      'name': name.trim(),
      'customer_type': type,
      'phone': phone,
      'address': address,
      'created_at': _now(),
    });
  }

  Future<int> addSupplier(
      {required String name,
      String? phone,
      String? address,
      String? supplyType,
      String? notes}) async {
    if (name.trim().isEmpty) throw ArgumentError('اسم المورد مطلوب');
    return (await database).insert('suppliers', {
      'name': name.trim(),
      'phone': phone?.trim(),
      'address': address?.trim(),
      'supply_type': supplyType?.trim(),
      'notes': notes?.trim(),
      'created_at': _now(),
    });
  }

  Future<int> updateProduct(
      {required int id,
      required String name,
      required double purchasePrice,
      required double hotPrice,
      required double icePrice,
      required double freezingFee,
      int? typeId}) async {
    if (name.trim().isEmpty) throw ArgumentError('اسم المنتج مطلوب');
    if ([purchasePrice, hotPrice, icePrice, freezingFee].any((v) => v < 0)) {
      throw ArgumentError('الأسعار لا يمكن أن تكون سالبة');
    }
    return (await database).update(
        'products',
        {
          'name': name.trim(),
          'purchase_price': purchasePrice,
          'hot_price': hotPrice,
          'ice_price': icePrice,
          'freezing_fee': freezingFee,
          'type_id': typeId,
        },
        where: 'id=?',
        whereArgs: [id]);
  }

  Future<void> deleteProduct(int id) async {
    final d = await database;
    for (final table in [
      'purchase_batches',
      'stock_balances',
      'stock_movements',
      'stocktakes',
      'deliveries',
      'returns',
      'damage_events',
      'customer_prices'
    ]) {
      final count = await d.rawQuery(
          'SELECT COUNT(*) AS n FROM $table WHERE product_id=?', [id]);
      if ((count.first['n'] as int) > 0)
        throw StateError('لا يمكن حذف المنتج لأنه مرتبط بسجلات محفوظة');
    }
    await d.delete('products', where: 'id=?', whereArgs: [id]);
  }

  Future<void> deleteCustomer(int id) async {
    final d = await database;
    for (final table in [
      'customer_prices',
      'deliveries',
      'returns',
      'damage_events',
      'compensations',
      'customer_payments'
    ]) {
      final count = await d.rawQuery(
          'SELECT COUNT(*) AS n FROM $table WHERE customer_id=?', [id]);
      if ((count.first['n'] as int) > 0)
        throw StateError('لا يمكن حذف العميل لأنه مرتبط بسجلات محفوظة');
    }
    await d.delete('customers', where: 'id=?', whereArgs: [id]);
  }

  Future<void> deleteSupplier(int id) async {
    final d = await database;
    for (final table in ['purchase_batches', 'supplier_payments']) {
      final count = await d.rawQuery(
          'SELECT COUNT(*) AS n FROM $table WHERE supplier_id=?', [id]);
      if ((count.first['n'] as int) > 0)
        throw StateError('لا يمكن حذف المورد لأنه مرتبط بسجلات محفوظة');
    }
    await d.delete('suppliers', where: 'id=?', whereArgs: [id]);
  }

  Future<int> addProductType(String name) async {
    if (name.trim().isEmpty) throw ArgumentError('اسم النوع مطلوب');
    return (await database)
        .insert('product_types', {'name': name.trim(), 'created_at': _now()});
  }

  Future<int> updateProductType(int id, String name) async =>
      (await database).update('product_types', {'name': name.trim()},
          where: 'id=?', whereArgs: [id]);

  Future<void> deleteProductType(int id) async {
    final d = await database;
    final used = await d
        .rawQuery('SELECT COUNT(*) AS n FROM products WHERE type_id=?', [id]);
    if ((used.first['n'] as int) > 0)
      throw StateError('لا يمكن حذف النوع لأنه مستخدم في منتجات');
    await d.delete('product_types', where: 'id=?', whereArgs: [id]);
  }

  Future<int> updateCustomer(
      {required int id,
      required String name,
      required String type,
      String? phone,
      String? address}) async {
    if (name.trim().isEmpty) throw ArgumentError('اسم العميل مطلوب');
    return (await database).update(
        'customers',
        {
          'name': name.trim(),
          'customer_type': type,
          'phone': phone?.trim(),
          'address': address?.trim(),
        },
        where: 'id=?',
        whereArgs: [id]);
  }

  Future<int> updateSupplier(
      {required int id,
      required String name,
      String? phone,
      String? address,
      String? supplyType,
      String? notes}) async {
    if (name.trim().isEmpty) throw ArgumentError('اسم المورد مطلوب');
    return (await database).update(
        'suppliers',
        {
          'name': name.trim(),
          'phone': phone?.trim(),
          'address': address?.trim(),
          'supply_type': supplyType?.trim(),
          'notes': notes?.trim(),
        },
        where: 'id=?',
        whereArgs: [id]);
  }

  Future<void> _changeStock(
    Transaction txn, {
    required int productId,
    required String ownerType,
    required int ownerId,
    required String location,
    required String state,
    required int delta,
  }) async {
    if (ownerType != 'factory' && ownerType != 'customer')
      throw ArgumentError('نوع ملكية المخزون غير صحيح');
    if ((ownerType == 'factory' && ownerId != 0) ||
        (ownerType == 'customer' && ownerId <= 0)) {
      throw ArgumentError('رقم مالك المخزون لا يتطابق مع نوع الملكية');
    }
    if (location != 'factory' && location != 'customer')
      throw ArgumentError('موقع المخزون غير صحيح');
    if (!{'hot', 'freezing', 'ice', 'damaged'}.contains(state))
      throw ArgumentError('حالة المخزون غير صحيحة');
    if (delta == 0)
      throw ArgumentError('كمية حركة المخزون لا يمكن أن تكون صفراً');
    final rows = await txn.query('stock_balances',
        where:
            'product_id=? AND owner_type=? AND owner_id=? AND location=? AND product_state=?',
        whereArgs: [productId, ownerType, ownerId, location, state]);
    if (rows.isEmpty) {
      if (delta < 0) throw StateError('الرصيد غير كافٍ');
      await txn.insert('stock_balances', {
        'product_id': productId,
        'owner_type': ownerType,
        'owner_id': ownerId,
        'location': location,
        'product_state': state,
        'quantity': delta,
      });
    } else {
      final old = rows.first['quantity'] as int;
      if (old + delta < 0) throw StateError('الرصيد غير كافٍ');
      await txn.update('stock_balances', {'quantity': old + delta},
          where: 'id=?', whereArgs: [rows.first['id']]);
    }
  }

  Future<int> recordPurchase({
    required int supplierId,
    required int productId,
    required int quantity,
    required double unitPrice,
    double paid = 0,
    String? note,
  }) async {
    if (quantity <= 0 || unitPrice < 0 || paid < 0)
      throw ArgumentError('بيانات الشراء غير صحيحة');
    final total = quantity * unitPrice;
    if (paid > total) throw ArgumentError('المدفوع أكبر من قيمة الفاتورة');
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('purchase_batches', {
        'supplier_id': supplierId,
        'product_id': productId,
        'quantity': quantity,
        'unit_price': unitPrice,
        'total': total,
        'paid': paid,
        'remaining': total - paid,
        'created_at': _now(),
        'notes': note,
      });
      await _changeStock(txn,
          productId: productId,
          ownerType: 'factory',
          ownerId: 0,
          location: 'factory',
          state: 'hot',
          delta: quantity);
      await txn.insert('stock_movements', {
        'product_id': productId,
        'quantity': quantity,
        'to_owner_type': 'factory',
        'to_owner_id': 0,
        'to_location': 'factory',
        'product_state': 'hot',
        'movement_type': 'purchase',
        'reference_type': 'purchase',
        'reference_id': id,
        'created_at': _now(),
        'note': note,
      });
      if (paid > 0) {
        await txn.insert('supplier_payments', {
          'supplier_id': supplierId,
          'amount': paid,
          'created_at': _now(),
          'note': 'دفعة عند الشراء #$id',
        });
        await txn.insert('cash_transactions', {
          'direction': 'out',
          'amount': paid,
          'source_type': 'supplier_payment',
          'source_id': id,
          'created_at': _now(),
          'note': 'سداد مورد',
        });
      }
      return id;
    });
  }

  Future<int> recordDelivery({
    required int customerId,
    required int productId,
    required int quantity,
    required double unitPrice,
    required String state,
    String ownerType = 'factory',
    int ownerId = 0,
  }) async {
    if (quantity <= 0 || unitPrice < 0)
      throw ArgumentError('بيانات التسليم غير صحيحة');
    if (state != 'hot' && state != 'ice')
      throw ArgumentError('حالة التسليم يجب أن تكون حامي أو ثلج');
    if (ownerType == 'factory' && ownerId != 0)
      throw ArgumentError('مخزون المصنع يجب أن يحمل رقم مالك 0');
    if (ownerType == 'customer' && ownerId != customerId)
      throw ArgumentError(
          'لا يمكن تسليم دبب مملوكة لعميل آخر على حساب هذا العميل');
    if (ownerType != 'factory' && ownerType != 'customer')
      throw ArgumentError('نوع ملكية الدبب غير صحيح');
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('deliveries', {
        'customer_id': customerId,
        'product_id': productId,
        'quantity': quantity,
        'unit_price': unitPrice,
        'product_state': state,
        'owner_type': ownerType,
        'owner_id': ownerId,
        'created_at': _now(),
      });
      await _changeStock(txn,
          productId: productId,
          ownerType: ownerType,
          ownerId: ownerId,
          location: 'factory',
          state: state,
          delta: -quantity);
      await _changeStock(txn,
          productId: productId,
          ownerType: 'customer',
          ownerId: customerId,
          location: 'customer',
          state: state,
          delta: quantity);
      await txn.insert('stock_movements', {
        'product_id': productId,
        'quantity': quantity,
        'from_owner_type': ownerType,
        'from_owner_id': ownerId,
        'to_owner_type': 'customer',
        'to_owner_id': customerId,
        'from_location': 'factory',
        'to_location': 'customer',
        'product_state': state,
        'movement_type': 'delivery',
        'reference_type': 'delivery',
        'reference_id': id,
        'created_at': _now(),
      });
      return id;
    });
  }

  Future<int> recordReturn(
      {required int deliveryId, required int quantity, String? note}) async {
    if (quantity <= 0) throw ArgumentError('كمية المرتجع غير صحيحة');
    final db = await database;
    return db.transaction((txn) async {
      final rows =
          await txn.query('deliveries', where: 'id=?', whereArgs: [deliveryId]);
      if (rows.isEmpty) throw StateError('التسليم الأصلي غير موجود');
      final d = rows.first;
      final delivered = d['quantity'] as int;
      final returned = d['returned_quantity'] as int;
      if (quantity > delivered - returned)
        throw StateError('تجاوزت الكمية المتبقية من التسليم الأصلي');
      final customerId = d['customer_id'] as int;
      final productId = d['product_id'] as int;
      final state = d['product_state'] as String;
      final ownerType = d['owner_type'] as String;
      final ownerId = d['owner_id'] as int;
      final price = (d['unit_price'] as num).toDouble();
      await txn.update('deliveries', {'returned_quantity': returned + quantity},
          where: 'id=?', whereArgs: [deliveryId]);
      await _changeStock(txn,
          productId: productId,
          ownerType: 'customer',
          ownerId: customerId,
          location: 'customer',
          state: state,
          delta: -quantity);
      await _changeStock(txn,
          productId: productId,
          ownerType: ownerType,
          ownerId: ownerId,
          location: 'factory',
          state: state,
          delta: quantity);
      final id = await txn.insert('returns', {
        'delivery_id': deliveryId,
        'customer_id': customerId,
        'quantity': quantity,
        'unit_price': price,
        'total': quantity * price,
        'created_at': _now(),
        'note': note,
      });
      await txn.insert('stock_movements', {
        'product_id': productId,
        'quantity': quantity,
        'from_owner_type': 'customer',
        'from_owner_id': customerId,
        'to_owner_type': ownerType,
        'to_owner_id': ownerId,
        'from_location': 'customer',
        'to_location': 'factory',
        'product_state': state,
        'movement_type': 'return',
        'reference_type': 'return',
        'reference_id': id,
        'created_at': _now(),
        'note': note,
      });
      return id;
    });
  }

  Future<int> recordCustomerPayment(
      {required int customerId, required double amount, String? note}) async {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('customer_payments', {
        'customer_id': customerId,
        'amount': amount,
        'created_at': _now(),
        'note': note,
      });
      await txn.insert('cash_transactions', {
        'direction': 'in',
        'amount': amount,
        'source_type': 'customer_payment',
        'source_id': id,
        'created_at': _now(),
        'note': note ?? 'تحصيل من عميل',
      });
      return id;
    });
  }

  Future<int> recordSupplierPayment(
      {required int supplierId, required double amount, String? note}) async {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('supplier_payments', {
        'supplier_id': supplierId,
        'amount': amount,
        'created_at': _now(),
        'note': note,
      });
      await txn.insert('cash_transactions', {
        'direction': 'out',
        'amount': amount,
        'source_type': 'supplier_payment',
        'source_id': id,
        'created_at': _now(),
        'note': note ?? 'سداد لمورد',
      });
      return id;
    });
  }

  Future<void> markCashCompensationPaid(int compensationId) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('compensations',
          where: "id=? AND method='cash'", whereArgs: [compensationId]);
      if (rows.isEmpty) throw StateError('التعويض النقدي غير موجود');
      if (rows.first['status'] != 'pending')
        throw StateError(
            'حالة التعويض لا تسمح بالصرف؛ يجب أن يكون مستحقاً غير مصروف');
      final amount = (rows.first['amount'] as num).toDouble();
      await txn.update('compensations', {'status': 'paid'},
          where: 'id=?', whereArgs: [compensationId]);
      await txn.insert('cash_transactions', {
        'direction': 'out',
        'amount': amount,
        'source_type': 'compensation',
        'source_id': compensationId,
        'created_at': _now(),
        'note': 'صرف تعويض نقدي للعميل',
      });
    });
  }

  Future<List<Map<String, Object?>>> customerLedger(int customerId) async {
    final db = await database;
    return db.rawQuery('''
      SELECT * FROM (
        SELECT d.created_at AS date, CASE WHEN d.owner_type='customer' THEN 'تثليج' ELSE 'بيع' END AS title, p.name AS details,
          d.quantity AS quantity, d.quantity*d.unit_price AS debit, 0.0 AS credit
        FROM deliveries d JOIN products p ON p.id=d.product_id WHERE d.customer_id=?
        UNION ALL
        SELECT r.created_at, CASE WHEN d.owner_type='customer' THEN 'عكس رسوم تثليج' ELSE 'مرتجع' END, p.name, -r.quantity, 0.0, r.total
        FROM returns r JOIN deliveries d ON d.id=r.delivery_id JOIN products p ON p.id=d.product_id WHERE r.customer_id=?
        UNION ALL
        SELECT cp.created_at, 'تحصيل', COALESCE(cp.note,'دفعة من العميل'), 0, 0.0, cp.amount
        FROM customer_payments cp WHERE cp.customer_id=?
        UNION ALL
        SELECT co.created_at, 'تعويض نقدي مصروف', COALESCE(co.note,'تعويض نقدي'), 0, 0.0, co.amount
        FROM compensations co WHERE co.customer_id=? AND co.method='cash' AND co.status='paid'
      ) ORDER BY date ASC
    ''', [customerId, customerId, customerId, customerId]);
  }

  Future<double> customerBalance(int customerId) async {
    final db = await database;
    final r = await db.rawQuery('''
      SELECT COALESCE((SELECT SUM(quantity*unit_price) FROM deliveries WHERE customer_id=?),0) -
        COALESCE((SELECT SUM(total) FROM returns WHERE customer_id=?),0) -
        COALESCE((SELECT SUM(amount) FROM customer_payments WHERE customer_id=?),0) -
        COALESCE((SELECT SUM(amount) FROM compensations WHERE customer_id=? AND method='cash' AND status='paid'),0) AS balance
    ''', [customerId, customerId, customerId, customerId]);
    return (r.first['balance'] as num).toDouble();
  }

  Future<List<Map<String, Object?>>> supplierLedger(int supplierId) async {
    final db = await database;
    return db.rawQuery('''
      SELECT * FROM (
        SELECT pb.created_at AS date, 'شراء' AS title, p.name AS details,
          pb.quantity AS quantity, pb.total AS debit, 0.0 AS credit
        FROM purchase_batches pb JOIN products p ON p.id=pb.product_id WHERE pb.supplier_id=?
        UNION ALL
        SELECT sp.created_at, 'سداد', COALESCE(sp.note,'دفعة للمورد'), 0, 0.0, sp.amount
        FROM supplier_payments sp WHERE sp.supplier_id=?
      ) ORDER BY date ASC
    ''', [supplierId, supplierId]);
  }

  Future<double> supplierBalance(int supplierId) async {
    final db = await database;
    final r = await db.rawQuery('''
      SELECT COALESCE((SELECT SUM(total) FROM purchase_batches WHERE supplier_id=?),0) -
      COALESCE((SELECT SUM(amount) FROM supplier_payments WHERE supplier_id=?),0) AS balance
    ''', [supplierId, supplierId]);
    return (r.first['balance'] as num).toDouble();
  }

  Future<int> recordExpense(
      {required String category,
      required double amount,
      required bool operating,
      String? note}) async {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('expenses', {
        'category': category,
        'amount': amount,
        'is_operating': operating ? 1 : 0,
        'created_at': _now(),
        'note': note,
      });
      await txn.insert('cash_transactions', {
        'direction': 'out',
        'amount': amount,
        'source_type':
            operating ? 'operating_expense' : 'non_operating_payment',
        'source_id': id,
        'created_at': _now(),
        'note': note ?? category,
      });
      return id;
    });
  }

  Future<int> recordCashMovement(
      {required String direction,
      required double amount,
      required String note}) async {
    if (direction != 'in' && direction != 'out')
      throw ArgumentError('نوع الحركة غير صحيح');
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    if (note.trim().isEmpty) throw ArgumentError('البيان مطلوب');
    final db = await database;
    return db.insert('cash_transactions', {
      'direction': direction,
      'amount': amount,
      'source_type': 'manual',
      'created_at': _now(),
      'note': note.trim(),
    });
  }

  Future<int> recordWithdrawal({
    required double amount,
    required String recipient,
    required String reason,
    String? notes,
    DateTime? date,
  }) async {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    if (recipient.trim().isEmpty || reason.trim().isEmpty) {
      throw ArgumentError('اسم المستلم والسبب مطلوبان');
    }
    final db = await database;
    final createdAt = (date ?? DateTime.now()).toIso8601String();
    return db.transaction((txn) async {
      final id = await txn.insert('withdrawals', {
        'amount': amount,
        'recipient': recipient.trim(),
        'reason': reason.trim(),
        'notes': notes?.trim(),
        'created_at': createdAt,
      });
      await txn.insert('cash_transactions', {
        'direction': 'out',
        'amount': amount,
        'source_type': 'withdrawal',
        'source_id': id,
        'created_at': createdAt,
        'note': 'سحب نقدي - ${recipient.trim()} - ${reason.trim()}',
      });
      return id;
    });
  }

  Future<void> updateWithdrawal({
    required int id,
    required double amount,
    required String recipient,
    required String reason,
    String? notes,
    required String createdAt,
  }) async {
    if (amount <= 0) throw ArgumentError('المبلغ يجب أن يكون أكبر من صفر');
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
          'withdrawals',
          {
            'amount': amount,
            'recipient': recipient.trim(),
            'reason': reason.trim(),
            'notes': notes?.trim(),
            'created_at': createdAt,
          },
          where: 'id=?',
          whereArgs: [id]);
      await txn.update(
          'cash_transactions',
          {
            'amount': amount,
            'created_at': createdAt,
            'note': 'سحب نقدي - ${recipient.trim()} - ${reason.trim()}',
          },
          where: 'source_type=? AND source_id=?',
          whereArgs: ['withdrawal', id]);
    });
  }

  Future<void> deleteWithdrawal(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('cash_transactions',
          where: 'source_type=? AND source_id=?',
          whereArgs: ['withdrawal', id]);
      await txn.delete('withdrawals', where: 'id=?', whereArgs: [id]);
    });
  }

  Future<int> recordDamage(
      {required int customerId,
      required int productId,
      required int quantity,
      required String source,
      String? note}) async {
    if (quantity <= 0) throw ArgumentError('الكمية غير صحيحة');
    if (source != 'customer_incoming' && source != 'during_freezing') {
      throw ArgumentError('مصدر التلف غير صحيح');
    }
    final db = await database;
    return db.transaction((txn) async {
      final id = await txn.insert('damage_events', {
        'customer_id': customerId,
        'product_id': productId,
        'quantity': quantity,
        'source': source,
        'created_at': _now(),
        'note': note,
      });
      if (source == 'during_freezing') {
        // Customer-owned bottles already inside the factory move from freezing
        // to damaged; ownership does not change.
        await _changeStock(txn,
            productId: productId,
            ownerType: 'customer',
            ownerId: customerId,
            location: 'factory',
            state: 'freezing',
            delta: -quantity);
        await _changeStock(txn,
            productId: productId,
            ownerType: 'customer',
            ownerId: customerId,
            location: 'factory',
            state: 'damaged',
            delta: quantity);
        await txn.insert('stock_movements', {
          'product_id': productId,
          'quantity': quantity,
          'from_owner_type': 'customer',
          'from_owner_id': customerId,
          'to_owner_type': 'customer',
          'to_owner_id': customerId,
          'from_location': 'factory',
          'to_location': 'factory',
          'product_state': 'damaged',
          'movement_type': 'damage_during_freezing',
          'reference_type': 'damage',
          'reference_id': id,
          'created_at': _now(),
          'note': note,
        });
      } else {
        // Incoming damaged bottles physically move from the customer's custody
        // to the factory. Decrease the customer's location before increasing
        // factory-held damaged stock; both changes are atomic in this transaction.
        await _changeStock(txn,
            productId: productId,
            ownerType: 'customer',
            ownerId: customerId,
            location: 'customer',
            state: 'hot',
            delta: -quantity);
        await _changeStock(txn,
            productId: productId,
            ownerType: 'customer',
            ownerId: customerId,
            location: 'factory',
            state: 'damaged',
            delta: quantity);
        await txn.insert('stock_movements', {
          'product_id': productId,
          'quantity': quantity,
          'from_owner_type': 'customer',
          'from_owner_id': customerId,
          'to_owner_type': 'customer',
          'to_owner_id': customerId,
          'from_location': 'customer',
          'to_location': 'factory',
          'product_state': 'damaged',
          'movement_type': 'damaged_customer_incoming',
          'reference_type': 'damage',
          'reference_id': id,
          'created_at': _now(),
          'note': note,
        });
      }
      return id;
    });
  }

  Future<int> compensateWithBottles(
      {required int damageId, required int quantity, String? note}) async {
    if (quantity <= 0) throw ArgumentError('كمية التعويض غير صحيحة');
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn
          .query('damage_events', where: 'id=?', whereArgs: [damageId]);
      if (rows.isEmpty || rows.first['source'] != 'during_freezing') {
        throw StateError('التعويض بالدبب مسموح للتلف أثناء التثليج فقط');
      }
      final sums = await txn.rawQuery(
          "SELECT COALESCE(SUM(quantity),0) AS q FROM compensations WHERE damage_id=? AND method='bottles'",
          [damageId]);
      final already = (sums.first['q'] as num?)?.toInt() ?? 0;
      final damaged = rows.first['quantity'] as int;
      if (quantity > damaged - already)
        throw StateError(
            'كمية التعويض تتجاوز كمية التلف غير المعوضة (${damaged - already})');
      final customerId = rows.first['customer_id'] as int;
      final productId = rows.first['product_id'] as int;
      final id = await txn.insert('compensations', {
        'damage_id': damageId,
        'customer_id': customerId,
        'method': 'bottles',
        'quantity': quantity,
        'created_at': _now(),
        'note': note,
      });
      await _changeStock(txn,
          productId: productId,
          ownerType: 'factory',
          ownerId: 0,
          location: 'factory',
          state: 'hot',
          delta: -quantity);
      await _changeStock(txn,
          productId: productId,
          ownerType: 'customer',
          ownerId: customerId,
          location: 'customer',
          state: 'hot',
          delta: quantity);
      await txn.insert('stock_movements', {
        'product_id': productId,
        'quantity': quantity,
        'from_owner_type': 'factory',
        'from_owner_id': 0,
        'to_owner_type': 'customer',
        'to_owner_id': customerId,
        'from_location': 'factory',
        'to_location': 'customer',
        'product_state': 'hot',
        'movement_type': 'compensation',
        'reference_type': 'compensation',
        'reference_id': id,
        'created_at': _now(),
      });
      return id;
    });
  }

  Future<int> compensateWithCash(
      {required int damageId,
      required double amount,
      String status = 'pending',
      String? note}) async {
    if (amount <= 0) throw ArgumentError('مبلغ التعويض غير صحيح');
    if (status != 'pending')
      throw ArgumentError(
          'يسجل التعويض كمستحق أولاً، ثم يسجل صرفه من زر الصرف');
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn
          .query('damage_events', where: 'id=?', whereArgs: [damageId]);
      if (rows.isEmpty || rows.first['source'] != 'during_freezing') {
        throw StateError('التعويض النقدي مسموح للتلف أثناء التثليج فقط');
      }
      return txn.insert('compensations', {
        'damage_id': damageId,
        'customer_id': rows.first['customer_id'],
        'method': 'cash',
        'amount': amount,
        'status': 'pending',
        'created_at': _now(),
        'note': note,
      });
    });
  }

  Future<void> startFreezing({
    required int productId,
    required String ownerType,
    required int ownerId,
    required int quantity,
    String? note,
  }) async {
    if (quantity <= 0)
      throw ArgumentError('كمية التثليج يجب أن تكون أكبر من صفر');
    if (ownerType != 'factory' && ownerType != 'customer') {
      throw ArgumentError('نوع الملكية غير صحيح');
    }
    if ((ownerType == 'factory' && ownerId != 0) ||
        (ownerType == 'customer' && ownerId <= 0)) {
      throw ArgumentError('رقم المالك لا يتطابق مع نوع الملكية');
    }
    final db = await database;
    await db.transaction((txn) async {
      final sourceLocation = ownerType == 'factory' ? 'factory' : 'customer';
      await _changeStock(txn,
          productId: productId,
          ownerType: ownerType,
          ownerId: ownerId,
          location: sourceLocation,
          state: 'hot',
          delta: -quantity);
      await _changeStock(txn,
          productId: productId,
          ownerType: ownerType,
          ownerId: ownerId,
          location: 'factory',
          state: 'freezing',
          delta: quantity);
      await txn.insert('stock_movements', {
        'product_id': productId,
        'quantity': quantity,
        'from_owner_type': ownerType,
        'from_owner_id': ownerId,
        'to_owner_type': ownerType,
        'to_owner_id': ownerId,
        'from_location': sourceLocation,
        'to_location': 'factory',
        'product_state': 'freezing',
        'movement_type': 'freezing_start',
        'created_at': _now(),
        'note': note,
      });
    });
  }

  Future<void> finishFreezing({
    required int productId,
    required String ownerType,
    required int ownerId,
    required int quantity,
    String? note,
  }) async {
    if (quantity <= 0)
      throw ArgumentError('كمية الثلج يجب أن تكون أكبر من صفر');
    if (ownerType != 'factory' && ownerType != 'customer')
      throw ArgumentError('نوع الملكية غير صحيح');
    if ((ownerType == 'factory' && ownerId != 0) ||
        (ownerType == 'customer' && ownerId <= 0)) {
      throw ArgumentError('رقم المالك لا يتطابق مع نوع الملكية');
    }
    final db = await database;
    await db.transaction((txn) async {
      await _changeStock(txn,
          productId: productId,
          ownerType: ownerType,
          ownerId: ownerId,
          location: 'factory',
          state: 'freezing',
          delta: -quantity);
      await _changeStock(txn,
          productId: productId,
          ownerType: ownerType,
          ownerId: ownerId,
          location: 'factory',
          state: 'ice',
          delta: quantity);
      await txn.insert('stock_movements', {
        'product_id': productId,
        'quantity': quantity,
        'from_owner_type': ownerType,
        'from_owner_id': ownerId,
        'to_owner_type': ownerType,
        'to_owner_id': ownerId,
        'from_location': 'factory',
        'to_location': 'factory',
        'product_state': 'ice',
        'movement_type': 'freezing_complete',
        'created_at': _now(),
        'note': note,
      });
    });
  }

  Future<void> handoverIceToCustomer({
    required int productId,
    required int customerId,
    required int quantity,
    String? note,
  }) async {
    if (quantity <= 0)
      throw ArgumentError('كمية التسليم يجب أن تكون أكبر من صفر');
    if (customerId <= 0) throw ArgumentError('يجب تحديد العميل المالك للدبب');
    final db = await database;
    await db.transaction((txn) async {
      await _changeStock(txn,
          productId: productId,
          ownerType: 'customer',
          ownerId: customerId,
          location: 'factory',
          state: 'ice',
          delta: -quantity);
      await _changeStock(txn,
          productId: productId,
          ownerType: 'customer',
          ownerId: customerId,
          location: 'customer',
          state: 'ice',
          delta: quantity);
      await txn.insert('stock_movements', {
        'product_id': productId,
        'quantity': quantity,
        'from_owner_type': 'customer',
        'from_owner_id': customerId,
        'to_owner_type': 'customer',
        'to_owner_id': customerId,
        'from_location': 'factory',
        'to_location': 'customer',
        'product_state': 'ice',
        'movement_type': 'ice_handover',
        'created_at': _now(),
        'note': note,
      });
    });
  }

  Future<int> recordStocktake({
    required int productId,
    required String ownerType,
    required int ownerId,
    required String location,
    required String state,
    required int actualQuantity,
    String? note,
  }) async {
    if (actualQuantity < 0)
      throw ArgumentError('الكمية الفعلية لا يمكن أن تكون سالبة');
    if (ownerType != 'factory' && ownerType != 'customer')
      throw ArgumentError('نوع الملكية غير صحيح');
    if ((ownerType == 'factory' && ownerId != 0) ||
        (ownerType == 'customer' && ownerId <= 0))
      throw ArgumentError('حدد المالك الصحيح');
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('stock_balances',
          where:
              'product_id=? AND owner_type=? AND owner_id=? AND location=? AND product_state=?',
          whereArgs: [productId, ownerType, ownerId, location, state]);
      final systemQty = rows.isEmpty ? 0 : rows.first['quantity'] as int;
      final difference = actualQuantity - systemQty;
      final id = await txn.insert('stocktakes', {
        'product_id': productId,
        'owner_type': ownerType,
        'owner_id': ownerId,
        'location': location,
        'product_state': state,
        'system_quantity': systemQty,
        'actual_quantity': actualQuantity,
        'difference': difference,
        'note': note,
        'created_at': _now(),
      });
      if (difference != 0) {
        await _changeStock(txn,
            productId: productId,
            ownerType: ownerType,
            ownerId: ownerId,
            location: location,
            state: state,
            delta: difference);
        await txn.insert('stock_movements', {
          'product_id': productId,
          'quantity': difference.abs(),
          'from_owner_type': difference < 0 ? ownerType : null,
          'from_owner_id': difference < 0 ? ownerId : null,
          'to_owner_type': difference > 0 ? ownerType : null,
          'to_owner_id': difference > 0 ? ownerId : null,
          'from_location': difference < 0 ? location : null,
          'to_location': difference > 0 ? location : null,
          'product_state': state,
          'movement_type':
              difference > 0 ? 'stocktake_increase' : 'stocktake_decrease',
          'reference_type': 'stocktake',
          'reference_id': id,
          'created_at': _now(),
          'note': note,
        });
      }
      return id;
    });
  }

  Future<List<Map<String, Object?>>> stocktakeHistory({int limit = 100}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT s.*, p.name AS product_name,
        CASE WHEN s.owner_type='factory' THEN 'المصنع' ELSE COALESCE(c.name,'عميل') END AS owner_name
      FROM stocktakes s JOIN products p ON p.id=s.product_id
      LEFT JOIN customers c ON s.owner_type='customer' AND c.id=s.owner_id
      ORDER BY s.id DESC LIMIT ?
    ''', [limit]);
  }

  Future<List<Map<String, Object?>>> stockOverview() async {
    final db = await database;
    return db.rawQuery("""
      SELECT b.*, p.name AS product_name,
        CASE WHEN b.owner_type='factory' THEN 'المصنع' ELSE COALESCE(c.name, 'عميل') END AS owner_name
      FROM stock_balances b
      JOIN products p ON p.id=b.product_id
      LEFT JOIN customers c ON b.owner_type='customer' AND c.id=b.owner_id
      WHERE b.quantity > 0
      ORDER BY p.name, b.owner_type, owner_name, b.location, b.product_state
    """);
  }

  Future<List<Map<String, Object?>>> stockMovementHistory(
      {int limit = 100}) async {
    final db = await database;
    return db.rawQuery("""
      SELECT m.*, p.name AS product_name,
        CASE WHEN m.from_owner_type IS NULL THEN '—'
             WHEN m.from_owner_type='factory' THEN 'المصنع'
             ELSE COALESCE(cf.name, 'عميل') END AS from_owner_name,
        CASE WHEN m.to_owner_type IS NULL THEN '—'
             WHEN m.to_owner_type='factory' THEN 'المصنع'
             ELSE COALESCE(ct.name, 'عميل') END AS to_owner_name
      FROM stock_movements m
      JOIN products p ON p.id=m.product_id
      LEFT JOIN customers cf ON m.from_owner_type='customer' AND cf.id=m.from_owner_id
      LEFT JOIN customers ct ON m.to_owner_type='customer' AND ct.id=m.to_owner_id
      ORDER BY m.id DESC LIMIT ?
    """, [limit]);
  }

  String _dateStart(DateTime date) =>
      DateTime(date.year, date.month, date.day).toIso8601String();
  String _dateEndExclusive(DateTime date) =>
      DateTime(date.year, date.month, date.day + 1).toIso8601String();

  Future<Map<String, Object?>> financialReport(
      {required DateTime from, required DateTime to}) async {
    if (to.isBefore(from))
      throw ArgumentError('تاريخ النهاية يسبق تاريخ البداية');
    final db = await database;
    final start = _dateStart(from);
    final end = _dateEndExclusive(to);
    Future<double> scalar(String sql, List<Object?> args) async {
      final rows = await db.rawQuery(sql, args);
      return ((rows.first.values.first as num?) ?? 0).toDouble();
    }

    final sales = await scalar(
        "SELECT COALESCE(SUM(quantity*unit_price),0) FROM deliveries WHERE created_at>=? AND created_at<?",
        [start, end]);
    final freezingRevenue = await scalar(
        "SELECT COALESCE(SUM(quantity*unit_price),0) FROM deliveries WHERE owner_type='customer' AND created_at>=? AND created_at<?",
        [start, end]);
    final returns = await scalar(
        "SELECT COALESCE(SUM(total),0) FROM returns WHERE created_at>=? AND created_at<?",
        [start, end]);
    final qtyRows = await db.rawQuery('''
      SELECT COALESCE((SELECT SUM(quantity) FROM deliveries WHERE created_at>=? AND created_at<?),0) -
             COALESCE((SELECT SUM(quantity) FROM returns WHERE created_at>=? AND created_at<?),0) AS qty
    ''', [start, end, start, end]);
    final soldQty = (qtyRows.first['qty'] as num).toInt();
    final purchases = await scalar(
        "SELECT COALESCE(SUM(total),0) FROM purchase_batches WHERE created_at>=? AND created_at<?",
        [start, end]);
    final operatingExpenses = await scalar(
        "SELECT COALESCE(SUM(amount),0) FROM expenses WHERE is_operating=1 AND created_at>=? AND created_at<?",
        [start, end]);
    final allExpenses = await scalar(
        "SELECT COALESCE(SUM(amount),0) FROM expenses WHERE created_at>=? AND created_at<?",
        [start, end]);
    final cashCompensation = await scalar('''
      SELECT COALESCE(SUM(amount),0) FROM cash_transactions
      WHERE source_type='compensation' AND direction='out' AND created_at>=? AND created_at<?
    ''', [start, end]);
    final bottleCompRows = await db.rawQuery('''
      SELECT COALESCE(SUM(c.quantity * COALESCE((
        SELECT SUM(pb.quantity*pb.unit_price)*1.0/NULLIF(SUM(pb.quantity),0)
        FROM purchase_batches pb WHERE pb.product_id=d.product_id AND pb.created_at<?
      ),0)),0) AS cost
      FROM compensations c JOIN damage_events d ON d.id=c.damage_id
      WHERE c.method='bottles' AND c.created_at>=? AND c.created_at<?
    ''', [end, start, end]);
    final bottleCompCost =
        ((bottleCompRows.first['cost'] as num?) ?? 0).toDouble();
    final cogsRows = await db.rawQuery('''
      SELECT COALESCE(SUM(net.qty * COALESCE(cost.avg_cost,0)),0) AS cost
      FROM (
        SELECT product_id, SUM(quantity) AS qty FROM deliveries
        WHERE owner_type='factory' AND created_at>=? AND created_at<? GROUP BY product_id
        UNION ALL
        SELECT d.product_id, -SUM(r.quantity) AS qty FROM returns r
        JOIN deliveries d ON d.id=r.delivery_id
        WHERE d.owner_type='factory' AND r.created_at>=? AND r.created_at<? GROUP BY d.product_id
      ) net
      LEFT JOIN (
        SELECT product_id, SUM(quantity*unit_price)*1.0/NULLIF(SUM(quantity),0) AS avg_cost
        FROM purchase_batches WHERE created_at<? GROUP BY product_id
      ) cost ON cost.product_id=net.product_id
    ''', [start, end, start, end, end]);
    final cogs = ((cogsRows.first['cost'] as num?) ?? 0).toDouble();
    final missingCostRows = await db.rawQuery('''
      SELECT COUNT(DISTINCT d.product_id) AS n FROM deliveries d
      WHERE d.owner_type='factory' AND d.created_at>=? AND d.created_at<? AND NOT EXISTS (
        SELECT 1 FROM purchase_batches pb WHERE pb.product_id=d.product_id AND pb.created_at<?
      )
    ''', [start, end, end]);
    final missingCostProducts =
        (missingCostRows.first['n'] as num?)?.toInt() ?? 0;
    final netSales = sales - returns;
    final estimatedProfit =
        netSales - cogs - operatingExpenses - cashCompensation - bottleCompCost;
    final cashIn = await scalar(
        "SELECT COALESCE(SUM(amount),0) FROM cash_transactions WHERE direction='in' AND created_at>=? AND created_at<?",
        [start, end]);
    final cashOut = await scalar(
        "SELECT COALESCE(SUM(amount),0) FROM cash_transactions WHERE direction='out' AND created_at>=? AND created_at<?",
        [start, end]);
    final stock = await db.rawQuery('''
      SELECT COALESCE(SUM(b.quantity * COALESCE((SELECT SUM(pb.quantity*pb.unit_price)*1.0/NULLIF(SUM(pb.quantity),0)
        FROM purchase_batches pb WHERE pb.product_id=b.product_id),0)),0) AS value,
        COALESCE(SUM(b.quantity),0) AS quantity
      FROM stock_balances b WHERE b.quantity>0 AND b.owner_type='factory'
    ''');
    return {
      'sales': sales,
      'freezing_revenue': freezingRevenue,
      'returns': returns,
      'net_sales': netSales,
      'sold_quantity': soldQty,
      'purchases': purchases,
      'cogs': cogs,
      'missing_cost_products': missingCostProducts,
      'operating_expenses': operatingExpenses,
      'all_expenses': allExpenses,
      'cash_compensation': cashCompensation,
      'bottle_compensation_cost': bottleCompCost,
      'estimated_profit': estimatedProfit,
      'cash_in': cashIn,
      'cash_out': cashOut,
      'stock_value': ((stock.first['value'] as num?) ?? 0).toDouble(),
      'stock_quantity': ((stock.first['quantity'] as num?) ?? 0).toInt(),
    };
  }

  Future<List<Map<String, Object?>>> salesReportRows(
      {required DateTime from, required DateTime to}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT d.created_at AS date, c.name AS customer, p.name AS product,
        d.quantity, d.product_state AS state, d.unit_price, d.quantity*d.unit_price AS total
      FROM deliveries d JOIN customers c ON c.id=d.customer_id JOIN products p ON p.id=d.product_id
      WHERE d.created_at>=? AND d.created_at<? ORDER BY d.created_at
    ''', [_dateStart(from), _dateEndExclusive(to)]);
  }

  Future<List<Map<String, Object?>>> returnReportRows(
      {required DateTime from, required DateTime to}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT r.created_at AS date, c.name AS customer, p.name AS product,
        r.quantity, r.unit_price, r.total, r.note
      FROM returns r JOIN deliveries d ON d.id=r.delivery_id
      JOIN customers c ON c.id=r.customer_id JOIN products p ON p.id=d.product_id
      WHERE r.created_at>=? AND r.created_at<? ORDER BY r.created_at
    ''', [_dateStart(from), _dateEndExclusive(to)]);
  }

  Future<List<Map<String, Object?>>> purchaseReportRows(
      {required DateTime from, required DateTime to}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT pb.created_at AS date, s.name AS supplier, p.name AS product,
        pb.quantity, pb.unit_price, pb.total, pb.paid, pb.remaining
      FROM purchase_batches pb JOIN suppliers s ON s.id=pb.supplier_id JOIN products p ON p.id=pb.product_id
      WHERE pb.created_at>=? AND pb.created_at<? ORDER BY pb.created_at
    ''', [_dateStart(from), _dateEndExclusive(to)]);
  }

  Future<List<Map<String, Object?>>> supplierPaymentReportRows(
      {required DateTime from, required DateTime to}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT sp.created_at AS date, s.name AS supplier, sp.amount, sp.note
      FROM supplier_payments sp JOIN suppliers s ON s.id=sp.supplier_id
      WHERE sp.created_at>=? AND sp.created_at<? ORDER BY sp.created_at
    ''', [_dateStart(from), _dateEndExclusive(to)]);
  }

  Future<List<Map<String, Object?>>> expenseReportRows(
      {required DateTime from, required DateTime to}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT created_at AS date, category, amount, CASE WHEN is_operating=1 THEN 'تشغيلي' ELSE 'غير تشغيلي' END AS kind, note
      FROM expenses WHERE created_at>=? AND created_at<? ORDER BY created_at
    ''', [_dateStart(from), _dateEndExclusive(to)]);
  }

  Future<List<Map<String, Object?>>> currentStockReportRows() async {
    final db = await database;
    return db.rawQuery('''
      SELECT p.name AS product, b.product_state AS state, b.location,
        CASE WHEN b.owner_type='factory' THEN 'المصنع' ELSE COALESCE(c.name,'عميل') END AS owner,
        b.quantity,
        COALESCE((SELECT SUM(pb.quantity*pb.unit_price)*1.0/NULLIF(SUM(pb.quantity),0)
          FROM purchase_batches pb WHERE pb.product_id=b.product_id),0) AS average_cost,
        b.quantity*COALESCE((SELECT SUM(pb.quantity*pb.unit_price)*1.0/NULLIF(SUM(pb.quantity),0)
          FROM purchase_batches pb WHERE pb.product_id=b.product_id),0) AS estimated_value
      FROM stock_balances b JOIN products p ON p.id=b.product_id
      LEFT JOIN customers c ON b.owner_type='customer' AND c.id=b.owner_id
      WHERE b.quantity>0 ORDER BY p.name, owner, b.product_state
    ''');
  }

  Future<Map<String, int>> counts() async {
    final db = await database;
    Future<int> count(String table) async {
      final r = await db.rawQuery('SELECT COUNT(*) AS n FROM $table');
      return (r.first['n'] as int?) ?? 0;
    }

    return {
      'products': await count('products'),
      'customers': await count('customers'),
      'suppliers': await count('suppliers'),
      'purchases': await count('purchase_batches'),
      'deliveries': await count('deliveries'),
      'returns': await count('returns'),
    };
  }
}
