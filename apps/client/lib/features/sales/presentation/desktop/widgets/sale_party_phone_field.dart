import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One selectable contact number for a party (primary or additional).
class PartyContactPhoneEntry {
  const PartyContactPhoneEntry({
    required this.phone,
    required this.roleLabel,
    required this.isPrimary,
    this.tag = '',
  });

  final String phone;
  final String roleLabel;
  final bool isPrimary;
  final String tag;
}

List<PartyContactPhoneEntry> partyContactPhoneEntries(PartyModel party) {
  final seen = <String>{};
  final entries = <PartyContactPhoneEntry>[];

  void add(String raw, {required bool isPrimary, String tag = ''}) {
    final normalized = Validators.normalizeIndianPhone(raw) ?? '';
    if (normalized.length != 10 || seen.contains(normalized)) return;
    seen.add(normalized);
    entries.add(
      PartyContactPhoneEntry(
        phone: normalized,
        roleLabel: isPrimary ? 'P' : '',
        isPrimary: isPrimary,
        tag: tag.trim(),
      ),
    );
  }

  add(party.phone, isPrimary: true);

  if (party.additionalPhoneDetails.isNotEmpty) {
    for (final detail in party.additionalPhoneDetails) {
      add(detail.phone, isPrimary: false, tag: detail.label);
    }
  } else {
    for (final phone in party.additionalPhones) {
      add(phone, isPrimary: false);
    }
  }

  final secondaryCount = entries.where((e) => !e.isPrimary).length;
  var secondaryIndex = 0;
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];
    if (entry.isPrimary) continue;
    final role = secondaryCount <= 1 ? 'S' : '+${secondaryIndex + 1}';
    entries[i] = PartyContactPhoneEntry(
      phone: entry.phone,
      roleLabel: role,
      isPrimary: false,
      tag: entry.tag,
    );
    secondaryIndex++;
  }

  return entries;
}

/// Phone field for sale documents with optional party number picker.
class SalePartyPhoneField extends StatefulWidget {
  const SalePartyPhoneField({
    required this.value,
    required this.onChanged,
    this.party,
    this.hasError = false,
    this.errorText,
    super.key,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final PartyModel? party;
  final bool hasError;
  final String? errorText;

  @override
  State<SalePartyPhoneField> createState() => _SalePartyPhoneFieldState();
}

class _SalePartyPhoneFieldState extends State<SalePartyPhoneField> {
  late final TextEditingController _controller;
  final MenuController _menuController = MenuController();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(SalePartyPhoneField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<PartyContactPhoneEntry> get _entries {
    final party = widget.party;
    if (party == null) return const [];
    return partyContactPhoneEntries(party);
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final showPicker = entries.length > 1;
    final normalizedCurrent =
        Validators.normalizeIndianPhone(_controller.text) ?? _controller.text;

    return SaleTextField(
      controller: _controller,
      hint: 'Phone number',
      hasError: widget.hasError,
      keyboardType: TextInputType.phone,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(10),
      ],
      onChanged: widget.onChanged,
      suffixIcon: showPicker
          ? _PartyPhonePickerAnchor(
              menuController: _menuController,
              entries: entries,
              selectedPhone: normalizedCurrent,
              onSelected: (phone) {
                _controller.text = phone;
                widget.onChanged(phone);
                _menuController.close();
              },
            )
          : null,
    );
  }
}

class _PartyPhonePickerAnchor extends StatelessWidget {
  const _PartyPhonePickerAnchor({
    required this.menuController,
    required this.entries,
    required this.selectedPhone,
    required this.onSelected,
  });

  final MenuController menuController;
  final List<PartyContactPhoneEntry> entries;
  final String selectedPhone;
  final ValueChanged<String> onSelected;

  static const _primaryRoleColor = Color(0xFF2E7D32);
  static const _secondaryRoleColor = Color(0xFFC62828);

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: menuController,
      alignmentOffset: const Offset(-12, 6),
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
        elevation: const WidgetStatePropertyAll(8),
        shadowColor: const WidgetStatePropertyAll(Colors.black26),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(280, 0)),
      ),
      menuChildren: [
        for (final entry in entries)
          MenuItemButton(
            onPressed: () => onSelected(entry.phone),
            child: _PartyPhoneMenuRow(
              entry: entry,
              isSelected: entry.phone == selectedPhone,
            ),
          ),
      ],
      builder: (context, controller, child) {
        return IconButton(
          icon: Icon(
            Icons.arrow_drop_down_circle,
            size: 22,
            color: AppColors.primary.withValues(alpha: 0.95),
          ),
          tooltip: 'Other numbers',
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              controller.open();
            }
          },
        );
      },
    );
  }
}

class _PartyPhoneMenuRow extends StatelessWidget {
  const _PartyPhoneMenuRow({
    required this.entry,
    required this.isSelected,
  });

  final PartyContactPhoneEntry entry;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final roleColor = entry.isPrimary
        ? _PartyPhonePickerAnchor._primaryRoleColor
        : _PartyPhonePickerAnchor._secondaryRoleColor;

    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  entry.phone,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (entry.roleLabel.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  entry.roleLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: roleColor,
                  ),
                ),
              ],
              if (entry.tag.isNotEmpty) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: _PhoneTagChip(label: entry.tag),
                ),
              ],
            ],
          ),
        ),
        if (isSelected)
          const Icon(Icons.check, size: 18, color: AppColors.primary),
      ],
    );
  }
}

class _PhoneTagChip extends StatelessWidget {
  const _PhoneTagChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final text = label.toLowerCase();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.primary,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
