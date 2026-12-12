import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/referral/application/referral_providers.dart';
import 'package:billing_baba/features/referral/data/referral_api.dart';
import 'package:billing_baba/features/referral/domain/referral_overview.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_app_bar.dart';
import 'package:billing_baba/shared/widgets/offline_required_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

/// Refer & Earn: your code, how it works, your referrals and rewards.
class ReferAndEarnPage extends ConsumerWidget {
  const ReferAndEarnPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDesktop = AppPlatform.current.isDesktop;
    final overview = ref.watch(referralOverviewProvider);

    final body = overview.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _ErrorState(
        message: error is ReferralException
            ? error.message
            : 'Could not load Refer & Earn. Check your connection.',
        onRetry: () => ref.invalidate(referralOverviewProvider),
      ),
      data: (data) => _Content(overview: data, isDesktop: isDesktop),
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isDesktop
          ? null
          : const MobileAppBar(
              title: 'Refer & Earn',
              showBackButton: true,
              showBusinessHeader: false,
              showNotification: false,
              showSettings: false,
            ),
      body: OfflineRequiredNotice(feature: 'Refer & Earn', child: body),
    );
  }
}

/// Content width from which the cards sit side by side, so the whole page
/// fits a desktop window without scrolling.
const _wideBreakpoint = 860.0;

class _Content extends ConsumerWidget {
  const _Content({required this.overview, required this.isDesktop});

  final ReferralOverview overview;
  final bool isDesktop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = isDesktop ? AppSpacing.xl : AppSpacing.lg;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(referralOverviewProvider);
        await ref.read(referralOverviewProvider.future);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth - pad * 2 >= _wideBreakpoint;
          return ListView(
            padding: EdgeInsets.all(pad),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 1320 : 760),
                  child: _sections(wide),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sections(bool wide) {
    final howItWorks = _HowItWorks(
      rewardDays: overview.rewardDays,
      horizontal: wide,
    );
    final codeEntry = <Widget>[
      if (overview.canEnterCode) ...[
        const _EnterCodeCard(),
        const SizedBox(height: AppSpacing.lg),
      ] else if (overview.joinedWithCode) ...[
        const _Notice(
          icon: LucideIcons.circleCheck,
          text: 'You joined Billing Baba with a friend’s code.',
          tone: _NoticeTone.success,
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
    ];
    final history = _HistorySection(items: overview.history);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isDesktop) ...[
          const Text(
            'Refer & Earn',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (!overview.enabled)
          const _Notice(
            icon: LucideIcons.pause,
            text:
                'Referrals are paused right now. Your code and '
                'earnings are safe.',
          ),
        _HeroCard(overview: overview, wide: wide),
        const SizedBox(height: AppSpacing.lg),
        _StatsGrid(stats: overview.stats),
        const SizedBox(height: AppSpacing.lg),
        if (wide)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 2, child: howItWorks),
                const SizedBox(width: AppSpacing.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...codeEntry,
                      Expanded(child: history),
                    ],
                  ),
                ),
              ],
            ),
          )
        else ...[
          howItWorks,
          const SizedBox(height: AppSpacing.lg),
          ...codeEntry,
          history,
        ],
        const SizedBox(height: AppSpacing.md),
        const Text(
          'Your reward is added after your friend’s first paid '
          'purchase. Your friend pays the normal price. One reward '
          'per friend.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.overview, required this.wide});

  final ReferralOverview overview;
  final bool wide;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: overview.code));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Referral code copied'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(text: overview.shareText, subject: 'Try Billing Baba'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final intro = <Widget>[
      Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: AppRadius.mdBorder,
            ),
            child: const Icon(
              LucideIcons.gift,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              'Give a friend Billing Baba.\n'
              'Get ${overview.rewardDays} days free.',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        'When your friend buys their first licence, '
        '${overview.rewardDays} extra days are added to yours.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.9),
          fontSize: 14,
          height: 1.4,
        ),
      ),
    ];
    final codeBox = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR CODE',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 11,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                SelectableText(
                  overview.code,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 3,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy code',
            onPressed: () => _copy(context),
            icon: const Icon(LucideIcons.copy, color: Colors.white),
          ),
        ],
      ),
    );
    final share = SizedBox(
      height: 48,
      child: FilledButton.icon(
        onPressed: _share,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.primary,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.buttonBorder,
          ),
        ),
        icon: const Icon(LucideIcons.share2, size: 18),
        label: const Text(
          'Share invite',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        borderRadius: AppRadius.cardBorder,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, Color(0xFF8B5CF6)],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: wide
          ? Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: intro,
                  ),
                ),
                const SizedBox(width: AppSpacing.xl),
                SizedBox(width: 260, child: codeBox),
                const SizedBox(width: AppSpacing.md),
                SizedBox(width: 180, child: share),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...intro,
                const SizedBox(height: AppSpacing.lg),
                SizedBox(width: double.infinity, child: codeBox),
                const SizedBox(height: AppSpacing.md),
                SizedBox(width: double.infinity, child: share),
              ],
            ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final ReferralStats stats;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 4 : 2;
        const gap = AppSpacing.md;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        final tiles = <Widget>[
          _StatTile(
            width: width,
            icon: LucideIcons.users,
            value: '${stats.referred}',
            label: 'Friends joined',
          ),
          _StatTile(
            width: width,
            icon: LucideIcons.badgeCheck,
            value: '${stats.purchased}',
            label: 'Bought a licence',
          ),
          _StatTile(
            width: width,
            icon: LucideIcons.calendarPlus,
            value: '${stats.daysEarned}',
            label: 'Days earned',
            highlight: stats.daysEarned > 0,
          ),
          _StatTile(
            width: width,
            icon: LucideIcons.hourglass,
            value: '${stats.daysWaiting}',
            label: 'Days coming',
            hint: stats.daysWaiting > 0 ? 'Added at your next purchase' : null,
          ),
        ];
        return Wrap(spacing: gap, runSpacing: gap, children: tiles);
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.width,
    required this.icon,
    required this.value,
    required this.label,
    this.hint,
    this.highlight = false,
  });

  final double width;
  final IconData icon;
  final String value;
  final String label;
  final String? hint;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.mdBorder,
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 18,
            color: highlight ? AppColors.success : AppColors.primary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: highlight ? AppColors.success : AppColors.textPrimary,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                hint!,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.rewardDays, required this.horizontal});

  final int rewardDays;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final steps = [
      (
        LucideIcons.send,
        'Share your code',
        'Send your code or invite message to a friend who bills on paper or '
            'uses another app.',
      ),
      (
        LucideIcons.userPlus,
        'They sign up and add it',
        'They enter your code in the app, before their first purchase.',
      ),
      (
        LucideIcons.gift,
        'You get $rewardDays days',
        'As soon as they buy their first licence, the days are added to yours.',
      ),
    ];
    Widget icon(int i) => Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.tabActiveTint,
        borderRadius: AppRadius.mdBorder,
      ),
      child: Icon(steps[i].$1, size: 18, color: AppColors.primary),
    );
    Widget text(int i) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${i + 1}. ${steps[i].$2}',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          steps[i].$3,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            height: 1.35,
          ),
        ),
      ],
    );

    return _Card(
      title: 'How it works',
      child: horizontal
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        icon(i),
                        const SizedBox(height: AppSpacing.md),
                        text(i),
                      ],
                    ),
                  ),
                ],
              ],
            )
          : Column(
              children: [
                for (var i = 0; i < steps.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: i == steps.length - 1 ? 0 : AppSpacing.md,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        icon(i),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: text(i)),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _EnterCodeCard extends ConsumerStatefulWidget {
  const _EnterCodeCard();

  @override
  ConsumerState<_EnterCodeCard> createState() => _EnterCodeCardState();
}

class _EnterCodeCardState extends ConsumerState<_EnterCodeCard> {
  final _controller = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_busy) return;
    final code = _controller.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter your friend’s code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await applyReferralCode(ref, code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Referral code added. Thank you!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on ReferralException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Could not add the code. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Got a friend’s code?',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Add it before your first purchase so your friend gets their '
            'reward.',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  textCapitalization: TextCapitalization.characters,
                  enabled: !_busy,
                  onSubmitted: (_) => _apply(),
                  decoration: InputDecoration(
                    hintText: 'e.g. BB7K2M9X',
                    errorText: _error,
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.mdBorder,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.md,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _busy ? null : _apply,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Apply'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistorySection extends StatelessWidget {
  const _HistorySection({required this.items});

  final List<ReferralHistoryItem> items;

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Your referrals',
      child: items.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Column(
                children: [
                  Icon(
                    LucideIcons.users,
                    size: 32,
                    color: AppColors.navInactive,
                  ),
                  SizedBox(height: AppSpacing.sm),
                  Text(
                    'No referrals yet. Share your code to get started.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _HistoryRow(item: items[i]),
                ],
              ],
            ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.item});

  final ReferralHistoryItem item;

  static final _date = DateFormat('d MMM yyyy');

  @override
  Widget build(BuildContext context) {
    final initial = item.who.isEmpty ? '?' : item.who[0].toUpperCase();
    final (statusLabel, statusColor, statusBg) = item.isPurchased
        ? ('Bought a licence', AppColors.success, AppColors.successSoft)
        : ('Joined', AppColors.warning, AppColors.warningSoft);
    final reward = switch (item.rewardState) {
      'applied' => '+${item.rewardDays} days added',
      'banked' => '${item.rewardDays} days coming at next purchase',
      'capped' => 'Reward limit reached',
      _ => 'Reward after their first purchase',
    };
    final date = item.isPurchased ? item.purchasedAt : item.signedUpAt;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.tabActiveTint,
            child: Text(
              initial,
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.who,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  date == null ? reward : '${_date.format(date)} · $reward',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                color: statusColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.cardBorder,
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

enum _NoticeTone { info, success }

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.text,
    this.tone = _NoticeTone.info,
  });

  final IconData icon;
  final String text;
  final _NoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final success = tone == _NoticeTone.success;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: success ? AppColors.successSoft : AppColors.chipBackground,
        borderRadius: AppRadius.mdBorder,
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: success ? AppColors.success : AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: success ? AppColors.success : AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              LucideIcons.wifiOff,
              size: 36,
              color: AppColors.navInactive,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
