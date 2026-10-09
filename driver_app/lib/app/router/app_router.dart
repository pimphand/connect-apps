import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/google_sign_in_service.dart';
import '../../core/models/models.dart';
import '../../core/theme/app_theme.dart';
import '../../features/active_order/presentation/active_order_screen.dart';
import '../../features/auth/data/auth_controller.dart';
import '../../features/auth/presentation/account_status_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/chat/presentation/chat_screen.dart';
import '../../features/history/presentation/history_detail_screen.dart';
import '../../features/history/presentation/history_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/wallet/presentation/topup_history_screen.dart';
import '../../features/wallet/presentation/topup_screen.dart';
import '../../features/wallet/presentation/wallet_screen.dart';
import 'main_navigation_shell.dart';

/// Path rute aplikasi driver (§16 `docs/flutter_driver_app_prompt.md`).
///
/// Semua string rute dikumpulkan di sini supaya tidak ada layar yang menulis `/active-order/`
/// sendiri-sendiri lalu berbeda satu karakter dari yang lain.
abstract final class AppRoutes {
  /// Pengecekan sesi; layar pertama yang tampil sebelum status auth diketahui.
  static const splash = '/splash';
  static const login = '/login';

  /// Pendaftaran mandiri driver (dibuka dari layar masuk).
  static const register = '/register';

  /// Pendaftaran sebagai **kelanjutan masuk Google** (`GOOGLE_PROFILE_REQUIRED`): akun
  /// Google-nya sudah ada, tetapi data kendaraannya belum — formulirnya layar yang sama
  /// dengan [register], hanya isinya yang dibawa lewat `extra`.
  static const registerGoogle = '/register/google';

  /// Beranda (peta + tawaran) — tab pertama dan satu-satunya rute puncak shell.
  static const home = '/';

  /// Akun belum diverifikasi admin: driver boleh masuk, tetapi belum boleh Online.
  static const pending = '/pending';

  /// Akun ditangguhkan di tengah sesi. Login baru sudah ditolak server
  /// (`DRIVER_SUSPENDED`), jadi layar ini hanya untuk sesi yang berubah status.
  static const suspended = '/suspended';

  static const history = '/history';
  static String historyDetail(String id) => '/history/$id';

  static const profile = '/profile';
  static const settings = '/settings';

  /// Dompet driver: saldo + mutasi. Dibuka dari beranda dan dari Profil.
  static const wallet = '/wallet';

  /// Top up saldo; dibuka di atas dompet supaya kembali dari pembayaran mendarat di dompet.
  static const walletTopUp = '/wallet/topup';

  /// Riwayat top up; dibuka dari tombol riwayat di layar top up dan dompet.
  static const walletTopUpHistory = '/wallet/topup/history';

  static String activeOrder(String id) => '/active-order/$id';
  static String orderChat(String id) => '/order/$id/chat';
}

/// Referensi router aktif untuk navigasi dari **luar** pohon widget.
///
/// Ketukan notifikasi datang lewat callback plugin (lihat `core/notifications/push_notifications.dart`),
/// bukan dari sebuah widget, jadi ia tidak punya `BuildContext`. Menyimpan satu referensi di
/// sini lebih sederhana daripada menitipkan router ke lapisan notifikasi — dan router tetap
/// dibangun satu kali saja (`appRouterProvider`), sehingga tidak ada instance kedua yang bisa
/// berbeda riwayat navigasinya.
class AppRouting {
  AppRouting._();

  static GoRouter? router;
}

/// Menyambungkan perubahan state auth ke go_router supaya redirect langsung jalan.
///
/// Router **tidak** dibangun ulang saat state auth berubah (itu akan membuang riwayat
/// navigasi); `refreshListenable` inilah yang memicu evaluasi `redirect` ulang.
class _AuthListenable extends ChangeNotifier {
  _AuthListenable(AuthState initial) : _state = initial;

  AuthState _state;

  AuthState get state => _state;

  set state(AuthState value) {
    if (identical(value, _state)) return;
    _state = value;
    notifyListeners();
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = _AuthListenable(ref.read(authControllerProvider));
  ref.listen<AuthState>(authControllerProvider, (_, next) => auth.state = next);
  ref.onDispose(auth.dispose);

  return _buildRouter(auth);
});

GoRouter _buildRouter(_AuthListenable auth) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: auth,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final status = auth.state;

      // 1. Sesi belum diketahui → tahan di splash. Mengarahkan ke login sebelum token
      //    dibaca akan membuat driver yang sudah masuk melihat layar login sekejap.
      if (status is AuthRestoring) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      // 2. Belum masuk → hanya layar login/daftar yang boleh dibuka.
      if (status is! AuthSignedIn) {
        const signedOutRoutes = {
          AppRoutes.login,
          AppRoutes.register,
          AppRoutes.registerGoogle,
        };
        return signedOutRoutes.contains(location) ? null : AppRoutes.login;
      }

      // 3. Sudah masuk. Dua keadaan akun yang membelokkan seluruh navigasi:
      //    `pending` boleh memakai aplikasi sebatas layar menunggu verifikasi, dan
      //    `suspended` tidak boleh ke mana-mana selain layar keterangan + keluar.
      return switch (status.driver.profile.status) {
        DriverAccountStatus.suspended => location == AppRoutes.suspended
            ? null
            : AppRoutes.suspended,
        DriverAccountStatus.pending => location == AppRoutes.pending
            ? null
            : AppRoutes.pending,
        DriverAccountStatus.active =>
          // Akun aktif tidak perlu lagi berada di splash/pending/login/register.
          const {
                AppRoutes.splash,
                AppRoutes.login,
                AppRoutes.register,
                AppRoutes.registerGoogle,
                AppRoutes.pending,
                AppRoutes.suspended,
              }.contains(location)
              ? AppRoutes.home
              : null,
      };
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const _SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.registerGoogle,
        builder: (context, state) => RegisterScreen(
          // `extra` hanya berisi hasil masuk Google; selain itu formulirnya pendaftaran biasa.
          google: state.extra is GoogleSignInResult
              ? state.extra as GoogleSignInResult
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.pending,
        builder: (context, state) =>
            const AccountStatusScreen(status: DriverAccountStatus.pending),
      ),
      GoRoute(
        path: AppRoutes.suspended,
        builder: (context, state) =>
            const AccountStatusScreen(status: DriverAccountStatus.suspended),
      ),

      // Shell beranda: bottom navigation 3 tab (Beranda / Riwayat / Profil).
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainNavigationShell(navigationShell: navigationShell),
        branches: [
          // Tab 0: Beranda — peta + tawaran order.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          // Tab 1: Riwayat.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.history,
                builder: (context, state) => const HistoryScreen(),
              ),
            ],
          ),
          // Tab 2: Profil.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // Di bawah ini semua halaman penuh (tanpa bottom navigation), dibuka dengan `push`
      // dari tab yang memicunya.

      // Detail riwayat: order + timeline. Rutenya di luar shell supaya layarnya penuh dan
      // tombol kembali mengembalikan ke daftar pada tab Riwayat.
      GoRoute(
        path: '/history/:orderId',
        builder: (context, state) =>
            HistoryDetailScreen(orderId: state.pathParameters['orderId'] ?? ''),
      ),

      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),

      // Dompet & top up dibuka penuh di atas shell: keduanya punya alurnya sendiri
      // (angka saldo, lalu halaman pembayaran di luar aplikasi) yang tidak cocok
      // berbagi layar dengan peta dan panel tawaran.
      GoRoute(
        path: AppRoutes.wallet,
        builder: (context, state) => const WalletScreen(),
      ),
      GoRoute(
        path: AppRoutes.walletTopUp,
        builder: (context, state) => const TopUpScreen(),
      ),
      GoRoute(
        path: AppRoutes.walletTopUpHistory,
        builder: (context, state) => const TopUpHistoryScreen(),
      ),

      // Order aktif — 3 fase. Karena layarnya milik perjalanan yang berjalan, ia dibuka
      // penuh dan tidak boleh di-`pop` kembali ke beranda tanpa sengaja; tombol kembali
      // mengarah ke beranda (§10.4).
      GoRoute(
        path: '/active-order/:orderId',
        builder: (context, state) =>
            ActiveOrderScreen(orderId: state.pathParameters['orderId'] ?? ''),
      ),

      // Chat dibuka **di atas** order aktif supaya peta & status tetap hidup di belakang
      // dan kanal order-nya sama (lihat `orderRealtimeProvider`) — tidak ada koneksi kedua.
      GoRoute(
        path: '/order/:orderId/chat',
        builder: (context, state) =>
            ChatScreen(orderId: state.pathParameters['orderId'] ?? ''),
      ),
    ],
  );
}

/// Ditampilkan selama sesi dipulihkan dari secure storage — mencegah layar login
/// berkedip untuk driver yang sebenarnya sudah masuk.
class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Logo Connect (bukan ikon bawaan Material): layar ini adalah kesan pertama
            // aplikasi, jadi yang tampil harus identitas brand-nya sendiri.
            Image.asset(
              'assets/images/logo.png',
              width: 220,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 28),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
