import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/inventory_constants.dart';
import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/models/brand_model.dart';
import 'package:billing_baba/features/inventory/models/bulk_item_row_draft.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/mappers/category_mapper.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_style.dart';
import 'package:billing_baba/features/inventory/utils/item_add_item_visibility.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum BulkUpdateItemsTab { pricing, stock, itemInformation }

enum BulkFilterKind { text, number, options, date }

class BulkFilterOption {
  const BulkFilterOption(this.value, this.label);

  final String value;
  final String label;
}

/// Everything that decides which columns exist and what their lists offer.
class BulkUpdateLookups {
  const BulkUpdateLookups({
    required this.settings,
    required this.itemType,
    this.categories = const [],
    this.brands = const [],
    this.units = const [],
    this.wholesaleAvailable = true,
  });

  final ItemSettings settings;
  final ItemType itemType;

  /// Categories and subcategories (those with a parent id).
  final List<InventoryCategory> categories;
  final List<BrandModel> brands;
  final List<InventoryUnit> units;

  /// False when the saved wholesale prices could not be read.
  final bool wholesaleAvailable;
}

class BulkUpdateColumn {
  const BulkUpdateColumn({
    required this.key,
    required this.label,
    required this.width,
    required this.build,
    required this.filterKind,
    required this.filterValue,
    this.filterOnLiveValue = false,
    this.filterOptions,
  });

  /// Stable id shared by the same column on different tabs.
  final String key;
  final String label;
  final double width;
  final Widget Function(
    BuildContext context,
    BulkItemRowDraft draft,
    VoidCallback onChanged,
  )
  build;

  final BulkFilterKind filterKind;

  /// The value a filter is matched against: a `String`, or a `DateTime` for
  /// [BulkFilterKind.date]. Options filters match on the option value.
  final Object? Function(BulkItemRowDraft draft) filterValue;

  /// Filter on the edited (unsaved) value instead of the saved one. Used for
  /// input-only columns that have no saved value.
  final bool filterOnLiveValue;

  final List<BulkFilterOption> Function(Iterable<BulkItemRowDraft> drafts)?
  filterOptions;

  /// "ITEM NAME *" -> "Item Name".
  String get filterLabel => label
      .replaceAll('*', '')
      .trim()
      .split(' ')
      .map(
        (word) => word.isEmpty
            ? word
            : word[0].toUpperCase() + word.substring(1).toLowerCase(),
      )
      .join(' ');
}

/// Pinned to the left on every tab.
final bulkUpdateNameColumn = _text(
  'name',
  'ITEM NAME *',
  (d) => d.name,
  (d, v) => d.name = v,
  width: 240,
);

/// The scrolling columns of [tab], limited to what the item settings and item
/// type allow. Empty when the tab has nothing to edit.
List<BulkUpdateColumn> bulkUpdateColumns(
  BulkUpdateItemsTab tab,
  BulkUpdateLookups lookups,
) => switch (tab) {
  BulkUpdateItemsTab.pricing => _pricingColumns(lookups),
  BulkUpdateItemsTab.stock => _stockColumns(lookups),
  BulkUpdateItemsTab.itemInformation => _informationColumns(lookups),
};

List<BulkUpdateColumn> _pricingColumns(BulkUpdateLookups lookups) {
  final settings = lookups.settings;
  final visible = settings.addItemVisibility;
  final isProduct = lookups.itemType == ItemType.product;
  // Sale price follows the MRP discount only when that setting is on.
  final derive = visible.showMrpSaleDiscount;

  return [
    if (settings.itemCategory) _categoryColumn(lookups),
    if (settings.hsnSacCode) _hsnColumn(),
    if (isProduct) ...[
      _money(
        'purchasePrice',
        'PURCHASE',
        (d) => d.purchasePrice,
        (d, v) => d.purchasePrice = v,
      ),
      _taxModeColumn(
        'purchaseTaxMode',
        'PURCH. TAX',
        (d) => d.purchaseTaxMode,
        (d, v) => d.purchaseTaxMode = v,
      ),
    ],
    if (visible.showMrp)
      _money(
        'mrp',
        visible.mrpLabel.toUpperCase(),
        (d) => d.mrp,
        (d, v) => d.setMrp(v, derive: derive),
      ),
    if (visible.showMrpSaleDiscount) ...[
      _number(
        'mrpSaleDiscount',
        'DISC. ON MRP',
        (d) => d.mrpSaleDiscount,
        (d, v) => d.setMrpSaleDiscount(v, derive: derive),
      ),
      _discountKindColumn(
        'mrpSaleDiscountKind',
        'MRP DISC. TYPE',
        (d) => d.mrpSaleDiscountKind,
        (d, v) => d.setMrpSaleDiscountKind(v, derive: derive),
      ),
    ],
    _money(
      'salePrice',
      'SALE PRICE',
      (d) => d.salePrice,
      (d, v) => d.setSalePrice(v, derive: derive),
    ),
    _taxModeColumn(
      'saleTaxMode',
      'SALE TAX',
      (d) => d.saleTaxMode,
      (d, v) => d.saleTaxMode = v,
    ),
    if (visible.showSalePriceDiscount) ...[
      _number(
        'salePriceDiscount',
        'SALE DISC.',
        (d) => d.salePriceDiscount,
        (d, v) => d.salePriceDiscount = v,
      ),
      _discountKindColumn(
        'salePriceDiscountKind',
        'SALE DISC. TYPE',
        (d) => d.salePriceDiscountKind,
        (d, v) => d.salePriceDiscountKind = v,
      ),
    ],
    if (settings.wholesalePrice && lookups.wholesaleAvailable) ...[
      _money(
        'wholesalePrice',
        'WHOLESALE PRICE',
        (d) => d.wholesalePrice,
        (d, v) => d.wholesalePrice = v,
      ),
      _taxModeColumn(
        'wholesaleTaxMode',
        'WHOLESALE TAX',
        (d) => d.wholesaleTaxMode,
        (d, v) => d.wholesaleTaxMode = v,
      ),
      _number(
        'minWholesaleQty',
        'MIN WHOLESALE QTY',
        (d) => d.minWholesaleQty,
        (d, v) => d.minWholesaleQty = v,
      ),
    ],
    if (visible.showTaxRate) _taxRateColumn(),
    if (visible.showAdditionalCess)
      _number(
        'additionalCess',
        'ADDL. CESS %',
        (d) => d.additionalCess,
        (d, v) => d.additionalCess = v,
      ),
    _money(
      'onlineStorePrice',
      'ONLINE PRICE',
      (d) => d.onlineStorePrice,
      (d, v) => d.onlineStorePrice = v,
    ),
  ];
}

List<BulkUpdateColumn> _stockColumns(BulkUpdateLookups lookups) {
  if (lookups.itemType != ItemType.product ||
      !lookups.settings.stockMaintenance) {
    return const [];
  }
  return [
    BulkUpdateColumn(
      key: 'openingQuantity',
      label: 'OPENING QTY',
      width: 140,
      filterKind: BulkFilterKind.number,
      filterValue: (d) => d.openingQuantity,
      filterOnLiveValue: true,
      build: (context, d, onChanged) => _BulkTextCell(
        value: d.openingQuantity,
        numeric: true,
        onChanged: (v) {
          d.openingQuantity = v;
          d.markOpeningTouched();
          onChanged();
        },
      ),
    ),
    BulkUpdateColumn(
      key: 'atPrice',
      label: 'AT PRICE',
      width: 130,
      filterKind: BulkFilterKind.number,
      filterValue: (d) => d.atPrice,
      filterOnLiveValue: true,
      build: (context, d, onChanged) => _BulkTextCell(
        value: d.atPrice,
        numeric: true,
        money: true,
        onChanged: (v) {
          d.atPrice = v;
          d.markOpeningTouched();
          onChanged();
        },
      ),
    ),
    BulkUpdateColumn(
      key: 'asOfDate',
      label: 'AS OF DATE',
      width: 140,
      filterKind: BulkFilterKind.date,
      filterValue: (d) => d.asOfDate,
      filterOnLiveValue: true,
      build: _dateCell,
    ),
    BulkUpdateColumn(
      key: 'currentQuantity',
      label: 'CURRENT QTY',
      width: 130,
      filterKind: BulkFilterKind.number,
      filterValue: (d) => d.currentQuantity,
      build: (context, d, onChanged) =>
          Text(d.currentQuantity, style: bulkUpdateFieldTextStyle),
    ),
    _number(
      'minStock',
      'MIN STOCK',
      (d) => d.minStock,
      (d, v) => d.minStock = v,
    ),
    _text('location', 'LOCATION', (d) => d.location, (d, v) {
      d.location = v;
      d.markLocationTouched();
    }, live: true),
    _text(
      'rackCapacity',
      'RACK CAPACITY',
      (d) => d.rackCapacity,
      (d, v) {
        d.rackCapacity = v;
        d.markLocationTouched();
      },
      width: 150,
      numeric: true,
      live: true,
    ),
  ];
}

List<BulkUpdateColumn> _informationColumns(BulkUpdateLookups lookups) {
  final settings = lookups.settings;
  final visible = settings.addItemVisibility;
  final isProduct = lookups.itemType == ItemType.product;

  return [
    if (settings.itemCategory) ...[
      _categoryColumn(lookups),
      _subcategoryColumn(lookups),
    ],
    if (settings.hsnSacCode) _hsnColumn(),
    _text('itemCode', 'ITEM CODE', (d) => d.itemCode, (d, v) => d.itemCode = v),
    if (isProduct && settings.itemUnits) _unitColumn(lookups),
    _brandColumn(lookups),
    _text(
      'shortName',
      'SHORT NAME',
      (d) => d.shortName,
      (d, v) => d.shortName = v,
    ),
    _text(
      'searchKeywords',
      'SEARCH KEYWORDS',
      (d) => d.searchKeywords,
      (d, v) => d.searchKeywords = v,
      width: 220,
    ),
    if (isProduct)
      _text(
        'description',
        'DESCRIPTION',
        (d) => d.description,
        (d, v) => d.description = v,
        width: 260,
      ),
    _text(
      'onlineStoreDescription',
      'ONLINE DESCRIPTION',
      (d) => d.onlineStoreDescription,
      (d, v) => d.onlineStoreDescription = v,
      width: 260,
    ),
    for (final slot in visible.enabledCustomFieldSlots)
      _text(
        'custom$slot',
        settings.vyapar.customFieldAt(slot).label.toUpperCase(),
        (d) => d.customFields[slot],
        (d, v) => d.customFields[slot] = v,
      ),
  ];
}

BulkUpdateColumn _text(
  String key,
  String label,
  String Function(BulkItemRowDraft) read,
  void Function(BulkItemRowDraft, String) write, {
  double width = 160,
  bool numeric = false,
  bool money = false,
  bool live = false,
}) => BulkUpdateColumn(
  key: key,
  label: label,
  width: width,
  filterKind: numeric ? BulkFilterKind.number : BulkFilterKind.text,
  filterValue: read,
  filterOnLiveValue: live,
  build: (context, draft, onChanged) => _BulkTextCell(
    value: read(draft),
    numeric: numeric,
    money: money,
    onChanged: (value) {
      write(draft, value);
      onChanged();
    },
  ),
);

BulkUpdateColumn _number(
  String key,
  String label,
  String Function(BulkItemRowDraft) read,
  void Function(BulkItemRowDraft, String) write,
) => _text(
  key,
  label,
  read,
  write,
  width: label.length > 14 ? 180 : 140,
  numeric: true,
);

BulkUpdateColumn _money(
  String key,
  String label,
  String Function(BulkItemRowDraft) read,
  void Function(BulkItemRowDraft, String) write,
) => _text(
  key,
  label,
  read,
  write,
  width: label.length > 12 ? 170 : 140,
  numeric: true,
  money: true,
);

/// A drop-down column; [read] and [write] use the option value.
BulkUpdateColumn _choice(
  String key,
  String label,
  List<BulkFilterOption> options,
  String Function(BulkItemRowDraft) read,
  void Function(BulkItemRowDraft, String) write, {
  double width = 160,
}) => BulkUpdateColumn(
  key: key,
  label: label,
  width: width,
  filterKind: BulkFilterKind.options,
  filterValue: read,
  filterOptions: (drafts) => options,
  build: (context, draft, onChanged) =>
      _dropdown(read(draft), options, (value) {
        write(draft, value);
        onChanged();
      }),
);

BulkUpdateColumn _taxModeColumn(
  String key,
  String label,
  PriceTaxMode Function(BulkItemRowDraft) read,
  void Function(BulkItemRowDraft, PriceTaxMode) write,
) => _choice(
  key,
  label,
  [
    BulkFilterOption(PriceTaxMode.withoutTax.name, 'Excluded'),
    BulkFilterOption(PriceTaxMode.withTax.name, 'Included'),
  ],
  (draft) => read(draft).name,
  (draft, value) => write(draft, PriceTaxMode.values.byName(value)),
  width: label.length > 10 ? 170 : 150,
);

BulkUpdateColumn _discountKindColumn(
  String key,
  String label,
  PriceDiscountKind Function(BulkItemRowDraft) read,
  void Function(BulkItemRowDraft, PriceDiscountKind) write,
) => _choice(
  key,
  label,
  [
    BulkFilterOption(PriceDiscountKind.percentage.name, '%'),
    BulkFilterOption(PriceDiscountKind.amount.name, '₹'),
  ],
  (draft) => read(draft).name,
  (draft, value) => write(draft, PriceDiscountKind.values.byName(value)),
  width: 170,
);

const _standardTaxRates = ['', '0', '5', '12', '18', '28'];

String _taxRateLabel(String rate) => rate.isEmpty ? 'None' : '$rate%';

BulkUpdateColumn _taxRateColumn() => BulkUpdateColumn(
  key: 'taxRate',
  label: 'TAX RATE',
  width: 140,
  filterKind: BulkFilterKind.options,
  filterValue: (d) => d.taxRate.trim(),
  filterOptions: (drafts) {
    final rates =
        {
          ..._standardTaxRates,
          for (final d in drafts) d.taxRate.trim(),
        }.toList()..sort((a, b) {
          if (a.isEmpty || b.isEmpty) return a.isEmpty ? -1 : 1;
          return (double.tryParse(a) ?? 0).compareTo(double.tryParse(b) ?? 0);
        });
    return [
      for (final rate in rates) BulkFilterOption(rate, _taxRateLabel(rate)),
    ];
  },
  build: (context, draft, onChanged) {
    final selected = draft.taxRate.trim();
    return _dropdown(
      selected,
      [
        // Keeps an existing non-standard rate (e.g. 3 or 0.25) selectable.
        for (final rate in {..._standardTaxRates, selected})
          BulkFilterOption(rate, _taxRateLabel(rate)),
      ],
      (value) {
        draft.taxRate = value;
        onChanged();
      },
    );
  },
);

List<BulkFilterOption> _sortedOptions(Iterable<BulkFilterOption> options) =>
    options.toList()
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));

BulkUpdateColumn _categoryColumn(BulkUpdateLookups lookups) => _choice(
  'category',
  'CATEGORY',
  _sortedOptions(
    {
      uncategorizedCategoryId: const BulkFilterOption(
        uncategorizedCategoryId,
        'Uncategorized',
      ),
      for (final c in lookups.categories)
        if (c.parentId == null) c.id: BulkFilterOption(c.id, c.name),
    }.values,
  ),
  (draft) => draft.categoryId ?? uncategorizedCategoryId,
  (draft, value) {
    draft.categoryId = CategoryMapper.toApiCategoryId(value);
    final keepsSubcategory = lookups.categories.any(
      (c) => c.id == draft.subcategoryId && c.parentId == draft.categoryId,
    );
    if (!keepsSubcategory) draft.subcategoryId = null;
  },
  width: 190,
);

/// Offers only the subcategories of the row's category.
BulkUpdateColumn _subcategoryColumn(BulkUpdateLookups lookups) {
  const none = BulkFilterOption('', 'None');
  final subcategories = lookups.categories.where((c) => c.parentId != null);
  return BulkUpdateColumn(
    key: 'subcategory',
    label: 'SUBCATEGORY',
    width: 180,
    filterKind: BulkFilterKind.options,
    filterValue: (d) => d.subcategoryId ?? '',
    filterOptions: (drafts) => [
      none,
      ..._sortedOptions([
        for (final c in subcategories) BulkFilterOption(c.id, c.name),
      ]),
    ],
    build: (context, draft, onChanged) => _dropdown(
      draft.subcategoryId ?? '',
      [
        none,
        ..._sortedOptions([
          for (final c in subcategories)
            if (c.parentId == draft.categoryId) BulkFilterOption(c.id, c.name),
        ]),
      ],
      (value) {
        draft.subcategoryId = value.isEmpty ? null : value;
        onChanged();
      },
    ),
  );
}

BulkUpdateColumn _brandColumn(BulkUpdateLookups lookups) => _choice(
  'brand',
  'BRAND',
  [
    const BulkFilterOption('', 'None'),
    ..._sortedOptions([
      for (final brand in lookups.brands)
        if (!brand.isUnbranded) BulkFilterOption(brand.id, brand.name),
    ]),
  ],
  (draft) => draft.brandId ?? '',
  (draft, value) => draft.brandId = value.isEmpty ? null : value,
);

BulkUpdateColumn _unitColumn(BulkUpdateLookups lookups) => _choice(
  'unit',
  'UNIT',
  _sortedOptions(
    {
      for (final unit in lookups.units)
        unit.shortName: BulkFilterOption(unit.shortName, unit.shortName),
    }.values,
  ),
  (draft) => draft.unit,
  (draft, value) => draft.unit = value,
  width: 130,
);

BulkUpdateColumn _hsnColumn() => _text(
  'hsnCode',
  'ITEM HSN',
  (d) => d.hsnCode,
  (d, v) => d.hsnCode = v,
  width: 140,
);

Widget _dropdown(
  String value,
  List<BulkFilterOption> options,
  ValueChanged<String> onChanged,
) {
  return DropdownButtonFormField<String>(
    // A changed value (e.g. category clearing subcategory) must show.
    key: ValueKey(value),
    initialValue: value,
    isExpanded: true,
    isDense: true,
    style: bulkUpdateFieldTextStyle,
    decoration: bulkUpdateInputDecoration(),
    items: [
      for (final option in options)
        DropdownMenuItem(
          value: option.value,
          child: Text(option.label, overflow: TextOverflow.ellipsis),
        ),
      // Keep a value that is no longer in the list so it stays valid.
      if (!options.any((option) => option.value == value))
        DropdownMenuItem(
          value: value,
          child: Text(value.isEmpty ? 'None' : 'Unknown'),
        ),
    ],
    onChanged: (next) {
      if (next != null && next != value) onChanged(next);
    },
  );
}

Widget _dateCell(
  BuildContext context,
  BulkItemRowDraft draft,
  VoidCallback onChanged,
) {
  final date = draft.asOfDate ?? DateTime.now();
  final label =
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.year}';
  return InkWell(
    onTap: () async {
      final picked = await showDatePicker(
        context: context,
        initialDate: date,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (picked != null) {
        draft.asOfDate = picked;
        draft.markOpeningTouched();
        onChanged();
      }
    },
    child: InputDecorator(
      decoration: bulkUpdateInputDecoration(),
      child: Text(label, style: bulkUpdateFieldTextStyle),
    ),
  );
}

/// Text cell that also shows values changed by another cell (a discount
/// recalculating the sale price).
class _BulkTextCell extends StatefulWidget {
  const _BulkTextCell({
    required this.value,
    required this.onChanged,
    this.numeric = false,
    this.money = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final bool numeric;
  final bool money;

  @override
  State<_BulkTextCell> createState() => _BulkTextCellState();
}

class _BulkTextCellState extends State<_BulkTextCell> {
  late final _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(_BulkTextCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      style: bulkUpdateFieldTextStyle,
      decoration: bulkUpdateInputDecoration(
        prefixWidget: widget.money
            ? Text(
                '₹',
                style: bulkUpdateFieldTextStyle.copyWith(
                  color: AppColors.textSecondary,
                ),
              )
            : null,
      ),
      keyboardType: widget.numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      inputFormatters: widget.numeric
          ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))]
          : null,
      onChanged: widget.onChanged,
    );
  }
}
