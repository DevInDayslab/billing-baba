import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_chat_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_chat_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_chat_theme.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class NazdikwalaChatAvatar extends StatelessWidget {
  const NazdikwalaChatAvatar({required this.customer, super.key});

  final NazdikwalaChatCustomer? customer;

  @override
  Widget build(BuildContext context) {
    final initials = Container(
      width: 49,
      height: 49,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: NazdikwalaChatColors.avatar,
        shape: BoxShape.circle,
      ),
      child: Text(
        customer?.initials ?? 'C',
        style: AppTypography.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: NazdikwalaChatColors.text,
        ),
      ),
    );
    final url = customer?.imageUrl ?? '';
    // Only public photos can be shown; private ones keep the initials.
    if (!url.startsWith('http')) return initials;
    return ClipOval(
      child: Image.network(
        url,
        width: 49,
        height: 49,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => initials,
      ),
    );
  }
}

/// The "Chats" column: title, search and one row per conversation.
class NazdikwalaChatList extends StatefulWidget {
  const NazdikwalaChatList({
    required this.state,
    required this.selectedId,
    required this.onSelect,
    super.key,
  });

  final NazdikwalaConversationsState state;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  State<NazdikwalaChatList> createState() => _NazdikwalaChatListState();
}

class _NazdikwalaChatListState extends State<NazdikwalaChatList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final needle = _query.trim().toLowerCase();
    final conversations = state.conversations
        .where(
          (c) =>
              needle.isEmpty ||
              c.customer.name.toLowerCase().contains(needle) ||
              c.lastMessagePreview.toLowerCase().contains(needle),
        )
        .toList();

    return Material(
      color: NazdikwalaChatColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            color: NazdikwalaChatColors.header,
            child: Text(
              'Chats',
              style: AppTypography.inter(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: NazdikwalaChatColors.title,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              style: AppTypography.inter(fontSize: 14),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: NazdikwalaChatColors.header,
                hintText: 'Search or start a new chat',
                hintStyle: AppTypography.inter(
                  fontSize: 14,
                  color: NazdikwalaChatColors.muted,
                ),
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: 18,
                  color: NazdikwalaChatColors.muted,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: _searchBorder,
                enabledBorder: _searchBorder,
                focusedBorder: _searchBorder,
              ),
            ),
          ),
          if (state.errorMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                state.errorMessage!,
                style: AppTypography.inter(
                  fontSize: 13,
                  color: AppColors.error,
                ),
              ),
            ),
          Expanded(
            child: state.isLoading
                ? ListView.builder(
                    itemCount: 6,
                    itemBuilder: (_, _) => const _ThreadSkeleton(),
                  )
                : conversations.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No conversations yet.',
                          textAlign: TextAlign.center,
                          style: AppTypography.inter(
                            fontSize: 14,
                            color: NazdikwalaChatColors.muted,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: conversations.length,
                        itemBuilder: (context, index) {
                          final conversation = conversations[index];
                          return _ThreadRow(
                            conversation: conversation,
                            isActive: conversation.id == widget.selectedId,
                            onTap: () => widget.onSelect(conversation.id),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  static const _searchBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
    borderSide: BorderSide.none,
  );
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({
    required this.conversation,
    required this.isActive,
    required this.onTap,
  });

  final NazdikwalaConversation conversation;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isActive
          ? NazdikwalaChatColors.listActive
          : NazdikwalaChatColors.surface,
      child: InkWell(
        onTap: onTap,
        hoverColor: NazdikwalaChatColors.listHover,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: NazdikwalaChatColors.header),
            ),
          ),
          child: Row(
            children: [
              NazdikwalaChatAvatar(customer: conversation.customer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.customer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.inter(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: NazdikwalaChatColors.text,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          conversation.timeLabel,
                          style: AppTypography.inter(
                            fontSize: 12,
                            color: NazdikwalaChatColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.lastMessagePreview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.inter(
                              fontSize: 14,
                              color: NazdikwalaChatColors.muted,
                            ),
                          ),
                        ),
                        if (conversation.unreadCount > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 20),
                            height: 20,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: NazdikwalaChatColors.badge,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${conversation.unreadCount}',
                              style: AppTypography.inter(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThreadSkeleton extends StatelessWidget {
  const _ThreadSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, double height) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: NazdikwalaChatColors.skeleton,
            borderRadius: BorderRadius.circular(6),
          ),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 49,
            height: 49,
            decoration: const BoxDecoration(
              color: NazdikwalaChatColors.skeleton,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [bar(120, 12), const SizedBox(height: 10), bar(190, 10)],
          ),
        ],
      ),
    );
  }
}
