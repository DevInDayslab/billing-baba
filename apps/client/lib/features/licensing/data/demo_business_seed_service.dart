import 'package:billing_baba/core/database/database.dart';
import 'package:billing_baba/features/licensing/domain/demo_business_constants.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

class DemoBusinessSeedService {
  DemoBusinessSeedService(this._db);

  final AppDatabase _db;

  Future<void> ensureSeeded() async {
    final existing =
        await (_db.select(_db.itemsLocal)
              ..where(
                (t) => t.businessId.equals(DemoBusinessConstants.businessId),
              )
              ..limit(1))
            .getSingleOrNull();
    if (existing != null) {
      return;
    }

    final now = DateTime.now().toUtc();
    const uuid = Uuid();

    await _db.batch((batch) {
      batch.insertAll(_db.itemsLocal, [
        ItemsLocalCompanion.insert(
          id: uuid.v4(),
          businessId: DemoBusinessConstants.businessId,
          name: 'Demo Notebook',
          salePrice: const Value('120'),
          purchasePrice: const Value('80'),
          barcode: Value('8901000000001'),
          createdAt: now,
          updatedAt: now,
        ),
        ItemsLocalCompanion.insert(
          id: uuid.v4(),
          businessId: DemoBusinessConstants.businessId,
          name: 'Demo Pen Pack',
          salePrice: const Value('50'),
          purchasePrice: const Value('30'),
          barcode: Value('8901000000002'),
          createdAt: now,
          updatedAt: now,
        ),
      ]);
    });
  }
}
