import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/app_lock/application/app_lock_providers.dart';
import 'package:billing_baba/features/app_lock/application/device_passcode_provider.dart';
import 'package:billing_baba/features/collaboration/application/company_directory_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_list_entry.dart';
import 'package:billing_baba/features/collaboration/domain/models/company_relationship.dart';
import 'package:billing_baba/shared/widgets/desktop_app_toast.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _cardBorder = Color(0xFFE0E0E0);

/// Updates the progress card. [status] null hides it; [progress] null shows an
/// indeterminate bar, otherwise a 0..1 bar with a percentage.
typedef ImportStatusSetter = void Function(String? status, {double? progress});

/// What a flow does once a business is chosen. Runs with the page's context.
typedef ImportFromBusinessRunner =
    Future<void> Function(
      BuildContext context,
      CompanyListEntry entry,
      ImportStatusSetter setStatus,
    );

/// Whether this device protects [businessId] with an app lock.
final _businessHasLockProvider = FutureProvider.autoDispose
    .family<bool, String>((ref, businessId) async {
      final repository = await ref.read(appLockRepositoryFactoryProvider)(
        businessId,
      );
      final legacy = ref.read(legacyPasscodeSettingsProvider);
      final settings = await repository.loadSettings(
        legacy: () => legacy(businessId),
      );
      return settings.appLock;
    });

/// Desktop page shared by the "import from another business" flows (parties,
/// items): lists the other businesses and shows progress while [run] works.
/// Never switches the session, so the UI stays on this page.
class ImportFromBusinessShell extends ConsumerStatefulWidget {
  const ImportFromBusinessShell({
    required this.title,
    required this.onBack,
    required this.run,
    this.errorMessage,
    super.key,
  });

  final String title;
  final VoidCallback onBack;
  final ImportFromBusinessRunner run;

  /// Maps a failure from [run] to text for the toast; falls back to a generic
  /// network / offline message.
  final String? Function(Object error)? errorMessage;

  @override
  ConsumerState<ImportFromBusinessShell> createState() =>
      _ImportFromBusinessShellState();
}

class _ImportFromBusinessShellState
    extends ConsumerState<ImportFromBusinessShell> {
  /// Id of the business being worked on; blocks further taps.
  String? _busyId;
  String? _statusText;
  double? _progress;

  void _setStatus(String? status, {double? progress}) {
    if (!mounted) return;
    setState(() {
      _statusText = status;
      _progress = progress;
    });
  }

  Future<void> _start(CompanyListEntry entry) async {
    setState(() => _busyId = entry.id);
    try {
      await widget.run(context, entry, _setStatus);
    } on Object catch (error) {
      _toast(_messageFor(error), DesktopToastVariant.error);
    } finally {
      if (mounted) {
        setState(() {
          _busyId = null;
          _statusText = null;
          _progress = null;
        });
      }
    }
  }

  String _messageFor(Object error) {
    final custom = widget.errorMessage?.call(error);
    if (custom != null) return custom;
    if (error is DioException) return ApiErrorParser.userFacingMessage(error);
    return OfflineUiMessages.messageFor(error);
  }

  void _toast(String message, DesktopToastVariant variant) {
    if (!mounted) return;
    DesktopAppToast.show(context: context, message: message, variant: variant);
  }

  @override
  Widget build(BuildContext context) {
    final directory = ref.watch(companyDirectoryProvider);

    return ColoredBox(
      color: AppColors.background,
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: _busyId == null ? widget.onBack : null,
                      icon: const Icon(Icons.arrow_back),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                const Text(
                  'Choose the business to copy from. Locked businesses ask '
                  'for their passcode first.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_statusText != null) ...[
                  _ProgressCard(text: _statusText!, progress: _progress),
                  const SizedBox(height: AppSpacing.lg),
                ],
                directory.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, _) => Text(
                    'Could not load your businesses. '
                    '${OfflineUiMessages.messageFor(error)}',
                  ),
                  data: _buildList,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(List<CompanyListEntry> all) {
    final entries = all
        .where(
          (entry) =>
              !entry.isCurrent &&
              !entry.isPendingDeletion &&
              !entry.relationship.isPending &&
              !entry.relationship.isExpired,
        )
        .toList();
    if (entries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Center(
          child: Text('You have no other business to import from.'),
        ),
      );
    }
    return Column(
      children: [
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _BusinessTile(
              entry: entry,
              isBusy: _busyId == entry.id,
              enabled: _busyId == null,
              onTap: () => _start(entry),
            ),
          ),
      ],
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.text, required this.progress});

  final String text;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final percent = progress == null ? null : (progress! * 100).round();
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            percent == null ? text : '$text $percent%',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppSpacing.sm),
          LinearProgressIndicator(value: progress),
        ],
      ),
    );
  }
}

class _BusinessTile extends ConsumerWidget {
  const _BusinessTile({
    required this.entry,
    required this.isBusy,
    required this.enabled,
    required this.onTap,
  });

  final CompanyListEntry entry;
  final bool isBusy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked =
        ref.watch(_businessHasLockProvider(entry.id)).asData?.value ?? false;
    return Material(
      color: AppColors.surface,
      borderRadius: AppRadius.mdBorder,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: AppRadius.mdBorder,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: AppRadius.mdBorder,
            border: Border.all(color: _cardBorder),
          ),
          child: Row(
            children: [
              const Icon(Icons.storefront_outlined),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (locked)
                const Tooltip(
                  message: 'Locked — passcode required',
                  child: Icon(Icons.lock_outline, size: 18),
                ),
              const SizedBox(width: AppSpacing.md),
              if (isBusy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
