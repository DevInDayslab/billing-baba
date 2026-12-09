import 'package:billing_baba/features/inventory/models/add_item_form_model.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_field.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_theme.dart';
import 'package:billing_baba/features/inventory/presentation/shared/price_amount_in_words_hint.dart';
import 'package:billing_baba/features/pricing/models/price_tier.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:flutter/material.dart';

/// Mobile tier price rows shown when wholesale pricing is enabled.
class MobileTierPricingSection extends StatelessWidget {
  const MobileTierPricingSection({
    required this.tierPrices,
    required this.apiTierLabels,
    required this.priceControllerFor,
    required this.onUpdateTierPrice,
    this.taxMode,
    super.key,
  });

  /// Tier prices follow the item's sale price tax mode.
  final PriceTaxMode? taxMode;

  final List<ItemTierPriceRow> tierPrices;
  final Map<String, String> apiTierLabels;
  final TextEditingController Function(String id, String initial)
  priceControllerFor;
  final void Function(String id, {String? tierKey, double? price})
  onUpdateTierPrice;

  @override
  Widget build(BuildContext context) {
    final rowsByTier = {
      for (final row in tierPrices) row.tierKey: row,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MobileAddItemTheme.sectionBandDivider(),
        MobileAddItemTheme.sectionHeader('Tier Pricing'),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            MobileAddItemTheme.horizontalPadding,
            0,
            MobileAddItemTheme.horizontalPadding,
            16,
          ),
          child: Column(
            children: [
              for (final tierKey in PriceTier.all) ...[
                if (rowsByTier[tierKey] case final row?) ...[
                  MobileAddItemField(
                    controller: priceControllerFor(
                      row.id,
                      _initialPrice(row),
                    ),
                    label: _withTax(
                      PriceTier.labelFor(tierKey, apiTierLabels: apiTierLabels),
                    ),
                    hint: _withTax(
                      PriceTier.labelFor(tierKey, apiTierLabels: apiTierLabels),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: const [indianItemPriceInputFormatter],
                    onChanged: (value) => onUpdateTierPrice(
                      row.id,
                      price: parseIndianItemPriceInput(value),
                    ),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: priceControllerFor(
                      row.id,
                      _initialPrice(row),
                    ),
                    builder: (context, value, _) => Align(
                      alignment: Alignment.centerLeft,
                      child: PriceAmountInWordsHint(
                        amount: parseIndianItemPriceInput(value.text),
                        enabled: true,
                      ),
                    ),
                  ),
                  if (tierKey != PriceTier.all.last)
                    const SizedBox(height: MobileAddItemTheme.fieldSpacing),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _withTax(String label) =>
      taxMode == null ? label : taxMode!.appendTo(label);

  String _initialPrice(ItemTierPriceRow? row) {
    if (row == null) return '';
    return formatIndianItemPriceField(row.price);
  }
}
