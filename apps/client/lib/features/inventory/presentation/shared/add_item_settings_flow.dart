import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/item_settings_info_catalog.dart';
import 'package:billing_baba/features/inventory/models/item_vyapar_settings.dart';
import 'package:billing_baba/features/inventory/utils/item_vyapar_label_codec.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_additional_fields_section.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_desktop_dialogs.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_field_label_decoration.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_rows.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/item_settings/item_settings_vyapar_form_widgets.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/item_settings/item_settings_mobile_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum AddItemSettingsLayout { desktop, mobile }

const _subpageTransitionDuration = Duration(milliseconds: 180);
const _subpageReverseTransitionDuration = Duration(milliseconds: 160);

/// Fast in-panel route — avoids full [MaterialPageRoute] slide over heavy backdrops.
PageRoute<void> _addItemSettingsSubpageRoute({
  required RouteSettings settings,
  required Widget child,
}) {
  return PageRouteBuilder<void>(
    settings: settings,
    opaque: true,
    maintainState: true,
    transitionDuration: _subpageTransitionDuration,
    reverseTransitionDuration: _subpageReverseTransitionDuration,
    pageBuilder: (context, animation, secondaryAnimation) {
      return RepaintBoundary(child: child);
    },
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.08, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

PageRoute<void> _addItemSettingsRootRoute({
  required RouteSettings settings,
  required Widget child,
}) {
  return PageRouteBuilder<void>(
    settings: settings,
    opaque: true,
    maintainState: true,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => RepaintBoundary(child: child),
  );
}

/// Builds subpage content after the route transition starts (keeps push smooth).
class _DeferredSubpageBody extends StatefulWidget {
  const _DeferredSubpageBody({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_DeferredSubpageBody> createState() => _DeferredSubpageBodyState();
}

class _DeferredSubpageBodyState extends State<_DeferredSubpageBody> {
  var _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const ColoredBox(color: AppColors.surface);
    }
    return widget.builder(context);
  }
}

/// Item settings shown from Add Item (main toggles + nested additional/custom fields).
class AddItemSettingsFlow extends ConsumerStatefulWidget {
  const AddItemSettingsFlow({
    required this.layout,
    required this.onClose,
    this.onMoreSettings,
    super.key,
  });

  final AddItemSettingsLayout layout;
  final VoidCallback onClose;
  final VoidCallback? onMoreSettings;

  @override
  ConsumerState<AddItemSettingsFlow> createState() =>
      _AddItemSettingsFlowState();
}

class _AddItemSettingsFlowState extends ConsumerState<AddItemSettingsFlow> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  Future<void> _patch(ItemSettingsUpdater update) async {
    try {
      await ref.read(itemSettingsProvider.notifier).patch(update, silent: true);
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save settings: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Navigator stays mounted across settings patches; each page watches settings.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RepaintBoundary(
            child: Navigator(
              key: _navigatorKey,
              initialRoute: '/',
              onGenerateRoute: (routeSettings) {
                switch (routeSettings.name) {
                  case '/additional':
                    return _addItemSettingsSubpageRoute(
                      settings: routeSettings,
                      child: _DeferredSubpageBody(
                        builder: (context) => _AdditionalFieldsPage(
                          layout: widget.layout,
                          onPatch: _patch,
                          onBack: () => _navigatorKey.currentState!.pop(),
                        ),
                      ),
                    );
                  case '/custom':
                    return _addItemSettingsSubpageRoute(
                      settings: routeSettings,
                      child: _DeferredSubpageBody(
                        builder: (context) => _CustomFieldsPage(
                          layout: widget.layout,
                          onPatch: _patch,
                          onBack: () => _navigatorKey.currentState!.pop(),
                        ),
                      ),
                    );
                  case '/':
                  default:
                    return _addItemSettingsRootRoute(
                      settings: routeSettings,
                      child: _MainSettingsPage(
                        layout: widget.layout,
                        onPatch: _patch,
                        onClose: widget.onClose,
                        onOpenAdditional: () =>
                            _navigatorKey.currentState!.pushNamed('/additional'),
                        onOpenCustom: () =>
                            _navigatorKey.currentState!.pushNamed('/custom'),
                      ),
                    );
                }
              },
            ),
          ),
        ),
        if (widget.onMoreSettings != null)
          _MoreSettingsFooter(
            layout: widget.layout,
            onTap: widget.onMoreSettings!,
          ),
      ],
    );
  }
}

class _MainSettingsPage extends ConsumerWidget {
  const _MainSettingsPage({
    required this.layout,
    required this.onPatch,
    required this.onClose,
    required this.onOpenAdditional,
    required this.onOpenCustom,
  });

  final AddItemSettingsLayout layout;
  final Future<void> Function(ItemSettingsUpdater) onPatch;
  final VoidCallback onClose;
  final VoidCallback onOpenAdditional;
  final VoidCallback onOpenCustom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(itemSettingsProvider).value;
    if (settings == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MainFlowHeader(layout: layout, onClose: onClose),
        Expanded(
          child: SingleChildScrollView(
            clipBehavior: Clip.none,
            padding: EdgeInsets.symmetric(
              horizontal: layout == AddItemSettingsLayout.mobile
                  ? 0
                  : AppSpacing.lg,
            ),
            child: layout == AddItemSettingsLayout.mobile
                ? _MobileMainBody(
                    settings: settings,
                    onPatch: onPatch,
                    onOpenAdditional: onOpenAdditional,
                    onOpenCustom: onOpenCustom,
                  )
                : _DesktopMainBody(
                    settings: settings,
                    onPatch: onPatch,
                    onOpenAdditional: onOpenAdditional,
                    onOpenCustom: onOpenCustom,
                  ),
          ),
        ),
      ],
    );
  }
}

class _MainFlowHeader extends StatelessWidget {
  const _MainFlowHeader({
    required this.layout,
    required this.onClose,
  });

  final AddItemSettingsLayout layout;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Item Settings',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(LucideIcons.x),
            color: AppColors.textSecondary,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _DesktopMainBody extends StatelessWidget {
  const _DesktopMainBody({
    required this.settings,
    required this.onPatch,
    required this.onOpenAdditional,
    required this.onOpenCustom,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;
  final VoidCallback onOpenAdditional;
  final VoidCallback onOpenCustom;

  @override
  Widget build(BuildContext context) {
    final descriptionLabel = settings.resolvedDescriptionFieldLabel;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ItemSettingsNavRow(
          label: 'Additional Item Fields',
          onTap: onOpenAdditional,
        ),
        const ItemSettingsDivider(),
        ItemSettingsNavRow(
          label: 'Item Custom Fields',
          infoTooltip: 'Create custom fields for items.',
          onTap: onOpenCustom,
        ),
        const ItemSettingsDivider(),
        ItemSettingsCheckboxRow(
          label: 'Wholesale Price',
          value: settings.wholesalePrice,
          onChanged: (value) =>
              onPatch((s) => s.copyWith(wholesalePrice: value ?? false)),
        ),
        const ItemSettingsDivider(),
        ItemSettingsToggleRow(
          label: 'Amount in words on pricing',
          infoTooltip:
              'Show each price in words below MRP, sale, wholesale, and purchase fields when adding items.',
          value: settings.showPriceAmountInWords,
          onChanged: (value) =>
              onPatch((s) => s.copyWith(showPriceAmountInWords: value)),
        ),
        const ItemSettingsDivider(),
        ItemSettingsCheckboxRow(
          label: 'Barcode Scan',
          value: settings.barcodeScanningEnabled,
          onChanged: (value) => onPatch(
            (s) => s.copyWith(barcodeScanningEnabled: value ?? false),
          ),
        ),
        if (settings.barcodeScanningEnabled) ...[
          const SizedBox(height: AppSpacing.sm),
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.sm),
            child: _BarcodeScannerOptions(
              layout: AddItemSettingsLayout.desktop,
              settings: settings,
              onPatch: onPatch,
            ),
          ),
        ],
        const ItemSettingsDivider(),
        ItemSettingsCheckboxRow(
          label: 'Item Category',
          value: settings.itemCategory,
          onChanged: (value) =>
              onPatch((s) => s.copyWith(itemCategory: value ?? false)),
        ),
        const ItemSettingsDivider(),
        ItemSettingsVyaparCheckboxRow(
          label: descriptionLabel,
          value: settings.descriptionEnabled,
          infoKey: ItemSettingsInfoKey.description,
          trailing: settings.descriptionEnabled
              ? ItemSettingsVyaparLink(
                  label: 'Change Text',
                  onTap: () async {
                    final label = await showEditItemFieldLabelDialog(
                      context: context,
                      title: 'Edit Text',
                      initialValue: settings.vyapar.descriptionFieldLabel,
                    );
                    if (label == null || label.isEmpty) return;
                    await onPatch(
                      (s) => s.copyWithVyapar(
                        (vy) => vy.copyWith(descriptionFieldLabel: label),
                      ),
                    );
                  },
                )
              : null,
          onChanged: (value) => onPatch(
            (s) => s.copyWith(descriptionEnabled: value ?? false),
          ),
        ),
        if (settings.descriptionEnabled) ...[
          const SizedBox(height: AppSpacing.sm),
          _DefaultDescriptionField(
            layout: AddItemSettingsLayout.desktop,
            initialText: settings.descriptionText,
            onChanged: (text) => onPatch((s) => s.copyWith(descriptionText: text)),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }
}

class _MobileMainBody extends StatelessWidget {
  const _MobileMainBody({
    required this.settings,
    required this.onPatch,
    required this.onOpenAdditional,
    required this.onOpenCustom,
  });

  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;
  final VoidCallback onOpenAdditional;
  final VoidCallback onOpenCustom;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ItemSettingsMobileNavTile(
          label: 'Additional Item Fields',
          onTap: onOpenAdditional,
        ),
        const ItemSettingsMobileDivider(),
        ItemSettingsMobileNavTile(
          label: 'Item Custom Fields',
          infoTooltip: 'Create custom fields for items.',
          onTap: onOpenCustom,
        ),
        const ItemSettingsMobileDivider(),
        ItemSettingsMobileCheckboxTile(
          label: 'Wholesale Price',
          infoTooltip: 'Track wholesale pricing tiers on items.',
          value: settings.wholesalePrice,
          onChanged: (value) =>
              onPatch((s) => s.copyWith(wholesalePrice: value ?? false)),
        ),
        const ItemSettingsMobileDivider(),
        ItemSettingsMobileSwitchTile(
          label: 'Amount in words on pricing',
          infoTooltip:
              'Show each price in words below MRP, sale, wholesale, and purchase fields when adding items.',
          value: settings.showPriceAmountInWords,
          onChanged: (value) =>
              onPatch((s) => s.copyWith(showPriceAmountInWords: value)),
        ),
        const ItemSettingsMobileDivider(),
        ItemSettingsMobileCheckboxTile(
          label: 'Barcode Scan',
          infoTooltip:
              'Allow barcode scanning when adding or selling items.',
          value: settings.barcodeScanningEnabled,
          onChanged: (value) => onPatch(
            (s) => s.copyWith(barcodeScanningEnabled: value ?? false),
          ),
          child: _BarcodeScannerOptions(
            layout: AddItemSettingsLayout.mobile,
            settings: settings,
            onPatch: onPatch,
          ),
        ),
        const ItemSettingsMobileDivider(),
        ItemSettingsMobileCheckboxTile(
          label: 'Item Category',
          infoTooltip: 'Organize items into categories.',
          value: settings.itemCategory,
          onChanged: (value) =>
              onPatch((s) => s.copyWith(itemCategory: value ?? false)),
        ),
        const ItemSettingsMobileDivider(),
        ItemSettingsMobileCheckboxTile(
          label: settings.resolvedDescriptionFieldLabel,
          infoTooltip: 'Show description field when creating items.',
          value: settings.descriptionEnabled,
          onChanged: (value) => onPatch(
            (s) => s.copyWith(descriptionEnabled: value ?? false),
          ),
          child: ItemSettingsMobileDescriptionFooter(
            descriptionText: settings.descriptionText,
            onEdit: () => _editDescriptionMobile(context, settings, onPatch),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }

  Future<void> _editDescriptionMobile(
    BuildContext context,
    ItemSettings settings,
    Future<void> Function(ItemSettingsUpdater) onPatch,
  ) async {
    final controller = TextEditingController(text: settings.descriptionText);
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (editContext) {
        return Padding(
          padding: EdgeInsets.only(
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            top: AppSpacing.lg,
            bottom: MediaQuery.viewInsetsOf(editContext).bottom + AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Default Description',
                style: Theme.of(editContext).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: controller,
                maxLines: 4,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Description',
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: AppRadius.mdBorder,
                    borderSide: const BorderSide(color: Color(0xFFE8EAED)),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () =>
                    Navigator.of(editContext).pop(controller.text.trim()),
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );
    controller.dispose();
    if (result == null) return;
    await onPatch((s) => s.copyWith(descriptionText: result));
  }
}

class _BarcodeScannerOptions extends StatelessWidget {
  const _BarcodeScannerOptions({
    required this.layout,
    required this.settings,
    required this.onPatch,
  });

  final AddItemSettingsLayout layout;
  final ItemSettings settings;
  final Future<void> Function(ItemSettingsUpdater) onPatch;

  @override
  Widget build(BuildContext context) {
    if (layout == AddItemSettingsLayout.mobile) {
      return ItemSettingsMobileRadioGroup<BarcodeScannerType>(
        value: settings.barcodeScannerType,
        options: BarcodeScannerType.values,
        labelBuilder: (type) => type.label,
        onChanged: (type) => onPatch((s) => s.copyWith(barcodeScannerType: type)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final type in BarcodeScannerType.values) ...[
          RadioListTile<BarcodeScannerType>(
            value: type,
            groupValue: settings.barcodeScannerType,
            onChanged: (value) {
              if (value == null) return;
              unawaited(onPatch((s) => s.copyWith(barcodeScannerType: value)));
            },
            title: Text(type.label),
            dense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ],
      ],
    );
  }
}

class _DefaultDescriptionField extends StatefulWidget {
  const _DefaultDescriptionField({
    required this.layout,
    required this.initialText,
    required this.onChanged,
  });

  final AddItemSettingsLayout layout;
  final String initialText;
  final ValueChanged<String> onChanged;

  @override
  State<_DefaultDescriptionField> createState() =>
      _DefaultDescriptionFieldState();
}

class _DefaultDescriptionFieldState extends State<_DefaultDescriptionField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void didUpdateWidget(covariant _DefaultDescriptionField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialText != widget.initialText &&
        _controller.text != widget.initialText) {
      _controller.text = widget.initialText;
    }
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
      maxLines: 3,
      style: AppTypography.inter(fontSize: AppTypography.bodySmallSize),
      decoration: InputDecoration(
        hintText: 'Default item description',
        isDense: true,
        filled: true,
        fillColor: AppColors.background,
        border: OutlineInputBorder(borderRadius: AppRadius.smBorder),
      ),
      onChanged: widget.onChanged,
    );
  }
}

class _AdditionalFieldsPage extends ConsumerWidget {
  const _AdditionalFieldsPage({
    required this.layout,
    required this.onPatch,
    required this.onBack,
  });

  final AddItemSettingsLayout layout;
  final Future<void> Function(ItemSettingsUpdater) onPatch;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(itemSettingsProvider).value;
    if (settings == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: AppColors.surface,
          child: _FlowHeader(
            layout: layout,
            title: 'Additional Item Fields',
            onLeading: onBack,
            leadingIcon: LucideIcons.arrowLeft,
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            clipBehavior: Clip.hardEdge,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: ItemSettingsAdditionalFieldsSection(
              settings: settings,
              onPatch: onPatch,
            ),
          ),
        ),
        _SubpageSaveBar(layout: layout, onSave: onBack),
      ],
    );
  }
}

class _CustomFieldsPage extends ConsumerStatefulWidget {
  const _CustomFieldsPage({
    required this.layout,
    required this.onPatch,
    required this.onBack,
  });

  final AddItemSettingsLayout layout;
  final Future<void> Function(ItemSettingsUpdater) onPatch;
  final VoidCallback onBack;

  @override
  ConsumerState<_CustomFieldsPage> createState() => _CustomFieldsPageState();
}

class _CustomFieldsPageState extends ConsumerState<_CustomFieldsPage> {
  late List<ItemCustomFieldSetting> _fields;
  bool _initialized = false;

  void _ensureInitialized(ItemSettings settings) {
    if (_initialized) return;
    _fields = List<ItemCustomFieldSetting>.from(settings.vyapar.customFields);
    while (_fields.length < ItemFieldCatalog.customFieldCount) {
      _fields.add(ItemFieldCatalog.defaultCustomField(_fields.length));
    }
    _initialized = true;
  }

  Future<void> _save() async {
    await ref.read(itemSettingsProvider.notifier).patch(
      (s) => s.copyWithVyapar((vy) => vy.copyWith(customFields: _fields)),
      silent: false,
    );
    if (!mounted) return;
    widget.onBack();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(itemSettingsProvider).value;
    if (settings == null) {
      return const Center(child: CircularProgressIndicator());
    }
    _ensureInitialized(settings);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: AppColors.surface,
          child: _FlowHeader(
            layout: widget.layout,
            title: 'Item Custom Fields',
            onLeading: widget.onBack,
            leadingIcon: LucideIcons.arrowLeft,
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            clipBehavior: Clip.hardEdge,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                for (var i = 0; i < ItemFieldCatalog.customFieldCount; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.md),
                  _CustomFieldEditor(
                    index: i,
                    config: _fields[i],
                    onChanged: (field) => setState(() => _fields[i] = field),
                  ),
                ],
              ],
            ),
          ),
        ),
        _SubpageSaveBar(
          layout: widget.layout,
          onSave: () => unawaited(_save()),
        ),
      ],
    );
  }
}

class _CustomFieldEditor extends StatefulWidget {
  const _CustomFieldEditor({
    required this.index,
    required this.config,
    required this.onChanged,
  });

  final int index;
  final ItemCustomFieldSetting config;
  final ValueChanged<ItemCustomFieldSetting> onChanged;

  @override
  State<_CustomFieldEditor> createState() => _CustomFieldEditorState();
}

class _CustomFieldEditorState extends State<_CustomFieldEditor> {
  late final TextEditingController _placeholderController;

  @override
  void initState() {
    super.initState();
    final example =
        ItemFieldCatalog.defaultCustomFieldPlaceholder(widget.index);
    _placeholderController = TextEditingController(
      text: ItemVyaparLabelCodec.editorText(widget.config.placeholder, example),
    );
  }

  @override
  void didUpdateWidget(covariant _CustomFieldEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final example =
        ItemFieldCatalog.defaultCustomFieldPlaceholder(widget.index);
    final nextText = ItemVyaparLabelCodec.editorText(
      widget.config.placeholder,
      example,
    );
    if (oldWidget.config.placeholder != widget.config.placeholder &&
        _placeholderController.text != nextText) {
      _placeholderController.text = nextText;
    }
  }

  @override
  void dispose() {
    _placeholderController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.index;
    final config = widget.config;
    final onChanged = widget.onChanged;
    final label = ItemFieldCatalog.defaultCustomFieldLabel(index);
    final example = ItemFieldCatalog.defaultCustomFieldPlaceholder(index);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ItemSettingsCheckboxLeading(
              value: config.enabled,
              onChanged: (v) => onChanged(config.copyWith(enabled: v ?? false)),
            ),
            Expanded(
              child: SizedBox(
                height: ItemSettingsRowMetrics.checkboxRowHeight,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '$label*',
                    style: AppTypography.inter(
                      fontSize: AppTypography.bodySmallSize,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        TextField(
          controller: _placeholderController,
          enabled: config.enabled,
          decoration: additionalItemFieldLabelDecoration('E.g: $example'),
          onChanged: (v) => onChanged(
            config.copyWith(
              placeholder: ItemVyaparLabelCodec.normalizeOnSave(v, example),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Show in print',
              style: AppTypography.inter(
                fontSize: AppTypography.captionSize,
                color: AppColors.textSecondary,
              ),
            ),
            Switch(
              value: config.showInPrint,
              onChanged: config.enabled
                  ? (v) => onChanged(config.copyWith(showInPrint: v))
                  : null,
              activeThumbColor: AppColors.primary,
            ),
          ],
        ),
      ],
    );
  }
}

class _FlowHeader extends StatelessWidget {
  const _FlowHeader({
    required this.layout,
    required this.title,
    required this.onLeading,
    required this.leadingIcon,
  });

  final AddItemSettingsLayout layout;
  final String title;
  final VoidCallback onLeading;
  final IconData leadingIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        layout == AddItemSettingsLayout.mobile ? AppSpacing.lg : AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onLeading,
            icon: Icon(leadingIcon),
            color: AppColors.textSecondary,
            visualDensity: VisualDensity.compact,
          ),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _SubpageSaveBar extends StatelessWidget {
  const _SubpageSaveBar({
    required this.layout,
    required this.onSave,
  });

  final AddItemSettingsLayout layout;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: FilledButton(
          onPressed: onSave,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(44),
          ),
          child: const Text('Save'),
        ),
      ),
    );
  }
}

class _MoreSettingsFooter extends StatelessWidget {
  const _MoreSettingsFooter({
    required this.layout,
    required this.onTap,
  });

  final AddItemSettingsLayout layout;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = layout == AddItemSettingsLayout.mobile
        ? const Color(0xFFF0F4F8)
        : const Color(0xFFFAFAFA);

    return Material(
      color: bg,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.md,
            horizontal: AppSpacing.lg,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                LucideIcons.settings,
                size: 18,
                color: layout == AddItemSettingsLayout.mobile
                    ? AppColors.primary
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'More Settings',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: layout == AddItemSettingsLayout.mobile
                      ? AppColors.primary
                      : AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
