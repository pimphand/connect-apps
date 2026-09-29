import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/api_models.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../data/chat_data.dart';

/// Layar chat penumpang ↔ driver untuk satu order (`docs/chat_api.md`).
///
/// Tiga hal yang membentuk layar ini:
///
/// 1. **Snapshot sekali saat dibuka** (`GET /orders/{id}/messages`) — panggilan itu juga
///    menandai pesan driver sebagai sudah dibaca di server, jadi tidak ada aksi terpisah.
/// 2. **Sisanya dari kanal** — `chat.message` dan `chat.read` datang lewat socket order yang
///    sama dengan pelacakan. Tidak ada timer pembaca di layar ini.
/// 3. **Kotak pesan mengikuti aturan server**: belum ada driver → belum ada lawan bicara;
///    perjalanan selesai → percakapan baca-saja (riwayatnya tetap bisa dibaca).
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  /// Jumlah pesan pada frame sebelumnya — dipakai untuk menggulir ke bawah hanya saat
  /// ada pesan baru, bukan setiap layar digambar ulang.
  int _renderedCount = 0;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  ChatController get _controller => ref.read(chatProvider(widget.orderId).notifier);

  Future<void> _send() async {
    if (_input.text.trim().isEmpty) return;

    final sent = await _controller.send(_input.text);
    if (!mounted || !sent) return;

    _input.clear();
  }

  void _scrollToLatest() {
    if (!_scroll.hasClients) return;

    _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatProvider(widget.orderId));
    final closedReason = state.closedReason;

    // Pesan baru (dari kirim sendiri maupun dari kanal) → gulir ke bawah.
    if (state.messages.length != _renderedCount) {
      _renderedCount = state.messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToLatest();
      });
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              state.driverName ?? 'Chat',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            Text(
              _subtitle(state),
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.lg),
            child: Center(child: RealtimeBadge(connection: state.connection)),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(child: _messageArea(state)),

          if (state.errorMessage != null && state.messages.isNotEmpty)
            _InlineError(message: state.errorMessage!),

          if (closedReason != null)
            _ClosedNotice(reason: closedReason)
          else
            _composer(state),
        ],
      ),
    );
  }

  String _subtitle(ChatState state) {
    final plate = state.driverPlate;
    if (plate != null && plate.isNotEmpty) return plate;

    return state.order?.code ?? widget.orderId;
  }

  Widget _messageArea(ChatState state) {
    if (state.loading && state.messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.messages.isEmpty) {
      if (state.errorMessage != null) {
        return ErrorState(message: state.errorMessage!, onRetry: _controller.retry);
      }

      return const EmptyState(
        title: 'Belum ada pesan',
        message: 'Mulai percakapan soal titik jemput atau instruksi tambahan.',
        icon: Icons.chat_bubble_outline,
      );
    }

    final showOlderButton = state.hasMoreOlder;

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      itemCount: state.messages.length + (showOlderButton ? 1 : 0),
      itemBuilder: (context, index) {
        if (showOlderButton && index == 0) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: TextButton(
                onPressed: state.loadingOlder ? null : _controller.loadOlder,
                child: Text(state.loadingOlder ? 'Memuat…' : 'Muat pesan lama'),
              ),
            ),
          );
        }

        final message = state.messages[index - (showOlderButton ? 1 : 0)];

        return _MessageBubble(
          message: message,
          // Sudut pandang layar ini: pesan penumpang = pesan saya. Yang menentukan adalah
          // `sender_role` dari server, bukan perbandingan id (realm token berbeda).
          mine: message.senderRole == ChatSenderRole.customer,
        );
      },
    );
  }

  Widget _composer(ChatState state) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                maxLength: chatMessageMaxLength,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Tulis pesan…',
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            IconButton.filled(
              onPressed: state.sending ? null : _send,
              tooltip: 'Kirim',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.border,
                minimumSize: const Size(48, 48),
              ),
              icon: state.sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

/// Satu gelembung pesan; pesan sendiri rata kanan dengan centang "dibaca".
class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.mine});

  final ApiChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final read = message.readAt != null;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: mine ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(AppRadius.md),
            topRight: const Radius.circular(AppRadius.md),
            // Sudut dekat pengirim dibuat lebih tajam supaya arah percakapan terbaca
            // tanpa harus melihat perataan saja.
            bottomLeft: Radius.circular(mine ? AppRadius.md : AppRadius.sm),
            bottomRight: Radius.circular(mine ? AppRadius.sm : AppRadius.md),
          ),
          border: mine ? null : Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!mine && message.senderName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  message.senderName,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            Text(
              message.body,
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                color: mine ? Colors.white : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatClock(message.createdAt),
                  style: TextStyle(
                    fontSize: 10,
                    color: mine ? Colors.white70 : AppColors.textSecondary,
                  ),
                ),
                if (mine) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    read ? Icons.done_all : Icons.done,
                    size: 13,
                    color: read ? Colors.white : Colors.white70,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Percakapan baca-saja: belum ada driver, atau perjalanan sudah berakhir.
class _ClosedNotice extends StatelessWidget {
  const _ClosedNotice({required this.reason});

  final String reason;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.lg),
        color: AppColors.primaryLight,
        child: Row(
          children: [
            const Icon(Icons.lock_outline, size: 16, color: AppColors.primaryDark),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                reason,
                style: const TextStyle(fontSize: 12, color: AppColors.primaryDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      color: AppColors.error.withValues(alpha: 0.08),
      child: Text(
        message,
        style: const TextStyle(fontSize: 12, color: AppColors.error),
      ),
    );
  }
}
