import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/item_vyapar_settings.dart';
import 'package:billing_baba/features/inventory/utils/item_vyapar_label_codec.dart';

enum ItemBatchTrackingField {
  batchNo,
  mrp,
  mfgDate,
  expDate,
  modelNo,
  size,
  openingQty,
}

class ItemBatchTrackingColumn {
  const ItemBatchTrackingColumn({
    required this.field,
    required this.label,
    this.dateFormatId,
  });

  final ItemBatchTrackingField field;
  final String label;
  final String? dateFormatId;
}

extension ItemVyaparBatchTracking on ItemVyaparExtension {
  bool get hasBatchTrackingFieldsConfigured =>
      batchNoEnabled ||
      batchExpDateEnabled ||
      batchMfgDateEnabled ||
      batchModelNoEnabled ||
      batchSizeEnabled;

  ItemVyaparExtension withSyncedBatchTrackingEnabled() {
    return copyWith(batchTrackingEnabled: hasBatchTrackingFieldsConfigured);
  }

  /// Vyapar allows serial **or** batch tracking — not both at business settings level.
  ItemVyaparExtension withSerialTrackingExclusive(bool enabled) {
    if (!enabled) return copyWith(serialTrackingEnabled: false);
    return copyWith(
      serialTrackingEnabled: true,
      batchNoEnabled: false,
      batchExpDateEnabled: false,
      batchMfgDateEnabled: false,
      batchModelNoEnabled: false,
      batchSizeEnabled: false,
      batchTrackingEnabled: false,
    );
  }

  List<ItemBatchTrackingColumn> openingStockBatchColumns() {
    final columns = <ItemBatchTrackingColumn>[];
    if (batchNoEnabled) {
      columns.add(
        ItemBatchTrackingColumn(
          field: ItemBatchTrackingField.batchNo,
          label: ItemVyaparLabelCodec.resolve(
            batchNoLabel,
            ItemVyaparDefaultLabels.batchNo,
          ),
        ),
      );
    }
    if (useMrpForBatchTracking) {
      columns.add(
        ItemBatchTrackingColumn(
          field: ItemBatchTrackingField.mrp,
          label: ItemVyaparLabelCodec.resolve(
            mrpLabel,
            ItemVyaparDefaultLabels.mrp,
          ),
        ),
      );
    }
    if (batchModelNoEnabled) {
      columns.add(
        ItemBatchTrackingColumn(
          field: ItemBatchTrackingField.modelNo,
          label: ItemVyaparLabelCodec.resolve(
            batchModelNoLabel,
            ItemVyaparDefaultLabels.modelNo,
          ),
        ),
      );
    }
    if (batchMfgDateEnabled) {
      columns.add(
        ItemBatchTrackingColumn(
          field: ItemBatchTrackingField.mfgDate,
          label: ItemVyaparLabelCodec.resolve(
            batchMfgDateLabel,
            ItemVyaparDefaultLabels.mfgDate,
          ),
          dateFormatId: ItemFieldCatalog.resolveBatchDateFormatId(
            batchMfgDateFormatId,
          ),
        ),
      );
    }
    if (batchExpDateEnabled) {
      columns.add(
        ItemBatchTrackingColumn(
          field: ItemBatchTrackingField.expDate,
          label: ItemVyaparLabelCodec.resolve(
            batchExpDateLabel,
            ItemVyaparDefaultLabels.expDate,
          ),
          dateFormatId: ItemFieldCatalog.resolveBatchDateFormatId(
            batchExpDateFormatId,
          ),
        ),
      );
    }
    if (batchSizeEnabled) {
      columns.add(
        ItemBatchTrackingColumn(
          field: ItemBatchTrackingField.size,
          label: ItemVyaparLabelCodec.resolve(
            batchSizeLabel,
            ItemVyaparDefaultLabels.size,
          ),
        ),
      );
    }
    columns.add(
      const ItemBatchTrackingColumn(
        field: ItemBatchTrackingField.openingQty,
        label: 'OPENING QTY',
      ),
    );
    return columns;
  }
}

String formatItemBatchDate(DateTime? date, String? formatId) =>
    ItemFieldCatalog.formatBatchDate(date, formatId);

DateTime? parseItemBatchDate(String raw, String? formatId) =>
    ItemFieldCatalog.parseBatchDate(raw, formatId);

extension ItemSettingsExpiryTracking on ItemSettings {
  /// With business expiry tracking on, the item form offers Batch No. and
  /// Exp. date for opening stock without a separate batch-field setup.
  /// Serial-tracking businesses are left alone (batch and serial are exclusive).
  ItemSettings withExpiryTracking({required bool enabled}) {
    if (!enabled || vyapar.serialTrackingEnabled) return this;
    return copyWithVyapar(
      (v) => v
          .copyWith(batchNoEnabled: true, batchExpDateEnabled: true)
          .withSyncedBatchTrackingEnabled(),
    );
  }
}
