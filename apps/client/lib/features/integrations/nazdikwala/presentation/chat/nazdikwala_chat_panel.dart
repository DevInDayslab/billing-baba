import 'dart:async';
import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_chat_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_messaging_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_chat_models.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_chat_list.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/chat/nazdikwala_chat_theme.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// One open conversation: header, messages and composer.
class NazdikwalaChatPanel extends ConsumerStatefulWidget {
  const NazdikwalaChatPanel({
    required this.conversationId,
    this.listCustomer,
    this.onBack,
    super.key,
  });

  final String conversationId;

  /// What the chat list knows, shown until the conversation has loaded.
  final NazdikwalaChatCustomer? listCustomer;

  /// Set when the chat list is hidden behind this panel.
  final VoidCallback? onBack;

  @override
  ConsumerState<NazdikwalaChatPanel> createState() =>
      _NazdikwalaChatPanelState();
}

class _NazdikwalaChatPanelState extends ConsumerState<NazdikwalaChatPanel> {
  final _text = TextEditingController();
  final _inputFocus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  NazdikwalaThreadNotifier get _thread =>
      ref.read(nazdikwalaThreadProvider(widget.conversationId).notifier);

  Future<void> _sendText() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    _text.clear();
    _inputFocus.requestFocus();
    final sent = await _thread.send(body: body);
    // Give the words back if they never left, unless more has been typed.
    if (!sent && mounted && _text.text.isEmpty) _text.text = body;
  }

  Future<void> _attachImage() async {
    final thread = _thread;
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (picked.isEmpty) return;
    final bytes = await picked.single.readAsBytes();
    if (!mounted) return;
    final problem = nazdikwalaChatImageType(bytes) == null
        ? 'Choose a PNG, JPG or WebP image.'
        : bytes.length > nazdikwalaMaxChatImageBytes
            ? 'The image must be 5 MB or smaller.'
            : null;
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(problem)),
      );
      return;
    }
    await thread.send(image: bytes);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(nazdikwalaThreadProvider(widget.conversationId));
    final customer = state.customer ?? widget.listCustomer;
    final subtitle = customer?.isOnline ?? false
        ? 'Online'
        : (customer?.orderNumber ?? '').isNotEmpty
            ? 'Order ${customer!.orderNumber}'
            : state.isLoading
                ? 'Loading…'
                : 'Customer chat';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          constraints: const BoxConstraints(minHeight: 60),
          decoration: const BoxDecoration(
            color: NazdikwalaChatColors.header,
            border: Border(
              bottom: BorderSide(color: NazdikwalaChatColors.border),
            ),
          ),
          child: Row(
            children: [
              if (widget.onBack != null) ...[
                IconButton(
                  tooltip: 'Back to chats',
                  onPressed: widget.onBack,
                  icon: const Icon(
                    LucideIcons.arrowLeft,
                    size: 22,
                    color: NazdikwalaChatColors.icon,
                  ),
                ),
                const SizedBox(width: 4),
              ],
              NazdikwalaChatAvatar(customer: customer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      customer?.name ?? 'Customer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.inter(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: NazdikwalaChatColors.text,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: AppTypography.inter(
                        fontSize: 13,
                        color: NazdikwalaChatColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (state.errorMessage != null)
          Container(
            color: const Color(0xFFFEF2F2),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              state.errorMessage!,
              style: AppTypography.inter(fontSize: 13, color: AppColors.error),
            ),
          ),
        Expanded(
          child: NazdikwalaChatWallpaper(
            child: state.isLoading && state.visibleMessages.isEmpty
                ? const _ChatSkeleton()
                : _MessageLog(
                    conversationId: widget.conversationId,
                    messages: state.visibleMessages,
                  ),
          ),
        ),
        _Composer(
          controller: _text,
          focusNode: _inputFocus,
          onSend: () => unawaited(_sendText()),
          onAttach: () => unawaited(_attachImage()),
        ),
      ],
    );
  }
}

/// The dotted paper behind the messages.
class NazdikwalaChatWallpaper extends StatelessWidget {
  const NazdikwalaChatWallpaper({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: NazdikwalaChatColors.wallpaper,
      child: CustomPaint(painter: const _DotPainter(), child: child),
    );
  }
}

class _DotPainter extends CustomPainter {
  const _DotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = NazdikwalaChatColors.wallpaperDot;
    for (var y = 11.0; y < size.height; y += 22) {
      for (var x = 11.0; x < size.width; x += 22) {
        canvas.drawCircle(Offset(x, y), 0.8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotPainter oldDelegate) => false;
}

class _MessageLog extends StatelessWidget {
  const _MessageLog({required this.conversationId, required this.messages});

  final String conversationId;
  final List<NazdikwalaChatMessage> messages;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 600;
        final share = constraints.maxWidth * (narrow ? 0.85 : 0.78);
        final maxBubble = share > 720 ? 720.0 : share;
        // Reversed so the view opens at, and follows, the newest message.
        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: messages.length,
          itemBuilder: (context, reversedIndex) {
            final index = messages.length - 1 - reversedIndex;
            final message = messages[index];
            final startsDay = index == 0 ||
                !isSameNazdikwalaChatDay(
                  messages[index - 1].createdAt,
                  message.createdAt,
                );
            return Column(
              key: ValueKey(message.id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (startsDay) _DayDivider(at: message.createdAt),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Align(
                    alignment: message.isFromShop
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: _Bubble(
                      conversationId: conversationId,
                      message: message,
                      maxWidth: maxBubble,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _DayDivider extends StatelessWidget {
  const _DayDivider({required this.at});

  final DateTime at;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 10, bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: NazdikwalaChatColors.dayPill,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          nazdikwalaChatDayLabel(at),
          style: AppTypography.inter(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: NazdikwalaChatColors.icon,
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.conversationId,
    required this.message,
    required this.maxWidth,
  });

  final String conversationId;
  final NazdikwalaChatMessage message;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final assetId = message.imageAssetId;
    final pending = message.pendingImage;
    return Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: message.isFromShop
            ? NazdikwalaChatColors.bubbleOut
            : NazdikwalaChatColors.bubbleIn,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x210B141A),
            offset: Offset(0, 1),
            blurRadius: 0.5,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              if (message.body.isNotEmpty)
                SelectableText(
                  message.body,
                  style: AppTypography.inter(
                    fontSize: 14,
                    height: 1.3,
                    color: NazdikwalaChatColors.text,
                  ),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    message.timeLabel,
                    style: AppTypography.inter(
                      fontSize: 11,
                      color: NazdikwalaChatColors.muted,
                    ),
                  ),
                  if (message.isFromShop) ...[
                    const SizedBox(width: 4),
                    Icon(
                      message.isRead
                          ? LucideIcons.checkCheck
                          : LucideIcons.check,
                      size: 14,
                      semanticLabel: message.isRead ? 'Seen' : 'Delivered',
                      color: message.isRead
                          ? NazdikwalaChatColors.readTicks
                          : NazdikwalaChatColors.muted,
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (pending != null)
            _ChatImage(bytes: pending)
          else if (assetId != null)
            _RemoteChatImage(
              conversationId: conversationId,
              assetId: assetId,
            ),
        ],
      ),
    );
  }
}

class _RemoteChatImage extends ConsumerWidget {
  const _RemoteChatImage({
    required this.conversationId,
    required this.assetId,
  });

  final String conversationId;
  final String assetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = nazdikwalaChatImageProvider(
      (conversationId: conversationId, assetId: assetId),
    );
    return ref.watch(provider).when(
          loading: () => const SizedBox(
            width: 280,
            height: 160,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (_, _) => TextButton.icon(
            onPressed: () => ref.invalidate(provider),
            icon: const Icon(LucideIcons.refreshCw, size: 14),
            label: const Text('Load photo'),
          ),
          data: (bytes) => _ChatImage(bytes: bytes),
        );
  }
}

class _ChatImage extends StatelessWidget {
  const _ChatImage({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: GestureDetector(
        onTap: () => unawaited(
          showDialog<void>(
            context: context,
            builder: (_) => Dialog(
              child: InteractiveViewer(child: Image.memory(bytes)),
            ),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280, maxHeight: 320),
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) =>
                  const Text('This photo cannot be displayed.'),
            ),
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.onSend,
    required this.onAttach,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSend;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
      borderSide: BorderSide.none,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: NazdikwalaChatColors.header,
        border: Border(top: BorderSide(color: NazdikwalaChatColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Attach image',
            onPressed: onAttach,
            icon: const Icon(
              LucideIcons.paperclip,
              size: 22,
              color: NazdikwalaChatColors.icon,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              maxLength: 2000,
              textInputAction: TextInputAction.send,
              // Keeps the cursor in the box after Enter.
              onEditingComplete: onSend,
              style: AppTypography.inter(fontSize: 15),
              decoration: const InputDecoration(
                isDense: true,
                filled: true,
                fillColor: NazdikwalaChatColors.surface,
                hintText: 'Type a message',
                counterText: '',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                border: border,
                enabledBorder: border,
                focusedBorder: border,
              ),
            ),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => IconButton(
              tooltip: 'Send message',
              onPressed: value.text.trim().isEmpty ? null : onSend,
              style: IconButton.styleFrom(
                fixedSize: const Size(42, 42),
                backgroundColor: NazdikwalaChatColors.accent,
                disabledBackgroundColor: NazdikwalaChatColors.accent.withValues(
                  alpha: 0.45,
                ),
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white,
              ),
              icon: const Icon(LucideIcons.send, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatSkeleton extends StatelessWidget {
  const _ChatSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget bubble(Alignment alignment, double width, double height) => Align(
          alignment: alignment,
          child: Container(
            width: width,
            height: height,
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        children: [
          bubble(Alignment.centerLeft, 300, 52),
          bubble(Alignment.centerLeft, 220, 40),
          bubble(Alignment.centerRight, 300, 52),
          bubble(Alignment.centerRight, 220, 40),
        ],
      ),
    );
  }
}
