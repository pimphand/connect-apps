import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/media/chat_image.dart';
import '../../../core/models/api_models.dart';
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
///
/// Gambar dikirim lewat tombol lampiran, dan **diompres di perangkat lebih dulu**
/// (`core/media/chat_image.dart`) supaya unggahannya kecil — lihat docs/chat_api.md untuk
/// alasan lengkap kenapa kompresinya di klien, bukan di server.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  /// Jumlah baris pada frame sebelumnya — dipakai untuk menggulir ke bawah hanya saat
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

  /// Galeri atau kamera, lalu kirim.
  ///
  /// Kegagalan yang bisa dijelaskan pengguna (berkasnya tidak bisa dikompres) tampil sebagai
  /// snackbar; kegagalan pengiriman ditangani controller dan muncul di atas kotak pesan.
  Future<void> _sendImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari galeri'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ambil foto'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (source == null || !mounted) return;

    try {
      // `null` = pemilih berkas dibatalkan; bukan kegagalan, jadi tidak ada yang ditampilkan.
      final picked = await pickChatImage(source);
      if (picked == null || !mounted) return;

      await _controller.sendImage(picked);
    } on ChatImageException catch (error) {
      if (!mounted) return;
      _showNotice(error.message);
    } catch (_) {
      // Kegagalan pemilih berkas sendiri (izin ditolak, kamera tidak tersedia). Pesannya
      // berbeda-beda antar platform, jadi yang ditampilkan cukup satu kalimat yang pasti benar.
      if (!mounted) return;
      _showNotice('Gambar tidak bisa diambil dari perangkat ini.');
    }
  }

  void _showNotice(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _scrollToLatest() {
    if (!_scroll.hasClients) return;

    _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatProvider(widget.orderId));
    final closedReason = state.closedReason;

    // Pesan baru (dari kirim sendiri maupun dari kanal) → gulir ke bawah. Pratinjau gambar
    // yang baru dipilih juga dihitung sebagai satu baris, supaya langsung terlihat.
    final renderedCount = state.messages.length + (state.pendingImage == null ? 0 : 1);

    if (renderedCount != _renderedCount) {
      _renderedCount = renderedCount;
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
              // Sisi driver: lawan bicaranya adalah penumpang, jadi namanya itu yang
              // ditampilkan di header — bukan nama driver sendiri.
              state.customerName ?? 'Penumpang',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            Text(
              _subtitle(state),
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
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
    final order = state.order;
    if (order == null) return widget.orderId;

    // Baris kedua memuat konteks percakapan: kode order dan titik jemputnya, supaya
    // pesan soal "saya di depan gedung mana" bisa dicocokkan tanpa keluar dari layar ini.
    final pickup = order.pickup.address;
    return pickup.isEmpty ? order.code : '${order.code} · $pickup';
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
    final pending = state.pendingImage;
    final leadingCount = showOlderButton ? 1 : 0;
    final itemCount = state.messages.length + leadingCount + (pending == null ? 0 : 1);

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      itemCount: itemCount,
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

        if (pending != null && index == itemCount - 1) {
          return _PendingImageBubble(bytes: pending);
        }

        final message = state.messages[index - leadingCount];

        return _MessageBubble(
          message: message,
          // Sudut pandang layar ini: peran aplikasi adalah `driver`, jadi pesan yang
          // berperan driver itulah milikku. Yang menentukan `sender_role` dari server,
          // bukan perbandingan id (realm token driver dan penumpang berbeda).
          mine: message.senderRole == chatMyRole,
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
            IconButton(
              onPressed: state.sending ? null : _sendImage,
              tooltip: 'Kirim gambar',
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 24),
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: AppSpacing.xs),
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

/// Isi gambar satu pesan: pratinjau yang bisa diketuk, atau alasan ia tidak bisa dimuat.
///
/// Bentuk URL yang datang dari server — absolut ke bucket publik atau relatif ke API —
/// diselesaikan `chatImageRequest`, termasuk jalur cadangannya, jadi layar ini tidak perlu
/// tahu sedang dev, produksi, atau host publiknya sedang tidak bisa dibuka.
class _ChatImageContent extends ConsumerWidget {
  const _ChatImageContent({required this.message, required this.onTap});

  final ApiChatMessage message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final image = message.image!;
    final inline = chatImageInlineBytes(image.url);
    final request = ref.watch(chatImageRequestProvider)(message);

    final Widget picture = inline != null
        ? Image.memory(inline, fit: BoxFit.cover, gaplessPlayback: true)
        : _ChatNetworkImage(request: request);

    // Dimensi asli dilaporkan server (dibaca dari header berkasnya), jadi ruangnya sudah
    // benar sebelum gambarnya selesai diunduh — gelembung tidak melompat setelah muncul.
    final hasSize = image.width > 0 && image.height > 0;

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 280),
          child: hasSize
              ? AspectRatio(aspectRatio: image.width / image.height, child: picture)
              : SizedBox(width: 220, height: 160, child: picture),
        ),
      ),
    );
  }
}

/// Gambar jaringan untuk satu pesan, dengan **satu percobaan cadangan**.
///
/// Percobaan pertama selalu URL yang dikirim server (bucket publik/CDN). Kalau gagal, gambar
/// dicoba sekali lagi lewat endpoint Worker — yang menyajikan objek yang sama dan hidup di host
/// yang sama dengan API, jadi selama aplikasi bisa memuat data ia juga bisa memuat gambarnya.
/// Tanpa jalur kedua ini, satu host publik yang tidak terjangkau dari perangkat membuat semua
/// gambar chat jadi kotak "Gagal dimuat" walau berkasnya baik-baik saja.
class _ChatNetworkImage extends StatefulWidget {
  const _ChatNetworkImage({
    required this.request,
    this.fit = BoxFit.cover,
    this.errorBuilder,
  });

  final ChatImageRequest request;
  final BoxFit fit;

  /// Ditampilkan kalau kedua percobaan gagal; `null` = pakai tampilan bawaan.
  final WidgetBuilder? errorBuilder;

  @override
  State<_ChatNetworkImage> createState() => _ChatNetworkImageState();
}

class _ChatNetworkImageState extends State<_ChatNetworkImage> {
  bool _usingFallback = false;

  @override
  void didUpdateWidget(covariant _ChatNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Pesan berbeda (atau URL-nya berubah) → mulai lagi dari percobaan pertama.
    if (oldWidget.request.url != widget.request.url) _usingFallback = false;
  }

  @override
  Widget build(BuildContext context) {
    final fallback = widget.request.fallbackUrl;
    final usingFallback = _usingFallback && fallback != null;

    return Image.network(
      usingFallback ? fallback : widget.request.url,
      headers: usingFallback ? widget.request.fallbackHeaders : widget.request.headers,
      fit: widget.fit,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : const _ImagePlaceholder(),
      errorBuilder: (context, error, stackTrace) {
        if (!usingFallback && fallback != null) {
          // Pindah ke jalur cadangan dijadwalkan **setelah** frame ini: `errorBuilder`
          // dipanggil saat build, dan `setState` di tengah build akan melempar.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _usingFallback = true);
          });
          return const _ImagePlaceholder();
        }

        return widget.errorBuilder?.call(context) ?? const _ImageBroken();
      },
    );
  }
}

/// Pratinjau gambar yang sedang diunggah: gambar yang dipilih + penanda bahwa masih dikirim.
class _PendingImageBubble extends StatelessWidget {
  const _PendingImageBubble({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        padding: const EdgeInsets.all(AppSpacing.xs),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Opacity(
                opacity: 0.6,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: Image.memory(bytes, fit: BoxFit.cover),
                ),
              ),
            ),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.border,
      alignment: Alignment.center,
      child: const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textSecondary),
      ),
    );
  }
}

class _ImageBroken extends StatelessWidget {
  const _ImageBroken();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.border,
      alignment: Alignment.center,
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, size: 22, color: AppColors.textSecondary),
          SizedBox(height: AppSpacing.xs),
          Text(
            'Gambar tidak bisa dimuat',
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// Gambar satu pesan dalam ukuran penuh, bisa dicubit untuk diperbesar.
class ChatImageViewerScreen extends ConsumerWidget {
  const ChatImageViewerScreen({super.key, required this.message});

  final ApiChatMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inline = chatImageInlineBytes(message.image!.url);
    final request = ref.watch(chatImageRequestProvider)(message);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Gambar', style: TextStyle(fontSize: 15)),
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: inline != null
              ? Image.memory(inline)
              : _ChatNetworkImage(
                  request: request,
                  fit: BoxFit.contain,
                  errorBuilder: (context) => const Text(
                    'Gambar tidak bisa dimuat.',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Satu gelembung pesan; pesan sendiri rata kanan dengan centang "dibaca".
class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({required this.message, required this.mine});

  final ApiChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = message.readAt != null;
    final image = message.image;

    // Pesan bergambar memakai gelembung sebagai bingkai, jadi paddingnya seragam kecil;
    // keterangan waktu di bawahnya digeser masuk supaya tidak menempel ke tepi gambar.
    final bubblePadding = image == null
        ? const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          )
        : const EdgeInsets.all(AppSpacing.xs);

    final metaColor = mine ? Colors.white70 : AppColors.textSecondary;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        padding: bubblePadding,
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
          mainAxisSize: MainAxisSize.min,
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
            if (image != null)
              _ChatImageContent(
                message: message,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChatImageViewerScreen(message: message),
                  ),
                ),
              ),
            if (message.body.isNotEmpty)
              Padding(
                padding: image == null
                    ? EdgeInsets.zero
                    : const EdgeInsets.fromLTRB(
                        AppSpacing.sm,
                        AppSpacing.sm,
                        AppSpacing.sm,
                        0,
                      ),
                child: Text(
                  message.body,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: mine ? Colors.white : AppColors.textPrimary,
                  ),
                ),
              ),
            Padding(
              padding: image == null
                  ? const EdgeInsets.only(top: AppSpacing.xs)
                  : const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      AppSpacing.xs,
                      AppSpacing.sm,
                      AppSpacing.xs,
                    ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatClock(message.createdAt),
                    style: TextStyle(fontSize: 10, color: metaColor),
                  ),
                  if (mine) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Icon(
                      read ? Icons.done_all : Icons.done,
                      size: 13,
                      color: read ? Colors.white : metaColor,
                    ),
                  ],
                ],
              ),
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
