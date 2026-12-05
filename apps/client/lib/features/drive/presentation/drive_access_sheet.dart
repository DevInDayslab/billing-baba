import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/application/drive_providers.dart';
import 'package:billing_baba/features/drive/data/drive_api.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Owner only: choose which members of the business can use the Drive.
Future<void> showDriveAccessSheet(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: const DriveAccessPanel(),
      ),
    ),
  );
}

class DriveAccessPanel extends ConsumerStatefulWidget {
  const DriveAccessPanel({super.key});

  @override
  ConsumerState<DriveAccessPanel> createState() => _DriveAccessPanelState();
}

class _DriveAccessPanelState extends ConsumerState<DriveAccessPanel> {
  /// Switches changed in this session (shown at once, saved in the background).
  final _changed = <String, bool>{};
  final _saving = <String>{};

  Future<void> _toggle(DriveMember member, {required bool enabled}) async {
    setState(() {
      _changed[member.accountId] = enabled;
      _saving.add(member.accountId);
    });
    try {
      final api = await ref.read(driveApiProvider.future);
      await api.setAccess(member.accountId, enabled: enabled);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _changed[member.accountId] = !enabled);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is DriveException
                ? error.message
                : 'Could not change access. Try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving.remove(member.accountId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = ref.watch(driveMembersProvider);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Drive access',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'People you allow can see, upload and delete files in your Drive. '
            'They use your 2 GB.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          Flexible(
            child: members.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => Text(
                error is DriveException
                    ? error.message
                    : 'Could not load members.',
              ),
              data: (list) => list.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                      child: Text(
                        'No one else is in this business yet. Invite people from Settings, then give them access here.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final m in list)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(m.displayName),
                            subtitle: Text(
                              m.name.trim().isEmpty
                                  ? _role(m.role)
                                  : '${_role(m.role)} · ${m.phone}',
                            ),
                            value: _changed[m.accountId] ?? m.hasAccess,
                            onChanged: _saving.contains(m.accountId)
                                ? null
                                : (on) => _toggle(m, enabled: on),
                          ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }

  static String _role(String role) =>
      role.isEmpty ? 'Member' : '${role[0].toUpperCase()}${role.substring(1)}';
}
