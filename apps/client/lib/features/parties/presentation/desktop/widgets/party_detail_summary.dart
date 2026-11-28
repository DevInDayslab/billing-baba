import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_name_stack.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:flutter/material.dart';

const _compactFieldCount = 4;

enum _PartyDetailFieldId {
  phone,
  gstin,
  creditLimit,
  areaCode,
  type,
  email,
  loyaltyPoints,
}

class _PartyDetailFieldData {
  const _PartyDetailFieldData({
    required this.id,
    required this.label,
    required this.value,
    this.phoneNumbers,
  });

  final _PartyDetailFieldId id;
  final String label;
  final String? value;
  final List<String>? phoneNumbers;

  bool get isFilled => value != null && value!.trim().isNotEmpty;
}

/// Primary party fields shown in the detail header (Vyapar-style grid).
class PartyDetailPrimaryFields extends StatefulWidget {
  const PartyDetailPrimaryFields({
    required this.party,
    required this.creditLimitLabel,
    super.key,
  });

  final PartyModel party;
  final String creditLimitLabel;

  @override
  State<PartyDetailPrimaryFields> createState() =>
      _PartyDetailPrimaryFieldsState();
}

class _PartyDetailPrimaryFieldsState extends State<PartyDetailPrimaryFields> {
  bool _expanded = false;

  @override
  void didUpdateWidget(covariant PartyDetailPrimaryFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.party.id != widget.party.id) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filledFields = _orderedPartyDetailFields(
      party: widget.party,
      creditLimitLabel: widget.creditLimitLabel,
    ).where((field) => field.isFilled).toList();
    final hasOverflow = filledFields.length > _compactFieldCount;
    final visibleFields = _expanded && hasOverflow
        ? filledFields
        : filledFields.take(_compactFieldCount).toList();

    return _PartyDetailFieldsCard(
      visibleFields: visibleFields,
      expanded: _expanded,
      showExpandToggle: hasOverflow,
      onToggleExpanded: () => setState(() => _expanded = !_expanded),
    );
  }
}

class _PartyDetailFieldsCard extends StatelessWidget {
  const _PartyDetailFieldsCard({
    required this.visibleFields,
    required this.expanded,
    required this.showExpandToggle,
    required this.onToggleExpanded,
  });

  final List<_PartyDetailFieldData> visibleFields;
  final bool expanded;
  final bool showExpandToggle;
  final VoidCallback onToggleExpanded;

  static const _borderColor = Color(0xFFE0E0E0);

  @override
  Widget build(BuildContext context) {
    if (visibleFields.isEmpty) return const SizedBox.shrink();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        border: Border.all(color: _borderColor),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                12,
                AppSpacing.md,
                0,
              ),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: _PartyDetailFieldRows(fields: visibleFields),
              ),
            ),
          ),
          if (showExpandToggle)
            _PartyDetailExpandToggle(
              expanded: expanded,
              onPressed: onToggleExpanded,
            ),
        ],
      ),
    );
  }
}

class _PartyDetailFieldRows extends StatelessWidget {
  const _PartyDetailFieldRows({required this.fields});

  final List<_PartyDetailFieldData> fields;

  @override
  Widget build(BuildContext context) {
    if (fields.length <= _compactFieldCount) {
      return _PartyDetailFieldRow(fields: fields);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PartyDetailFieldRow(
          fields: fields.take(_compactFieldCount).toList(),
        ),
        const SizedBox(height: AppSpacing.md),
        _PartyDetailFieldRow(
          fields: fields.skip(_compactFieldCount).toList(),
        ),
      ],
    );
  }
}

class _PartyDetailFieldRow extends StatelessWidget {
  const _PartyDetailFieldRow({required this.fields});

  final List<_PartyDetailFieldData> fields;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < fields.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _PartyDetailMetaCell(
              label: fields[i].label,
              value: fields[i].value!.trim(),
              phoneNumbers: fields[i].phoneNumbers,
            ),
          ),
        ],
      ],
    );
  }
}

class _PartyDetailExpandToggle extends StatelessWidget {
  const _PartyDetailExpandToggle({
    required this.expanded,
    required this.onPressed,
  });

  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 4, top: 2),
          child: Center(
            child: Icon(
              expanded
                  ? Icons.keyboard_arrow_up_rounded
                  : Icons.keyboard_arrow_down_rounded,
              size: 22,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

List<_PartyDetailFieldData> _orderedPartyDetailFields({
  required PartyModel party,
  required String creditLimitLabel,
}) {
  final phoneNumbers = _partyPhoneNumbers(party);
  final gstin = party.gstin.trim();
  final areaCode = party.areaCode.trim();
  final email = party.email.trim();
  final loyalty = party.loyaltyPointsOpeningBalance.trim();

  return [
    _PartyDetailFieldData(
      id: _PartyDetailFieldId.phone,
      label: 'Phone',
      value: phoneNumbers.isEmpty ? null : phoneNumbers.first,
      phoneNumbers: phoneNumbers.length > 1 ? phoneNumbers : null,
    ),
    _PartyDetailFieldData(
      id: _PartyDetailFieldId.gstin,
      label: 'GSTIN',
      value: gstin.isEmpty ? null : gstin,
    ),
    _PartyDetailFieldData(
      id: _PartyDetailFieldId.creditLimit,
      label: 'Credit Limit',
      value: creditLimitLabel,
    ),
    _PartyDetailFieldData(
      id: _PartyDetailFieldId.areaCode,
      label: 'Area Code',
      value: areaCode.isEmpty ? null : areaCode,
    ),
    _PartyDetailFieldData(
      id: _PartyDetailFieldId.type,
      label: 'Type',
      value: party.partyTypeLabel,
    ),
    _PartyDetailFieldData(
      id: _PartyDetailFieldId.email,
      label: 'Email',
      value: email.isEmpty ? null : email,
    ),
    _PartyDetailFieldData(
      id: _PartyDetailFieldId.loyaltyPoints,
      label: 'Loyalty Points',
      value: loyalty.isEmpty ? null : loyalty,
    ),
  ];
}

List<String> _partyPhoneNumbers(PartyModel party) {
  return <String>[
    if (party.phone.trim().isNotEmpty)
      PartyModel.formatPhoneForDisplay(party.phone),
    ...party.additionalPhones
        .where((p) => p.trim().isNotEmpty)
        .map(PartyModel.formatPhoneForDisplay),
  ];
}

class _PartyDetailMetaCell extends StatelessWidget {
  const _PartyDetailMetaCell({
    required this.label,
    required this.value,
    this.phoneNumbers,
  });

  final String label;
  final String value;
  final List<String>? phoneNumbers;

  static const _valueStyle = TextStyle(
    fontSize: 13,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static const _labelStyle = TextStyle(
    fontSize: 12,
    height: 1.3,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: _labelStyle),
        const SizedBox(height: 4),
        if (phoneNumbers != null && phoneNumbers!.length > 1)
          _PartyDetailPhoneDropdown(phones: phoneNumbers!)
        else
          AppEllipsisText(value, style: _valueStyle),
      ],
    );
  }
}

class _PartyDetailPhoneDropdown extends StatefulWidget {
  const _PartyDetailPhoneDropdown({required this.phones});

  final List<String> phones;

  @override
  State<_PartyDetailPhoneDropdown> createState() =>
      _PartyDetailPhoneDropdownState();
}

class _PartyDetailPhoneDropdownState extends State<_PartyDetailPhoneDropdown> {
  late String _selectedPhone;
  final MenuController _menuController = MenuController();

  static const _chevronWidth = 18.0;
  static const _gapAfterPhone = 4.0;

  @override
  void initState() {
    super.initState();
    _selectedPhone = widget.phones.first;
  }

  @override
  void didUpdateWidget(covariant _PartyDetailPhoneDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phones != widget.phones) {
      _selectedPhone = widget.phones.first;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxPhoneWidth = constraints.maxWidth.isFinite
            ? (constraints.maxWidth - _chevronWidth - _gapAfterPhone).clamp(
                0.0,
                double.infinity,
              )
            : double.infinity;

        return MenuAnchor(
          controller: _menuController,
          alignmentOffset: const Offset(0, 4),
          menuChildren: widget.phones
              .map(
                (phone) => MenuItemButton(
                  onPressed: () {
                    setState(() => _selectedPhone = phone);
                    _menuController.close();
                  },
                  child: Text(phone, style: _PartyDetailMetaCell._valueStyle),
                ),
              )
              .toList(),
          builder: (context, controller, child) {
            return InkWell(
              onTap: () {
                if (controller.isOpen) {
                  controller.close();
                } else {
                  controller.open();
                }
              },
              borderRadius: BorderRadius.circular(4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxPhoneWidth),
                    child: Text(
                      _selectedPhone,
                      style: _PartyDetailMetaCell._valueStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: _gapAfterPhone),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: _chevronWidth,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class PartyDetailNameBlock extends StatelessWidget {
  const PartyDetailNameBlock({
    required this.party,
    required this.nameStyle,
    this.showStatusDot = false,
    super.key,
  });

  final PartyModel party;
  final TextStyle nameStyle;
  final bool showStatusDot;

  @override
  Widget build(BuildContext context) {
    return PartyNameStack(
      party: party,
      nameStyle: nameStyle,
      showStatusDot: showStatusDot,
    );
  }
}
