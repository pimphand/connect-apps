import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/api_models.dart';
import '../../core/models/models.dart';
import '../../core/repositories/booking_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../features/activity/presentation/activity_screen.dart';
import '../../features/activity/presentation/order_detail_screen.dart';
import '../../features/auth/data/auth_controller.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/booking/presentation/booking_screen.dart';
import '../../features/chat/presentation/chat_screen.dart';
import '../../features/driver_tracking/presentation/driver_tracking_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/order/data/order_tracking_data.dart';
import '../../features/order/presentation/searching_driver_screen.dart';
import '../../features/profile/presentation/about_screen.dart';
import '../../features/profile/presentation/help_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/saved_addresses_screen.dart';
import '../../features/promo/presentation/promo_screen.dart';
import '../../features/wallet/presentation/topup_history_screen.dart';
import '../../features/wallet/presentation/topup_screen.dart';
import '../../features/wallet/presentation/wallet_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import 'main_navigation_shell.dart';

/// Centralized route paths to avoid string typos across the app.
abstract final class AppRoutes {
  static const splash = '/';
  static const login = '/login';
  static const register = '/register';
  static const home = '/home';
  static const booking = '/booking';
  static String order(String id) => '/order/$id';
  static String orderSearching(String id) => '/order/$id/searching';
  static String orderDriver(String id) => '/order/$id/driver';
  static String orderChat(String id) => '/order/$id/chat';
  static const activity = '/activity';
  static String activityDetail(String id) => '/activity/$id';
  static const promo = '/promo';
  static const settings = '/settings';
  static const profile = '/profile';
  static const savedAddresses = '/saved-addresses';
  static const help = '/help';
  static const about = '/about';
  static const topUp = '/topup';
  static const topUpHistory = '/topup/history';
  static const wallet = '/wallet';
}

/// Rute yang tepat untuk membuka kembali order yang masih berlangsung.
///
/// Order yang belum punya driver dibuka di layar pencarian — layar itu sendiri yang
/// berpindah ke peta pelacakan begitu driver menerima order. Order setelah
/// `driver_assigned` langsung dibuka di peta pelacakan.
String activeOrderRoute(ApiOrder order) =>
    order.status == OrderStatus.pending || order.status == OrderStatus.searchingDriver
        ? AppRoutes.orderSearching(order.id)
        : AppRoutes.orderDriver(order.id);

/// Arguments passed to the booking page.
class BookingArguments {
  const BookingArguments({required this.serviceId, this.destination});

  final String serviceId;

  /// Terisi saat pengguna memilih dari "Lokasi Tersimpan" di beranda.
  final ApiLocation? destination;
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

/// Transisi baku layar penuh: geser 25% ke kiri + fade, `AppDuration.base` (250 ms).
///
/// Satu-satunya tempat transisi rute dibuat — lihat `docs/customer_app_redesign.md` §5.1.
/// Pengguna reduce-motion mendapat durasi nol (langsung ganti, tanpa animasi).
CustomTransitionPage<T> _fullScreenPage<T>(
  BuildContext context,
  GoRouterState state, {
  required Widget child,
}) {
  final duration = AppMotion.of(context, AppDuration.base);
  return CustomTransitionPage<T>(
    key: state.pageKey,
    transitionDuration: duration,
    reverseTransitionDuration: AppMotion.of(context, AppDuration.fast),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: AppCurve.standard,
        reverseCurve: AppCurve.exit,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.25, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
    child: child,
  );
}

/// Returns the active route graph for the app.
///
/// Router **tidak** dibangun ulang setiap state auth berubah (itu akan membuang
/// riwayat navigasi); sebagai gantinya `redirect` + `refreshListenable` dipakai.
final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = _AuthListenable(ref.read(authControllerProvider));
  ref.listen<AuthState>(authControllerProvider, (_, next) => auth.state = next);
  ref.onDispose(auth.dispose);

  final router = _buildRouter(auth);
  _recoverActiveOrderOnStart(ref, router, ref.read(authControllerProvider));
  return router;
});

/// Order yang masih berlangsung dibuka kembali **otomatis** saat aplikasi menyala —
/// aturan §37.17 dokumen spesifikasi ("Active order harus dapat dipulihkan setelah
/// aplikasi restart").
///
/// Kenapa ini perlu: server hanya mengizinkan satu order berjalan per penumpang
/// (`ACTIVE_ORDER_EXISTS`), jadi penumpang yang menutup aplikasi di tengah perjalanan
/// tetap terkunci pada order itu — tanpa pemulihan, aplikasi membukanya kembali ke
/// beranda seolah tidak sedang memesan, dan ia harus mencari jalan sendiri lewat
/// riwayat. Jalurnya sama dengan tombol banner di lembar pesan ([activeOrderRoute]):
/// belum ada driver → layar pencarian, sudah ada → peta pelacakan.
///
/// Tiga penjaga supaya pemulihan ini tidak pernah merepotkan:
///
/// 1. **Sekali saja** per pembangunan router — bukan setiap beranda tampil;
/// 2. hanya berjalan bila pengguna **masih di layar awal** (beranda/splash) ketika
///    jawaban server tiba — kalau selagi menunggu ia sudah membuka layar lain,
///    menariknya ke pelacakan justru membingungkan;
/// 3. kegagalan jaringan diabaikan dengan tenang: beranda tetap dipakai, dan
///    banner "pesanan berjalan" di lembar pesan tetap menjadi jalan cadangan.
void _recoverActiveOrderOnStart(
  Ref ref,
  GoRouter router,
  AuthState initial,
) {
  var attempted = false;

  Future<void> recover() async {
    if (attempted) return;
    attempted = true;

    final ApiOrder? order;
    try {
      final page = await ref.read(bookingRepositoryProvider).getOrderHistory(limit: 20);
      order = firstOngoingOrder(page.items);
    } catch (_) {
      // Pemulihan adalah kenyamanan, bukan keharusan — beranda tetap layak dipakai.
      return;
    }

    if (order == null) return;

    // Pengguna sudah memilih layar lain selagi menunggu → jangan menariknya paksa.
    // `matches.last` dipakai, bukan `uri`: dengan navigasi dorong (push) — Promo,
    // Profil, alamat tersimpan — `uri` bisa masih menunjuk lokasi deklaratif
    // (beranda), padahal layar yang tampil di atasnya sudah layar lain.
    final matches = router.routerDelegate.currentConfiguration.matches;
    final location =
        matches.isEmpty ? AppRoutes.splash : matches.last.matchedLocation;
    if (location != AppRoutes.splash && location != AppRoutes.home) return;

    router.go(activeOrderRoute(order));
  }

  // Navigasi baru sah setelah router terpasang di pohon widget; frame pertama adalah
  // saat paling awal halaman beranda benar-benar tampil.
  void schedule() {
    WidgetsBinding.instance.addPostFrameCallback((_) => recover());
  }

  if (initial is AuthSignedIn) {
    schedule();
  } else {
    // Pengguna baru masuk sesudah itu (login/daftar) — aturan yang sama berlaku:
    // sesi yang terbentuk bisa saja sudah memiliki order berjalan.
    ref.listen<AuthState>(authControllerProvider, (_, next) {
      if (next is AuthSignedIn) schedule();
    });
  }
}

GoRouter _buildRouter(_AuthListenable auth) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: auth,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final status = auth.state;

      if (status is AuthRestoring) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      final signedIn = status is AuthSignedIn;
      if (!signedIn) {
        // Pengguna yang belum masuk boleh berada di layar masuk **atau** daftar.
        final isAuthRoute =
            location == AppRoutes.login || location == AppRoutes.register;
        return isAuthRoute ? null : AppRoutes.login;
      }

      if (location == AppRoutes.login ||
          location == AppRoutes.register ||
          location == AppRoutes.splash) {
        return AppRoutes.home;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const _SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const LoginScreen()),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const RegisterScreen()),
      ),

      // Shell route for bottom navigation.
      //
      // Pergantian cabang memakai IndexedStack: tampilan **langsung** berganti tanpa
      // geser (aturan "tab = tempat, bukan tumpukan" di docs/customer_app_redesign.md
      // §5.1). Transisi kustom hanya untuk layar penuh di luar shell.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainNavigationShell(navigationShell: navigationShell);
        },
        branches: [
          // Urutan cabang = urutan tab pada gambar referensi beranda
          // (`docs/customer_app_redesign.md` §6.1.E):
          // Beranda · Aktivitas · Dompet · Pengaturan.
          // Promo bukan tab lagi (12 Okt 2026) — ia kini layar penuh di luar
          // shell yang dibuka dari grid/pintasan beranda, seperti Profil.
          // Branch 0: Home
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          // Branch 1: Activity
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.activity,
                builder: (context, state) => const ActivityScreen(),
              ),
            ],
          ),
          // Branch 2: Wallet (tab Dompet — layar ringkas dua layar wallet
          // yang sudah ada, tanpa logika bisnis baru)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.wallet,
                builder: (context, state) => const WalletScreen(),
              ),
            ],
          ),
          // Branch 4: Settings
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),

      // Halaman yang dibuka dari Pengaturan & beranda. Dibuat di luar shell supaya
      // bottom nav ikut tertutup — halaman ini punya tombol kembali sendiri.
      GoRoute(
        path: AppRoutes.promo,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const PromoScreen()),
      ),
      GoRoute(
        path: AppRoutes.profile,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const ProfileScreen()),
      ),
      GoRoute(
        path: AppRoutes.savedAddresses,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const SavedAddressesScreen()),
      ),
      GoRoute(
        path: AppRoutes.help,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const HelpScreen()),
      ),
      GoRoute(
        path: AppRoutes.about,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const AboutScreen()),
      ),
      // Isi saldo ConnectPay — dibuka dari kartu saldo di beranda.
      GoRoute(
        path: AppRoutes.topUp,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const TopUpScreen()),
      ),
      // Riwayat isi saldo — dibuka dari tombol riwayat di layar isi saldo.
      GoRoute(
        path: AppRoutes.topUpHistory,
        pageBuilder: (context, state) =>
            _fullScreenPage(context, state, child: const TopUpHistoryScreen()),
      ),

      // Booking (full-screen, no bottom nav)
      GoRoute(
        path: AppRoutes.booking,
        pageBuilder: (context, state) {
          final args = state.extra as BookingArguments?;
          return _fullScreenPage(
            context,
            state,
            child: BookingScreen(
              serviceType: args?.serviceId ?? 'ojek',
              initialDestination: args?.destination,
            ),
          );
        },
      ),

      // Order routes
      GoRoute(
        path: '/order/:orderId',
        pageBuilder: (context, state) => _fullScreenPage(
          context,
          state,
          child: OrderDetailScreen(
            orderId: state.pathParameters['orderId'] ?? '',
          ),
        ),
      ),
      GoRoute(
        path: '/order/:orderId/searching',
        pageBuilder: (context, state) => _fullScreenPage(
          context,
          state,
          child: SearchingDriverScreen(
            orderId: state.pathParameters['orderId'] ?? '',
          ),
        ),
      ),
      GoRoute(
        path: '/order/:orderId/driver',
        pageBuilder: (context, state) => _fullScreenPage(
          context,
          state,
          child: DriverTrackingScreen(
            orderId: state.pathParameters['orderId'] ?? '',
          ),
        ),
      ),
      // Chat dibuka sebagai halaman **di atas** pelacakan (bukan penggantinya) supaya peta
      // dan status order tetap hidup di belakang — socket order-nya memang dipakai bersama
      // (lihat `orderRealtimeProvider`), jadi tidak ada koneksi kedua.
      GoRoute(
        path: '/order/:orderId/chat',
        pageBuilder: (context, state) => _fullScreenPage(
          context,
          state,
          child: ChatScreen(
            orderId: state.pathParameters['orderId'] ?? '',
          ),
        ),
      ),

      // Activity detail
      GoRoute(
        path: '/activity/:id',
        pageBuilder: (context, state) => _fullScreenPage(
          context,
          state,
          child: OrderDetailScreen(
            orderId: state.pathParameters['id'] ?? '',
          ),
        ),
      ),
    ],
  );
}

/// Ditampilkan selama sesi dipulihkan dari secure storage — mencegah layar login
/// berkedip untuk pengguna yang sebenarnya sudah masuk.
class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'CONNECT',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
                color: Color(0xFF005A0E),
              ),
            ),
            SizedBox(height: 20),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF00AA13)),
            ),
          ],
        ),
      ),
    );
  }
}
