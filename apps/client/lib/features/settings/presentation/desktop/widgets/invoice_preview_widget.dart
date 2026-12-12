import 'dart:async';
import 'dart:ui' as ui;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/business/models/business_profile_model.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_avatar.dart';
import 'package:billing_baba/features/pos/application/pos_sales_list_provider.dart';
import 'package:billing_baba/features/parties/models/party_dto.dart';
import 'package:billing_baba/features/pos/models/pos_sale.dart';
import 'package:billing_baba/features/print/models/print_request.dart';
import 'package:billing_baba/features/print/models/printable_assets.dart';
import 'package:billing_baba/features/print/models/printable_company.dart';
import 'package:billing_baba/features/print/models/printable_document.dart';
import 'package:billing_baba/features/print/models/printable_document_kind.dart';
import 'package:billing_baba/features/print/models/printable_line_item.dart';
import 'package:billing_baba/features/print/models/printable_metadata.dart';
import 'package:billing_baba/features/print/models/printable_party.dart';
import 'package:billing_baba/features/print/models/printable_tax_summary.dart';
import 'package:billing_baba/features/print/models/printable_totals.dart';
import 'package:billing_baba/features/print/templates/a4_commercial_document_template.dart';
import 'package:billing_baba/features/print/templates/a4_modern_document_template.dart';
import 'package:billing_baba/features/print/templates/billing_baba/classic_tax_invoice_template.dart';
import 'package:billing_baba/features/print/templates/billing_baba/photo_quotation_template.dart';
import 'package:billing_baba/features/print/templates/billing_baba/retail_gst_bill_template.dart';
import 'package:billing_baba/features/print/templates/print_template.dart';
import 'package:billing_baba/features/print/templates/print_template_layout.dart';
import 'package:billing_baba/features/sales/models/dto/sales_document_dto.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:billing_baba/features/settings/models/print_settings.dart';
import 'package:billing_baba/features/settings/repositories/print_settings_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

class InvoicePreviewItem {
  const InvoicePreviewItem({
    required this.name,
    required this.qty,
    required this.rate,
    required this.amount,
  });

  final String name;
  final num qty;
  final double rate;
  final double amount;
}

class InvoicePreviewData {
  const InvoicePreviewData({
    required this.businessName,
    required this.address,
    required this.phone,
    required this.gstin,
    required this.logoUrl,
    required this.items,
    required this.subtotal,
    required this.tax,
    required this.total,
    required this.date,
    required this.invoiceNumber,
    required this.customerName,
  });

  final String businessName;
  final String? address;
  final String? phone;
  final String? gstin;
  final String? logoUrl;
  final List<InvoicePreviewItem> items;
  final double subtotal;
  final double tax;
  final double total;
  final DateTime date;
  final String invoiceNumber;
  final String? customerName;

  static InvoicePreviewData dummy() {
    final today = DateTime.now();
    return InvoicePreviewData(
      businessName: 'Demo Business',
      address: '123 Main St, Delhi',
      phone: '+91 98765 43210',
      gstin: '29ABCDE1234F1Z5',
      logoUrl: null,
      items: const [
        InvoicePreviewItem(name: 'Product A', qty: 2, rate: 500, amount: 1000),
        InvoicePreviewItem(name: 'Product B', qty: 1, rate: 250, amount: 250),
      ],
      subtotal: 1250,
      tax: 225,
      total: 1475,
      date: today,
      invoiceNumber: 'INV-0001',
      customerName: 'Walk-in Customer',
    );
  }

  static InvoicePreviewData fromSources({
    BusinessProfileModel? profile,
    PosSale? sale,
  }) {
    if (profile == null && sale == null) return dummy();

    final resolvedSale = sale;
    if (resolvedSale == null) {
      final dummyData = dummy();
      return InvoicePreviewData(
        businessName: profile?.name ?? dummyData.businessName,
        address: profile?.address ?? dummyData.address,
        phone: profile?.phone ?? dummyData.phone,
        gstin: profile?.gstin ?? dummyData.gstin,
        logoUrl: profile?.logoUrl,
        items: dummyData.items,
        subtotal: dummyData.subtotal,
        tax: dummyData.tax,
        total: dummyData.total,
        date: dummyData.date,
        invoiceNumber: dummyData.invoiceNumber,
        customerName: dummyData.customerName,
      );
    }

    return InvoicePreviewData(
      businessName: profile?.name ?? 'My Business',
      address: profile?.address,
      phone: profile?.phone,
      gstin: profile?.gstin,
      logoUrl: profile?.logoUrl,
      items: resolvedSale.items
          .map(
            (item) => InvoicePreviewItem(
              name: item.printableName,
              qty: item.quantity,
              rate:
                  item.unitPrice ??
                  (item.quantity > 0 ? item.lineTotal / item.quantity : 0),
              amount: item.lineTotal,
            ),
          )
          .toList(),
      subtotal: resolvedSale.totalAmount,
      tax: resolvedSale.taxAmount,
      total: resolvedSale.finalAmount,
      date: resolvedSale.completedAt,
      invoiceNumber: resolvedSale.docNumber,
      customerName: resolvedSale.displayName,
    );
  }
}

/// Every other template is previewed with the real PDF template; the
/// standard layout keeps the quick on-screen preview below.
bool previewUsesTemplatePdf(
  PrintSettings settings,
  InvoiceTemplateChoice template,
) =>
    settings.printerType == PrinterType.regular &&
    template.id != InvoiceTemplateId.standard;

/// A sample tax invoice built from the preview data (business, last sale or
/// demo lines) for rendering the A4 templates.
PrintableDocument previewDocumentFor(
  InvoicePreviewData data, {
  BusinessProfileModel? profile,

  /// Shows [InvoicePreviewData.customerName] under "Bill To".
  bool includeParty = false,
}) {
  String money(num v) => v.toStringAsFixed(2);
  final rate = data.subtotal > 0 ? data.tax / data.subtotal * 100 : 0;
  final gstin = data.gstin?.trim() ?? '';
  return PrintableDocument(
    kind: PrintableDocumentKind.saleInvoice,
    request: const PrintRequest.saleInvoice('preview'),
    company: PrintableCompany(
      profile:
          profile ??
          BusinessProfileModel(
            id: 'preview',
            name: data.businessName,
            address: data.address,
            phone: data.phone,
            gstin: data.gstin,
          ),
    ),
    party: includeParty && (data.customerName?.trim().isNotEmpty ?? false)
        ? PrintableParty(
            dto: PartyDto(
              id: 'preview-party',
              name: data.customerName!.trim(),
              partyType: 'customer',
              pricingTier: 'tier_1',
              creditLimit: '0',
              openingBalance: '0',
              balance: '0',
              isActive: true,
              createdAt: data.date.toIso8601String(),
              updatedAt: data.date.toIso8601String(),
            ),
          )
        : null,
    lines: [
      for (final (i, item) in data.items.indexed)
        PrintableLineItem(
          line: SalesDocumentLineDto(
            id: 'preview-$i',
            // The item id doubles as the printed name (no item record here).
            itemId: item.name,
            quantity: '${item.qty}',
            unit: 'pcs',
            unitPrice: money(item.rate),
            discountAmount: '0',
            taxType: rate > 0 ? 'gst' : 'none',
            taxRate: rate.round().toString(),
            cgstAmount: money(item.amount * rate / 200),
            sgstAmount: money(item.amount * rate / 200),
            igstAmount: '0',
            lineTotal: money(item.amount),
            sortOrder: i,
          ),
        ),
    ],
    metadata: PrintableMetadata(
      documentNumber: data.invoiceNumber,
      documentSeries: null,
      documentDate: data.date.toIso8601String(),
      status: 'finalized',
      isGstFormal: gstin.isNotEmpty,
    ),
    totals: PrintableTotals(
      subtotal: money(data.subtotal),
      discountTotal: '0',
      taxAmount: money(data.tax),
      totalAmount: money(data.total),
      paidAmount: '0',
      balanceDue: money(data.total),
    ),
    taxSummary: PrintableTaxSummary.zero,
    assets: const PrintableAssets(),
  );
}

class InvoicePreviewWidget extends ConsumerWidget {
  const InvoicePreviewWidget({
    required this.settings,
    this.template = const InvoiceTemplateChoice(),
    this.data,
    super.key,
  });

  final PrintSettings settings;
  final InvoiceTemplateChoice template;

  /// The bill to draw. When null the preview uses the latest POS sale (or a
  /// sample), which is what the print settings screen wants.
  final InvoicePreviewData? data;

  static const _mmToLogicalPx = 3.78;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentBusinessProvider);
    final salesAsync = ref.watch(posSalesListProvider);
    final sale = salesAsync.asData?.value.isNotEmpty == true
        ? salesAsync.asData!.value.first
        : null;
    final data =
        this.data ??
        InvoicePreviewData.fromSources(profile: profile, sale: sale);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: listPanelCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              'Live Preview',
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
                letterSpacing: 0.3,
              ),
            ),
          ),
          const Divider(
            height: 1,
            thickness: 1,
            color: listPanelCardBorder,
          ),
          Expanded(
            child: ColoredBox(
              color: AppColors.background,
              child: Center(
                child: previewUsesTemplatePdf(settings, template)
                    ? _TemplatePdfPreview(
                        document: previewDocumentFor(
                          data,
                          profile: profile,
                          includeParty: this.data != null,
                        ),
                        settings: settings,
                        template: template,
                      )
                    : _scaledToPanel(
                        settings.printerType == PrinterType.thermal
                            ? _ThermalPreview(settings: settings, data: data)
                            : _RegularPreview(settings: settings, data: data),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Embedded previews (caller supplies [data]) fill the whole panel instead of
  /// sitting at their natural, small size.
  Widget _scaledToPanel(Widget preview) {
    if (this.data == null) return preview;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: SizedBox.expand(
        child: FittedBox(alignment: Alignment.topCenter, child: preview),
      ),
    );
  }
}

/// Renders the real A4 template PDF and shows its pages fitted into the
/// preview panel, centred like the standard preview.
///
/// The pages are rasterised at a fixed, high resolution and scaled down on
/// screen, so the text stays sharp at any panel size (printing's PdfPreview
/// derives its dpi from a max page width, which is ~40 dpi for landscape A4).
class _TemplatePdfPreview extends StatefulWidget {
  const _TemplatePdfPreview({
    required this.document,
    required this.settings,
    required this.template,
  });

  final PrintableDocument document;
  final PrintSettings settings;
  final InvoiceTemplateChoice template;

  @override
  State<_TemplatePdfPreview> createState() => _TemplatePdfPreviewState();
}

class _TemplatePdfPreviewState extends State<_TemplatePdfPreview> {
  /// About 2.5k px across a landscape A4 page: sharp on high-DPI screens.
  static const _rasterDpi = 220.0;
  static const double _pagePadding = AppSpacing.md;

  List<ui.Image> _pages = const [];
  String? _renderedSignature;
  int _generation = 0;
  Object? _error;

  String get _signature =>
      '${widget.template.id.name}-${widget.template.accentHex}-'
      '${PrintSettingsRepository.cloudJsonOf(widget.settings)}-'
      '${widget.document.metadata.documentNumber}-'
      '${widget.document.totals.totalAmount}-'
      '${widget.document.party?.dto.name}-'
      '${[for (final l in widget.document.lines) '${l.line.itemId}/${l.line.quantity}/${l.line.unitPrice}']}-'
      '${widget.document.company.profile.name}';

  @override
  void initState() {
    super.initState();
    unawaited(_render());
  }

  @override
  void didUpdateWidget(covariant _TemplatePdfPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_signature != _renderedSignature) unawaited(_render());
  }

  Future<void> _render() async {
    final generation = ++_generation;
    final signature = _signature;
    _renderedSignature = signature;
    try {
      final layout = PrintTemplateLayout.fromSettings(widget.settings);
      final PrintTemplate pdfTemplate = switch (widget.template.id) {
        InvoiceTemplateId.modern => A4ModernDocumentTemplate(
          accentHex: widget.template.accentHex,
          layout: layout,
          previewContrast: true,
        ),
        InvoiceTemplateId.classicTax => ClassicTaxInvoiceTemplate(
          layout: layout,
        ),
        InvoiceTemplateId.photoQuotation => PhotoQuotationTemplate(
          layout: layout,
        ),
        InvoiceTemplateId.retailGst => RetailGstBillTemplate(
          showUpiQr: widget.settings.printBankDetails,
          layout: layout,
        ),
        InvoiceTemplateId.standard || InvoiceTemplateId.commercial =>
          A4CommercialDocumentTemplate(layout: layout),
      };
      final bytes = await pdfTemplate.render(widget.document);
      final images = <ui.Image>[];
      await for (final page in Printing.raster(bytes, dpi: _rasterDpi)) {
        images.add(await page.toImage());
      }
      if (!mounted || generation != _generation) {
        for (final image in images) {
          image.dispose();
        }
        return;
      }
      final previous = _pages;
      setState(() {
        _pages = images;
        _error = null;
      });
      for (final image in previous) {
        image.dispose();
      }
    } on Object catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = e);
    }
  }

  @override
  void dispose() {
    _generation++;
    for (final image in _pages) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_pages.isEmpty) {
      return _error != null
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                'Could not render the preview.',
                style: AppTypography.inter(
                  fontSize: AppTypography.bodySmallSize,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          : const CircularProgressIndicator();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth - _pagePadding * 2;
        final availableHeight = constraints.maxHeight - _pagePadding * 2;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.all(_pagePadding),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, image) in _pages.indexed) ...[
                    if (i > 0) const SizedBox(height: _pagePadding),
                    _fittedPage(image, availableWidth, availableHeight),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// One page, scaled to fit wholly inside the panel (like BoxFit.contain).
  Widget _fittedPage(ui.Image image, double maxWidth, double maxHeight) {
    final aspect = image.width / image.height;
    var width = maxWidth;
    var height = width / aspect;
    if (height > maxHeight) {
      height = maxHeight;
      width = height * aspect;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: RawImage(
        image: image,
        width: width,
        height: height,
        fit: BoxFit.fill,
      ),
    );
  }
}

class _ThermalPreview extends StatelessWidget {
  const _ThermalPreview({required this.settings, required this.data});

  final PrintSettings settings;
  final InvoicePreviewData data;

  double get _widthMm => switch (settings.thermalPageSize) {
    ThermalPageSize.twoInch => 62,
    ThermalPageSize.threeInch => 80,
    ThermalPageSize.fourInch => 92,
  };

  double get _baseFontSize {
    final scale = switch (settings.thermalPageSize) {
      ThermalPageSize.twoInch => 0.9,
      ThermalPageSize.threeInch => 1.0,
      ThermalPageSize.fourInch => 1.12,
    };
    return 9.5 * scale;
  }

  TextStyle _style({
    double scale = 1,
    bool emphasized = false,
  }) {
    final bold = settings.useTextStylingBold && emphasized;
    return AppTypography.inter(
      fontSize: _baseFontSize * scale,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      color: AppColors.textPrimary,
      height: 1.25,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(
      locale: 'en_IN',
      symbol: 'Rs ',
      decimalDigits: 2,
    );
    final dateFormat = DateFormat('dd MMM yyyy, hh:mm a');
    final width = _widthMm * InvoicePreviewWidget._mmToLogicalPx;

    final content = Container(
      width: width,
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (settings.printCompanyLogo)
            Center(
              child: BusinessAvatar(
                name: data.businessName,
                seed: data.businessName,
                diameter: 28,
                fontSize: 14,
                logoUrl: data.logoUrl,
              ),
            ),
          if (settings.printCompanyName) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              data.businessName,
              style: _style(scale: 1.15, emphasized: true),
              textAlign: TextAlign.center,
            ),
          ],
          if (settings.printAddress &&
              data.address != null &&
              data.address!.isNotEmpty)
            Text(
              data.address!,
              style: _style(),
              textAlign: TextAlign.center,
            ),
          if (settings.printGstin &&
              data.gstin != null &&
              data.gstin!.isNotEmpty)
            Text(
              'GSTIN: ${data.gstin}',
              style: _style(),
              textAlign: TextAlign.center,
            ),
          if (settings.printPhone &&
              data.phone != null &&
              data.phone!.isNotEmpty)
            Text(
              'Phone: ${data.phone!}',
              style: _style(),
              textAlign: TextAlign.center,
            ),
          const Divider(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'No: ${data.invoiceNumber}',
                  style: _style(emphasized: true),
                ),
              ),
              Text(
                dateFormat.format(data.date),
                style: _style(scale: 0.95),
                textAlign: TextAlign.right,
              ),
            ],
          ),
          if (data.customerName != null && data.customerName!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text('BILL TO:', style: _style(emphasized: true)),
            const SizedBox(height: AppSpacing.xs),
            Text(data.customerName!, style: _style()),
          ],
          const Divider(height: AppSpacing.md),
          _ThermalItemsTable(
            items: data.items,
            currency: currency,
            style: _style(),
            headerStyle: _style(emphasized: true),
          ),
          const Divider(height: AppSpacing.sm),
          _TotalLine(
            label: 'Sub Total',
            value: currency.format(data.subtotal),
            style: _style(),
          ),
          _TotalLine(
            label: 'Tax',
            value: currency.format(data.tax),
            style: _style(),
          ),
          const Divider(height: AppSpacing.sm),
          _TotalLine(
            label: 'Total Amount',
            value: currency.format(data.total),
            style: _style(emphasized: true),
          ),
          if (settings.printBankDetails) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Bank: Sample Account\nIFSC: SAMPLE0001',
              style: _style(scale: 0.9),
            ),
          ],
          if (settings.printTermsAndConditions &&
              settings.termsAndConditions.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              settings.termsAndConditions.trim(),
              style: _style(scale: 0.9),
              textAlign: TextAlign.center,
            ),
          ],
          for (var i = 0; i < settings.extraLinesAtEnd; i++)
            const SizedBox(height: AppSpacing.md),
        ],
      ),
    );

    return FittedBox(
      child: content,
    );
  }
}

class _RegularPreview extends StatelessWidget {
  const _RegularPreview({required this.settings, required this.data});

  final PrintSettings settings;
  final InvoicePreviewData data;

  static const _sqrt2 = 1.41421356237;

  double _invoiceFontSize() => switch (settings.invoiceTextSize) {
    PrintTextSize.small => 8,
    PrintTextSize.medium => 10,
    PrintTextSize.large => 12,
  };

  double _companyFontSize() => switch (settings.companyTextSize) {
    PrintTextSize.small => 8,
    PrintTextSize.medium => 10,
    PrintTextSize.large => 12,
  };

  TextStyle _body({bool emphasized = false}) {
    return AppTypography.inter(
      fontSize: _invoiceFontSize(),
      fontWeight: emphasized ? FontWeight.w700 : FontWeight.w400,
      color: AppColors.textPrimary,
      height: 1.3,
    );
  }

  TextStyle _company({bool emphasized = false}) {
    return AppTypography.inter(
      fontSize: _companyFontSize(),
      fontWeight: emphasized ? FontWeight.w700 : FontWeight.w400,
      color: AppColors.textPrimary,
      height: 1.3,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    );
    final dateFormat = DateFormat('dd MMM yyyy');
    final isLandscape = settings.orientation == RegularOrientation.landscape;
    final aspectRatio = isLandscape ? _sqrt2 : 1 / _sqrt2;

    final page = AspectRatio(
      aspectRatio: aspectRatio,
      child: Container(
        color: AppColors.surface,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: constraints.maxWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (settings.printCompanyLogo)
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: AppColors.primary.withValues(
                                    alpha: 0.12,
                                  ),
                                  child: Text(
                                    data.businessName.isNotEmpty
                                        ? data.businessName[0].toUpperCase()
                                        : 'B',
                                    style: _company(emphasized: true),
                                  ),
                                ),
                              if (settings.printCompanyName) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  data.businessName,
                                  style: _company(emphasized: true),
                                ),
                              ],
                              if (settings.printAddress &&
                                  data.address != null &&
                                  data.address!.isNotEmpty)
                                Text(data.address!, style: _company()),
                              if (settings.printPhone &&
                                  data.phone != null &&
                                  data.phone!.isNotEmpty)
                                Text(
                                  'Phone: ${data.phone}',
                                  style: _company(),
                                ),
                              if (settings.printGstin &&
                                  data.gstin != null &&
                                  data.gstin!.isNotEmpty)
                                Text(
                                  'GSTIN: ${data.gstin}',
                                  style: _company(),
                                ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'TAX INVOICE',
                              style: _company(emphasized: true),
                            ),
                            Text(
                              'No: ${data.invoiceNumber}',
                              style: _body(),
                            ),
                            Text(
                              'Date: ${dateFormat.format(data.date)}',
                              style: _body(),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text('Bill To', style: _body(emphasized: true)),
                    Text(
                      data.customerName ?? 'Walk-in Customer',
                      style: _body(emphasized: true),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _RegularItemsTable(
                      items: data.items,
                      currency: currency,
                      style: _body(),
                      headerStyle: _body(emphasized: true),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: 160,
                        child: Column(
                          children: [
                            _TotalLine(
                              label: 'Subtotal',
                              value: currency.format(data.subtotal),
                              style: _body(),
                            ),
                            _TotalLine(
                              label: 'Tax',
                              value: currency.format(data.tax),
                              style: _body(),
                            ),
                            _TotalLine(
                              label: 'Grand Total',
                              value: currency.format(data.total),
                              style: _body(emphasized: true),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (settings.printBankDetails) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Bank: Sample Account | IFSC: SAMPLE0001',
                        style: _body(),
                      ),
                    ],
                    if (settings.printTermsAndConditions &&
                        settings.termsAndConditions.trim().isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        settings.termsAndConditions.trim(),
                        style: _body(),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );

    return FittedBox(
      child: SizedBox(
        width: isLandscape ? 360 : 260,
        child: page,
      ),
    );
  }
}

class _ThermalItemsTable extends StatelessWidget {
  const _ThermalItemsTable({
    required this.items,
    required this.currency,
    required this.style,
    required this.headerStyle,
  });

  final List<InvoicePreviewItem> items;
  final NumberFormat currency;
  final TextStyle style;
  final TextStyle headerStyle;

  @override
  Widget build(BuildContext context) {
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(3),
        1: IntrinsicColumnWidth(),
        2: IntrinsicColumnWidth(),
        3: IntrinsicColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            Text('Item', style: headerStyle),
            Text('Qty', style: headerStyle, textAlign: TextAlign.center),
            Text('Rate', style: headerStyle, textAlign: TextAlign.right),
            Text('Total', style: headerStyle, textAlign: TextAlign.right),
          ],
        ),
        for (final item in items)
          TableRow(
            children: [
              Text(item.name, style: style, maxLines: 2),
              Text('${item.qty}', style: style, textAlign: TextAlign.center),
              Text(
                currency.format(item.rate),
                style: style,
                textAlign: TextAlign.right,
              ),
              Text(
                currency.format(item.amount),
                style: style,
                textAlign: TextAlign.right,
              ),
            ],
          ),
      ],
    );
  }
}

class _RegularItemsTable extends StatelessWidget {
  const _RegularItemsTable({
    required this.items,
    required this.currency,
    required this.style,
    required this.headerStyle,
  });

  final List<InvoicePreviewItem> items;
  final NumberFormat currency;
  final TextStyle style;
  final TextStyle headerStyle;

  @override
  Widget build(BuildContext context) {
    return Table(
      border: TableBorder.all(
        color: AppColors.textSecondary.withValues(alpha: 0.25),
      ),
      columnWidths: const {
        0: FlexColumnWidth(3),
        1: FlexColumnWidth(),
        2: FlexColumnWidth(),
        3: FlexColumnWidth(),
      },
      children: [
        TableRow(
          decoration: const BoxDecoration(
            color: AppColors.background,
          ),
          children: [
            Text('Description', style: headerStyle),
            Text('Qty', style: headerStyle, textAlign: TextAlign.center),
            Text('Rate', style: headerStyle, textAlign: TextAlign.right),
            Text('Amount', style: headerStyle, textAlign: TextAlign.right),
          ],
        ),
        for (final item in items)
          TableRow(
            children: [
              Text(item.name, style: style, maxLines: 2),
              Text('${item.qty}', style: style, textAlign: TextAlign.center),
              Text(
                currency.format(item.rate),
                style: style,
                textAlign: TextAlign.right,
              ),
              Text(
                currency.format(item.amount),
                style: style,
                textAlign: TextAlign.right,
              ),
            ],
          ),
      ],
    );
  }
}

class _TotalLine extends StatelessWidget {
  const _TotalLine({
    required this.label,
    required this.value,
    required this.style,
  });

  final String label;
  final String value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style, textAlign: TextAlign.right),
        ],
      ),
    );
  }
}
