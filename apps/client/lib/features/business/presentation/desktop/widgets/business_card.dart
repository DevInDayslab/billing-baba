import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/company_list_backup_provider.dart';
import 'package:billing_baba/features/business/models/business_model.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_avatar.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_card_menu.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/features/collaboration/domain/models/role.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Fade + slight slide when a company is scheduled for deletion.
class BusinessListCardMotion extends StatefulWidget {
  const BusinessListCardMotion({
    required this.isPendingDeletion,
    required this.child,
    super.key,
  });

  final bool isPendingDeletion;
  final Widget child;

  @override
  State<BusinessListCardMotion> createState() => _BusinessListCardMotionState();
}

class _BusinessListCardMotionState extends State<BusinessListCardMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _slideY;

  static const _duration = Duration(milliseconds: 520);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration);
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slideY = Tween<double>(begin: 10, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    if (widget.isPendingDeletion) {
      unawaited(_controller.forward());
    } else {
      _controller.value = 1;
    }
  }

  @override
  void didUpdateWidget(BusinessListCardMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isPendingDeletion && widget.isPendingDeletion) {
      unawaited(_controller.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isPendingDeletion) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _fade.value;
        return Opacity(
          opacity: 0.5 + (0.42 * t),
          child: Transform.translate(
            offset: Offset(0, _slideY.value),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

class BusinessCard extends StatefulWidget {
  const BusinessCard({
    required this.entry,
    required this.onOpen,
    this.onAccept,
    this.onReject,
    this.onMenuAction,
    this.onSyncToggle,
    this.backupUi,
    this.menuListing = CompanyCardMenuListing.activeTabs,
    super.key,
  });

  final CompanyListEntry entry;
  final VoidCallback onOpen;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final ValueChanged<CompanyCardMenuAction>? onMenuAction;
  final VoidCallback? onSyncToggle;
  final CompanyBackupUiState? backupUi;
  final CompanyCardMenuListing menuListing;

  @override
  State<BusinessCard> createState() => _BusinessCardState();
}

class _BusinessCardState extends State<BusinessCard> {
  var _isHovered = false;

  static const _currentBadgeColor = Color(0xFFFF9800);
  static const _borderColor = Color(0xFFE8EAED);
  static final _createdDateFormat = DateFormat('d MMM yyyy');
  static final _lastTxnFormat = DateFormat('d MMM yyyy, h:mm a');
  static final _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static String _deletionCountdownLabel(DateTime scheduledDeletionAt) {
    final days = scheduledDeletionAt.difference(DateTime.now()).inDays;
    if (days <= 0) return 'Deleting soon';
    if (days == 1) return 'Deletes in 1 day';
    return 'Deletes in $days days';
  }

  static String _ownershipLabel(CompanyListEntry entry) {
    if (entry.relationship.isOwner) return 'Owned by me';
    if (entry.relationship.isPending) return 'Shared with me · Pending invite';
    return 'Shared with me';
  }

  static String _createdLabel(CompanyListEntry entry) {
    final createdAt = entry.createdAt;
    if (createdAt == null) return 'Created: —';
    return 'Created: ${_createdDateFormat.format(createdAt)}';
  }

  static String _salesLastWeekLabel(CompanyListEntry entry) {
    final amount = entry.salesLastWeek;
    if (amount == null) return 'Sales (last week): —';
    return 'Sales (last week): ${_currencyFormat.format(amount)}';
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final syncOn = entry.syncStatus == SyncStatus.on;
    final backupUi = widget.backupUi ?? const CompanyBackupUiState.idle();
    final isInvitePending = entry.relationship.isPending;
    final isExpired = entry.relationship.isExpired;
    final isPendingDeletion = entry.isPendingDeletion;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: isPendingDeletion
              ? AppColors.error.withValues(alpha: 0.04)
              : Colors.white,
          borderRadius: AppRadius.lgBorder,
          border: Border.all(
            color: isPendingDeletion
                ? AppColors.error.withValues(alpha: 0.35)
                : _isHovered
                ? AppColors.primary.withValues(alpha: 0.35)
                : _borderColor,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: _isHovered ? 0.08 : 0.04,
              ),
              blurRadius: _isHovered ? 16 : 8,
              offset: Offset(0, _isHovered ? 4 : 2),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md + 2,
        ),
        child: Row(
          children: [
            BusinessAvatar(
              name: entry.name,
              seed: entry.id,
              diameter: 44,
              logoUrl: entry.logoUrl,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          entry.name,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                                letterSpacing: -0.2,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isPendingDeletion) ...[
                        const SizedBox(width: AppSpacing.sm),
                        _MetaChip(
                          label: _deletionCountdownLabel(
                            entry.scheduledDeletionAt!,
                          ),
                          color: AppColors.error,
                          backgroundColor: AppColors.error.withValues(
                            alpha: 0.1,
                          ),
                        ),
                      ],
                      if (entry.isCurrent) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _currentBadgeColor.withValues(alpha: 0.12),
                            borderRadius: AppRadius.smBorder,
                            border: Border.all(
                              color: _currentBadgeColor.withValues(alpha: 0.6),
                            ),
                          ),
                          child: const Text(
                            'Primary',
                            style: TextStyle(
                              color: _currentBadgeColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      _ownershipLabel(entry),
                      _createdLabel(entry),
                      _salesLastWeekLabel(entry),
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  if (entry.lastSaleAt != null) ...[
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: AppColors.textSecondary.withValues(alpha: 0.8),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Last transaction: '
                          '${_lastTxnFormat.format(entry.lastSaleAt!.toLocal())}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppColors.textSecondary.withValues(
                                  alpha: 0.85,
                                ),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ],
                    ),
                  ],
                  if (!entry.relationship.isOwner &&
                      (entry.ownerName?.isNotEmpty ?? false)) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Shared by ${entry.ownerName}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if ((entry.role != null && !entry.relationship.isOwner) ||
                      isExpired) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (entry.role != null && !entry.relationship.isOwner)
                          _MetaChip(
                            label: 'Role: ${entry.role!.displayLabel}',
                            color: AppColors.primary,
                            backgroundColor: AppColors.primary.withValues(
                              alpha: 0.08,
                            ),
                          ),
                        if (isExpired)
                          _MetaChip(
                            label: 'Expired',
                            color: AppColors.error,
                            backgroundColor: AppColors.error.withValues(
                              alpha: 0.08,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            if (isInvitePending && !isExpired) ...[
              OutlinedButton(
                onPressed: widget.onReject,
                child: const Text('Reject'),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton(
                onPressed: widget.onAccept,
                child: const Text('Accept'),
              ),
            ] else if (isExpired) ...[
              const FilledButton(
                onPressed: null,
                child: Text('Accept'),
              ),
            ] else if (!isExpired)
              _OpenButton(onPressed: widget.onOpen, isHovered: _isHovered),
            const SizedBox(width: AppSpacing.sm),
            _CompanySyncCloudButton(
              syncOn: syncOn,
              backupUi: backupUi,
              onPressed: widget.onSyncToggle,
              enabled:
                  widget.onSyncToggle != null &&
                  !(isInvitePending && !isExpired) &&
                  !isExpired,
            ),
            const SizedBox(width: AppSpacing.xs),
            BusinessCardMenu(
              entry: entry,
              onAction: widget.onMenuAction,
              listing: widget.menuListing,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.label,
    required this.color,
    required this.backgroundColor,
  });

  final String label;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: AppRadius.smBorder,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _CompanySyncCloudButton extends StatelessWidget {
  const _CompanySyncCloudButton({
    required this.syncOn,
    required this.backupUi,
    required this.onPressed,
    required this.enabled,
  });

  final bool syncOn;
  final CompanyBackupUiState backupUi;
  final VoidCallback? onPressed;
  final bool enabled;

  static const _syncOnColor = Color(0xFF2E7D32);
  static final _timeFormat = DateFormat('h:mm a');

  String get _tooltipMessage {
    final phase = backupUi.phase;
    if (phase == CompanyBackupPhase.syncing) return 'Backing up…';
    if (phase == CompanyBackupPhase.failed)
      return 'Backup failed · Tap to turn sync on';
    if (phase == CompanyBackupPhase.succeeded && backupUi.completedAt != null) {
      final at = _timeFormat.format(backupUi.completedAt!);
      return 'Backed up · $at';
    }
    if (syncOn) return 'Sync on · Tap to turn off';
    return 'Sync off · Tap to turn on';
  }

  @override
  Widget build(BuildContext context) {
    final phase = backupUi.phase;
    final isBackingUp = phase == CompanyBackupPhase.syncing;

    Widget icon;
    if (isBackingUp) {
      icon = SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppColors.primary,
        ),
      );
    } else if (phase == CompanyBackupPhase.failed) {
      icon = Icon(
        Icons.cloud_off_outlined,
        size: 22,
        color: AppColors.error,
      );
    } else if (syncOn) {
      icon = Icon(
        Icons.cloud_done_outlined,
        size: 22,
        color: _syncOnColor,
      );
    } else {
      icon = Icon(
        Icons.cloud_off_outlined,
        size: 22,
        color: AppColors.textSecondary,
      );
    }

    return IconButton(
      tooltip: _tooltipMessage,
      onPressed: enabled && !isBackingUp ? onPressed : null,
      padding: const EdgeInsets.all(AppSpacing.sm),
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      visualDensity: VisualDensity.compact,
      icon: icon,
    );
  }
}

class _OpenButton extends StatefulWidget {
  const _OpenButton({
    required this.onPressed,
    required this.isHovered,
  });

  final VoidCallback onPressed;
  final bool isHovered;

  @override
  State<_OpenButton> createState() => _OpenButtonState();
}

class _OpenButtonState extends State<_OpenButton> {
  var _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        child: AnimatedScale(
          scale: _isPressed ? 0.96 : 1,
          duration: const Duration(milliseconds: 100),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              color: _isPressed
                  ? const Color(0xFF0D47A1)
                  : widget.isHovered
                  ? const Color(0xFF1976D2)
                  : AppColors.primary,
              borderRadius: BorderRadius.circular(24),
              boxShadow: widget.isHovered
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onPressed,
                borderRadius: BorderRadius.circular(24),
                splashColor: Colors.white.withValues(alpha: 0.2),
                highlightColor: Colors.white.withValues(alpha: 0.1),
                child: const Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 10,
                  ),
                  child: Text(
                    'Open',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
