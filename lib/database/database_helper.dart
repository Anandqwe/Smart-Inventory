// --- DATABASE HELPER ---
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart';
import 'package:smart_inventory/services/analytics_sync_service.dart';
import 'package:sqflite/sqflite.dart';

abstract class RefreshableState<T extends StatefulWidget> extends State<T> {
  void refreshData();
}

class DBProvider {
  static final DBProvider db = DBProvider._();
  DBProvider._();

  static const String _dbName = 'business.db';
  static const int _dbVersion = 2;

  static Database? _database;
  static Future<Database>? _initFuture;

  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _initFuture ??= initDB();
    try {
      _database = await _initFuture!;
      return _database!;
    } catch (e) {
      _initFuture = null;
      rethrow;
    }
  }

  Future<Database> initDB() async {
    final String path = join(await getDatabasesPath(), _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE products(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            price REAL NOT NULL CHECK (price >= 0),
            cost REAL NOT NULL CHECK (cost >= 0),
            stock INTEGER NOT NULL CHECK (stock >= 0)
          )
        ''');
        await db.execute('''
          CREATE TABLE sales(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            total REAL NOT NULL,
            date TEXT NOT NULL,
            items TEXT NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_sales_date ON sales(date)');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(date)',
          );
        }
      },
    );
  }

  Future<int> addProduct(
      String name,
      double price,
      double cost,
      int stock,
      ) async {
    final String trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Product name cannot be empty.');
    }
    if (price < 0 || cost < 0 || stock < 0) {
      throw ArgumentError('Price, cost, and stock must be non-negative.');
    }

    final dbClient = await database;
    final int id = await dbClient.transaction((txn) async {
      final existing = await txn.query(
        'products',
        columns: ['id'],
        where: 'LOWER(TRIM(name)) = ?',
        whereArgs: [trimmedName.toLowerCase()],
        limit: 1,
      );

      if (existing.isNotEmpty) {
        throw ArgumentError(
          'Product "$trimmedName" is already available in stock. Please update it instead.',
        );
      }

      return await txn.insert('products', {
        'name': trimmedName,
        'price': price,
        'cost': cost,
        'stock': stock,
      });
    });
    AnalyticsSyncService.instance.markDirty();
    return id;
  }

  Future<List<Map<String, dynamic>>> getProducts() async {
    final dbClient = await database;
    return dbClient.query('products', orderBy: 'id DESC');
  }

  Future<void> completeSale(List<Map<String, dynamic>> cartItems) async {
    if (cartItems.isEmpty) {
      throw ArgumentError('Cannot complete a sale with an empty cart.');
    }

    final dbClient = await database;
    final double total = cartItems.fold<double>(0.0, (sum, item) {
      final double price = (item['price'] as num).toDouble();
      final int qty = (item['qty'] as num).toInt();
      if (qty <= 0) {
        throw ArgumentError('Item quantity must be greater than zero.');
      }
      return sum + (price * qty);
    });

    final String itemsJson = jsonEncode(cartItems);

    await dbClient.transaction((txn) async {
      // 1. Deduct stock atomically and verify sufficient stock exists
      for (final item in cartItems) {
        final int id = (item['id'] as num).toInt();
        final int qty = (item['qty'] as num).toInt();

        final int updatedRows = await txn.rawUpdate(
          'UPDATE products SET stock = stock - ? WHERE id = ? AND stock >= ?',
          [qty, id, qty],
        );

        if (updatedRows == 0) {
          throw StateError(
            'Insufficient stock or product not found for item ID $id.',
          );
        }
      }

      // 2. Insert the Sale Record only after all stock deductions succeed
      await txn.insert('sales', {
        'total': total,
        'date': DateTime.now().toIso8601String(),
        'items': itemsJson,
      });
    });
    AnalyticsSyncService.instance.markDirty();
  }

  Future<List<Map<String, dynamic>>> getSales({String? year}) async {
    final dbClient = await database;
    if (year != null && year.isNotEmpty) {
      final int? parsedYear = int.tryParse(year);
      if (parsedYear != null) {
        final String startDate = '$parsedYear-01-01';
        final String endDate = '${parsedYear + 1}-01-01';
        return dbClient.query(
          'sales',
          where: 'date >= ? AND date < ?',
          whereArgs: [startDate, endDate],
          orderBy: 'id DESC',
        );
      }
      return dbClient.query(
        'sales',
        where: "strftime('%Y', date) = ?",
        whereArgs: [year],
        orderBy: 'id DESC',
      );
    }
    return dbClient.query('sales', orderBy: 'id DESC');
  }

  Future<int> updateProduct(
      int id,
      String name,
      double price,
      double cost,
      int stock,
      ) async {
    final String trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Product name cannot be empty.');
    }
    if (price < 0 || cost < 0 || stock < 0) {
      throw ArgumentError('Price, cost, and stock must be non-negative.');
    }

    final dbClient = await database;
    final int count = await dbClient.update(
      'products',
      {'name': trimmedName, 'price': price, 'cost': cost, 'stock': stock},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count > 0) {
      AnalyticsSyncService.instance.markDirty();
    }
    return count;
  }

  Future<int> deleteProduct(int id) async {
    final dbClient = await database;
    final int count = await dbClient.delete(
      'products',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count > 0) {
      AnalyticsSyncService.instance.markDirty();
    }
    return count;
  }

  Future<void> returnSale(Map<String, dynamic> sale) async {
    final dynamic saleId = sale['id'];
    final dynamic rawItems = sale['items'];
    if (saleId == null || rawItems is! String || rawItems.isEmpty) {
      throw ArgumentError('Invalid sale record for return.');
    }

    final dynamic decoded = jsonDecode(rawItems);
    if (decoded is! List) {
      throw const FormatException('Sale items payload is not a valid list.');
    }

    final dbClient = await database;

    await dbClient.transaction((txn) async {
      for (final item in decoded) {
        if (item is Map) {
          final int? id = (item['id'] as num?)?.toInt();
          final int? qty = (item['qty'] as num?)?.toInt();
          if (id != null && qty != null && qty > 0) {
            await txn.rawUpdate(
              'UPDATE products SET stock = stock + ? WHERE id = ?',
              [qty, id],
            );
          }
        }
      }

      await txn.delete('sales', where: 'id = ?', whereArgs: [saleId]);
    });
    AnalyticsSyncService.instance.markDirty();
  }

  static Future<void> closeDatabase() async {
    final dbInstance = _database;
    _database = null;
    _initFuture = null;
    if (dbInstance != null && dbInstance.isOpen) {
      await dbInstance.close();
    }
  }
}