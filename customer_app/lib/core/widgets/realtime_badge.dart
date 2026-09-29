import 'package:flutter/material.dart';

import '../realtime/realtime_service.dart';
import '../theme/app_theme.dart';

/// Menandai keadaan kanal WebSocket layar ini.
///
/// Pengguna tidak perlu tahu detailnya, tapi indikator ini penting saat pengembangan: kalau
/// selalu "Terputus", socket-nya tidak pernah tersambung. Tidak ada mode "polling" lagi —
/// pembaruan hanya datang dari kanal.
class RealtimeBadge extends StatelessWidget {
  const RealtimeBadge({super.key, required this.connection});

  final RealtimeConnectionState connection;

  @override
  Widget build(BuildContext context) {
    final (label, icon) = switch (connection) {
      RealtimeConnectionState.connected => ('Realtime', Icons.bolt),
      RealtimeConnectionState.connecting => ('Menyambung', Icons.sync),
      RealtimeConnectionState.reconnecting => ('Menyambung ulang', Icons.sync_problem),
      RealtimeConnectionState.disconnected => ('Terputus', Icons.sync_disabled),
      RealtimeConnectionState.idle => ('Belum tersambung', Icons.schedule),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 10, color: Colors.white)),
        ],
      ),
    );
  }
}
