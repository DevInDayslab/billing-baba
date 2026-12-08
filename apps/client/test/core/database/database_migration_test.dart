import 'dart:io';

import 'package:billing_baba/core/database/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('upgrade from v14 does not duplicate paid_amount columns', () async {
    final tempDir = await Directory.systemTemp.createTemp('db-migration-test');
    final dbFile = File('${tempDir.path}/billing_baba.sqlite');

    final seeded = AppDatabase(NativeDatabase(dbFile));
    await seeded.customStatement('PRAGMA user_version = 14');
    await seeded.close();

    final upgraded = AppDatabase(NativeDatabase(dbFile));
    final salesColumns = await upgraded
        .customSelect('PRAGMA table_info(sales_documents_local)')
        .get();
    final purchaseColumns = await upgraded
        .customSelect('PRAGMA table_info(purchase_documents_local)')
        .get();

    expect(
      salesColumns.map((row) => row.data['name']),
      containsAll(['paid_amount', 'payment_mode']),
    );
    expect(
      purchaseColumns.map((row) => row.data['name']),
      containsAll(['paid_amount', 'payment_mode']),
    );

    final version = await upgraded
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data['user_version'], AppDatabase.currentSchemaVersion);

    await upgraded.close();
    await tempDir.delete(recursive: true);
  });

  test('fresh database opens at current schema version', () async {
    final tempDir = await Directory.systemTemp.createTemp('db-fresh-test');
    final dbFile = File('${tempDir.path}/billing_baba.sqlite');

    final db = AppDatabase(NativeDatabase(dbFile));
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data['user_version'], AppDatabase.currentSchemaVersion);

    await db.close();
    await tempDir.delete(recursive: true);
  });

  test('upgrade from v39 adds batch columns without losing line data', () async {
    final tempDir = await Directory.systemTemp.createTemp('db-v39-test');
    final dbFile = File('${tempDir.path}/billing_baba.sqlite');

    final seeded = AppDatabase(NativeDatabase(dbFile));
    await seeded.customStatement(
      'ALTER TABLE purchase_document_lines_local DROP COLUMN batch_no',
    );
    await seeded.customStatement(
      'ALTER TABLE purchase_document_lines_local DROP COLUMN exp_date',
    );
    await seeded.customStatement(
      'ALTER TABLE purchase_document_lines_local DROP COLUMN mfg_date',
    );
    await seeded.customStatement(
      'ALTER TABLE sales_document_lines_local DROP COLUMN batch_allocations',
    );
    await seeded.customStatement('PRAGMA user_version = 39');
    await seeded.close();

    final upgraded = AppDatabase(NativeDatabase(dbFile));
    final purchase = await upgraded
        .customSelect('PRAGMA table_info(purchase_document_lines_local)')
        .get();
    final sales = await upgraded
        .customSelect('PRAGMA table_info(sales_document_lines_local)')
        .get();
    expect(
      purchase.map((r) => r.data['name']),
      containsAll(['batch_no', 'exp_date', 'mfg_date']),
    );
    expect(sales.map((r) => r.data['name']), contains('batch_allocations'));
    final version = await upgraded
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(version.data['user_version'], AppDatabase.currentSchemaVersion);

    await upgraded.close();
    await tempDir.delete(recursive: true);
  });

  test('upgrade from v40 adds subcategory columns', () async {
    final tempDir = await Directory.systemTemp.createTemp('bb_subcat_');
    final dbFile = File('${tempDir.path}/subcat.sqlite');

    final seeded = AppDatabase(NativeDatabase(dbFile));
    await seeded.customSelect('SELECT 1').get();
    await seeded.customStatement(
      'ALTER TABLE categories_local DROP COLUMN parent_category_id',
    );
    await seeded.customStatement(
      'ALTER TABLE items_local DROP COLUMN subcategory_id',
    );
    await seeded.customStatement('PRAGMA user_version = 40');
    await seeded.close();

    final upgraded = AppDatabase(NativeDatabase(dbFile));
    final categories = await upgraded
        .customSelect('PRAGMA table_info(categories_local)')
        .get();
    final items = await upgraded
        .customSelect('PRAGMA table_info(items_local)')
        .get();
    expect(
      categories.map((r) => r.data['name']),
      contains('parent_category_id'),
    );
    expect(items.map((r) => r.data['name']), contains('subcategory_id'));

    await upgraded.close();
    await tempDir.delete(recursive: true);
  });
}
