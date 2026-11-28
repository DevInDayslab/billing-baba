import 'dart:math' as math;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:flutter/material.dart';

/// Single-field party group picker: pick a root group, then a subgroup when needed.
class PartyGroupSelectDropdown extends StatefulWidget {
  const PartyGroupSelectDropdown({
    required this.entries,
    required this.value,
    required this.onSelected,
    this.hintText = 'Party Group *',
    this.hasError = false,
    this.compact = false,
    this.triggerHeight,
    this.onAddRootGroup,
    this.onAddSubgroup,
    super.key,
  });

  final List<PartyGroupEntry> entries;
  final String value;
  final ValueChanged<String> onSelected;
  final String hintText;
  final bool hasError;
  final bool compact;
  final double? triggerHeight;
  final VoidCallback? onAddRootGroup;
  final ValueChanged<String>? onAddSubgroup;

  @override
  State<PartyGroupSelectDropdown> createState() =>
      _PartyGroupSelectDropdownState();
}

class _PartyGroupSelectDropdownState extends State<PartyGroupSelectDropdown> {
  final MenuController _menuController = MenuController();
  String? _menuParentName;

  @override
  void didUpdateWidget(covariant PartyGroupSelectDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_menuParentName != null &&
        !widget.entries.any(
          (entry) => entry.name.toLowerCase() == _menuParentName!.toLowerCase(),
        )) {
      _menuParentName = null;
    }
  }

  void _openMenu() {
    if (_menuController.isOpen) {
      _menuController.close();
      return;
    }
    final parent = parentPartyGroupName(widget.entries, widget.value);
    _menuParentName = parent;
    _menuController.open();
  }

  void _selectRoot(PartyGroupEntry root) {
    setState(() => _menuParentName = root.name);
  }

  void _selectSubgroup(String subgroupName) {
    widget.onSelected(subgroupName);
    _menuController.close();
    setState(() => _menuParentName = null);
  }

  @override
  Widget build(BuildContext context) {
    final displayText = widget.value.isEmpty
        ? widget.hintText
        : formatPartyGroupSelectionLabel(widget.entries, widget.value);
    final isPlaceholder = widget.value.isEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final triggerWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : 100.0;
        final menuWidth = math.max(triggerWidth, triggerWidth);
        final height =
            widget.triggerHeight ??
            (widget.compact ? saleCompactFieldHeight : saleFieldHeight);

        return MenuAnchor(
          controller: _menuController,
          useRootOverlay: true,
          consumeOutsideTap: true,
          alignmentOffset: Offset(0, widget.compact ? 2 : 4),
          style: MenuStyle(
            backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
            elevation: const WidgetStatePropertyAll(4),
            shadowColor: const WidgetStatePropertyAll(Colors.black26),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
            ),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            minimumSize: WidgetStatePropertyAll(Size(menuWidth, 0)),
            maximumSize: WidgetStatePropertyAll(Size(menuWidth, 250)),
          ),
          menuChildren: _buildMenuChildren(),
          builder: (context, controller, child) {
            return SizedBox(
              height: height,
              width: double.infinity,
              child: SaleFieldTrigger(
                onTap: _openMenu,
                hasError: widget.hasError,
                compact: widget.compact,
                height: height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: AppEllipsisText(
                        displayText,
                        style: TextStyle(
                          fontSize: widget.compact ? 12 : 14,
                          height: 1,
                          color: isPlaceholder
                              ? Colors.grey.shade400
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down,
                      size: widget.compact ? 16 : 18,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _buildMenuChildren() {
    final parent = _menuParentName;
    if (parent != null) {
      return _buildSubgroupMenu(parent);
    }
    return _buildRootMenu();
  }

  List<Widget> _buildRootMenu() {
    final roots = rootPartyGroups(widget.entries);
    final children = <Widget>[];

    if (roots.isEmpty) {
      children.add(
        MenuItemButton(
          child: Text(
            'No groups yet',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
          ),
        ),
      );
    } else {
      for (final root in roots) {
        final isSelected =
            widget.value == root.name ||
            parentPartyGroupName(widget.entries, widget.value) == root.name;
        children.add(
          MenuItemButton(
            onPressed: () => _selectRoot(root),
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size.fromHeight(40)),
              padding: WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    root.name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        );
      }
    }

    if (widget.onAddRootGroup != null) {
      children.add(const Divider(height: 1));
      children.add(
        MenuItemButton(
          onPressed: widget.onAddRootGroup,
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(40)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.add, size: 16, color: AppColors.primary),
              SizedBox(width: 8),
              Text(
                'Add new group',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return children;
  }

  List<Widget> _buildSubgroupMenu(String parentName) {
    final subgroups = subgroupsOf(widget.entries, parentName);
    final children = <Widget>[
      MenuItemButton(
        onPressed: () => setState(() => _menuParentName = null),
        style: const ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size.fromHeight(40)),
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.arrow_back, size: 16, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                parentName,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      const Divider(height: 1),
    ];

    if (subgroups.isEmpty) {
      children.add(
        MenuItemButton(
          onPressed: () => _selectSubgroup(parentName),
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(40)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
          child: Text(
            'Use "$parentName"',
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
        ),
      );
      children.add(const Divider(height: 1));
    }

    for (final subgroup in subgroups) {
      final isSelected = subgroup.name == widget.value;
      children.add(
        MenuItemButton(
          onPressed: () => _selectSubgroup(subgroup.name),
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size.fromHeight(40)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            backgroundColor: WidgetStatePropertyAll(
              isSelected ? AppColors.primary.withValues(alpha: 0.08) : null,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Text(
                    subgroup.name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.normal,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.onAddSubgroup != null) {
      children.add(const Divider(height: 1));
      children.add(
        MenuItemButton(
          onPressed: () => widget.onAddSubgroup!(parentName),
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(40)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.add, size: 16, color: AppColors.primary),
              SizedBox(width: 8),
              Text(
                'Add subgroup',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return children;
  }
}
