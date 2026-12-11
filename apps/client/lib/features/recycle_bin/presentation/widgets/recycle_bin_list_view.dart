import 'package:billing_baba/core/theme/app_colors.dart';
import 'package:billing_baba/features/recycle_bin/application/recycle_bin_provider.dart';
import 'package:billing_baba/features/recycle_bin/models/recycle_bin_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

final _money = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);
final _date = DateFormat('d MMM y');

class _Category {
  const _Category(this.label, this.icon, this.color, this.soft);
  final String label;
  final IconData icon;
  final Color color;
  final Color soft;
}

const _categories = <String, _Category>{
  'sales_document': _Category(
    'Sales',
    Icons.receipt_long_rounded,
    Color(0xFF6338E0),
    Color(0xFFF1ECFF),
  ),
  'purchase_document': _Category(
    'Purchases',
    Icons.shopping_cart_rounded,
    Color(0xFF0E8F7E),
    Color(0xFFE3F6F3),
  ),
  'payment': _Category(
    'Payments',
    Icons.swap_horiz_rounded,
    Color(0xFF1E6FD9),
    Color(0xFFE6F0FD),
  ),
  'expense': _Category(
    'Expenses',
    Icons.account_balance_wallet_rounded,
    Color(0xFFD9541E),
    Color(0xFFFDEDE5),
  ),
  'other_income': _Category(
    'Other income',
    Icons.trending_up_rounded,
    Color(0xFF2E7D32),
    Color(0xFFE8F5E9),
  ),
  'loan_transaction': _Category(
    'Loans',
    Icons.account_balance_rounded,
    Color(0xFF8E4EC6),
    Color(0xFFF4EAFB),
  ),
};

_Category _categoryOf(String entityType) =>
    _categories[entityType] ??
    const _Category(
      'Other',
      Icons.description_rounded,
      AppColors.textSecondary,
      AppColors.iconBackground,
    );

/// Recycle bin contents with restore / permanent-delete actions. Shared by the
/// desktop and mobile pages.
class RecycleBinListView extends ConsumerStatefulWidget {
  const RecycleBinListView({
    this.padding = const EdgeInsets.fromLTRB(24, 16, 24, 24),
    super.key,
  });

  final EdgeInsets padding;

  @override
  ConsumerState<RecycleBinListView> createState() => _RecycleBinListViewState();
}

class _RecycleBinListViewState extends ConsumerState<RecycleBinListView> {
  String? _filter;

  @override
  Widget build(BuildContext context) {
    final asyncItems = ref.watch(recycleBinListProvider);
    final notifier = ref.read(recycleBinListProvider.notifier);

    return asyncItems.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load the recycle bin'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: notifier.refresh,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (all) {
        if (all.isEmpty) return _EmptyState(onRefresh: notifier.refresh);

        final counts = <String, int>{};
        for (final item in all) {
          counts[item.entityType] = (counts[item.entityType] ?? 0) + 1;
        }
        final filter = counts.containsKey(_filter) ? _filter : null;
        final items = filter == null
            ? all
            : all.where((i) => i.entityType == filter).toList();

        return RefreshIndicator(
          onRefresh: notifier.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: widget.padding,
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Deleted items are kept for '
                        '${RecycleBinItem.retentionDays} days, then removed '
                        'permanently.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _FilterBar(
                        total: all.length,
                        counts: counts,
                        selected: filter,
                        onSelected: (value) => setState(() => _filter = value),
                      ),
                      const SizedBox(height: 16),
                      for (final item in items) ...[
                        RecycleBinRow(key: ValueKey(item.key), item: item),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 420,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(
                      color: AppColors.tabActiveTint,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      size: 34,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Recycle bin is empty',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Transactions you delete show up here for '
                    '${RecycleBinItem.retentionDays} days.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.total,
    required this.counts,
    required this.selected,
    required this.onSelected,
  });

  final int total;
  final Map<String, int> counts;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, int count, bool active, VoidCallback onTap) {
      return ChoiceChip(
        showCheckmark: false,
        selected: active,
        onSelected: (_) => onTap(),
        label: Text('$label  $count'),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: active ? Colors.white : AppColors.textPrimary,
        ),
        selectedColor: AppColors.primary,
        backgroundColor: AppColors.surface,
        side: BorderSide(
          color: active ? AppColors.primary : AppColors.chipBorder,
        ),
        shape: const StadiumBorder(),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip('All', total, selected == null, () => onSelected(null)),
        for (final entry in _categories.entries)
          if (counts.containsKey(entry.key))
            chip(
              entry.value.label,
              counts[entry.key]!,
              selected == entry.key,
              () => onSelected(entry.key),
            ),
      ],
    );
  }
}

class RecycleBinRow extends ConsumerStatefulWidget {
  const RecycleBinRow({required this.item, super.key});

  final RecycleBinItem item;

  @override
  ConsumerState<RecycleBinRow> createState() => _RecycleBinRowState();
}

class _RecycleBinRowState extends ConsumerState<RecycleBinRow> {
  bool _busy = false;

  RecycleBinItem get item => widget.item;

  Future<void> _restore() async {
    await _run(
      () => ref.read(recycleBinListProvider.notifier).restore(item),
      success: '${item.displayTitle} restored',
    );
  }

  Future<void> _purge() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete forever?'),
        content: Text(
          '${item.typeLabel} "${item.displayTitle}" will be permanently '
          'deleted. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete forever'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(
      () => ref.read(recycleBinListProvider.notifier).purge(item),
      success: '${item.displayTitle} permanently deleted',
    );
  }

  Future<void> _run(
    Future<String?> Function() action, {
    required String success,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final error = await action();
    if (mounted) setState(() => _busy = false);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error ?? success)));
  }

  String? get _formattedAmount {
    final value = double.tryParse(item.amount ?? '');
    return value == null ? null : _money.format(value);
  }

  String? get _formattedDate {
    final raw = item.transactionDate;
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    return parsed == null ? raw : _date.format(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final category = _categoryOf(item.entityType);
    final meta = [
      if (item.partyName != null && item.partyName!.isNotEmpty) item.partyName!,
      ?_formattedDate,
    ].join('  •  ');

    final actions = _busy
        ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.tonalIcon(
                onPressed: _restore,
                icon: const Icon(Icons.restore_rounded, size: 18),
                label: const Text('Restore'),
                style: FilledButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  backgroundColor: AppColors.tabActiveTint,
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'Delete forever',
                onPressed: _purge,
                icon: const Icon(Icons.delete_forever_rounded),
                color: AppColors.danger,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.dangerSoft,
                ),
              ),
            ],
          );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 560;
          final info = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: category.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(category.icon, color: category.color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          item.displayTitle,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        _Pill(
                          text: item.typeLabel,
                          color: category.color,
                          background: category.soft,
                        ),
                      ],
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        meta,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_formattedAmount != null)
                    Text(
                      _formattedAmount!,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  const SizedBox(height: 6),
                  _DaysLeft(days: item.daysRemaining),
                ],
              ),
            ],
          );

          if (!narrow) {
            return Row(
              children: [
                Expanded(child: info),
                const SizedBox(width: 20),
                actions,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              info,
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: actions),
            ],
          );
        },
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.color,
    required this.background,
  });

  final String text;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _DaysLeft extends StatelessWidget {
  const _DaysLeft({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final urgent = days <= 7;
    return _Pill(
      text: days == 1 ? '1 day left' : '$days days left',
      color: urgent ? AppColors.danger : AppColors.textSecondary,
      background: urgent ? AppColors.dangerSoft : AppColors.chipBackground,
    );
  }
}
