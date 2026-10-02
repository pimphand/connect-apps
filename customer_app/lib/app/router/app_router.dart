import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/api_models.dart';
import '../../core/models/models.dart';
import '../../features/activity/presentation/activity_screen.dart';
import '../../features/activity/presentation/order_detail_screen.dart';
import '../../features/auth/data/auth_controller.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/booking/presentation/booking_screen.dart';
import '../../features/chat/presentation/chat_screen.dart';
import '../../features/driver_tracking/presentation/driver_tracking_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/order/presentation/searching_driver_screen.dart';
import '../../features/profile/presentation/about_screen.dart';
import '../../features/profile/presentation/help_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/saved_addresses_screen.dart';
import '../../features/promo/presentation/promo_screen.dart';
import '../../features/wallet/presentation/topup_history_screen.dart';
import '../../features/wallet/presentation/topup_screen.dart';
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

/// Returns the active route graph for the app.
///
/// Router **tidak** dibangun ulang setiap state auth berubah (itu akan membuang
/// riwayat navigasi); sebagai gantinya `redirect` + `refreshListenable` dipakai.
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
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),

      // Shell route for bottom navigation
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainNavigationShell(navigationShell: navigationShell);
        },
        branches: [
          // Branch 0: Home
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          // Branch 1: Promo
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.promo,
                builder: (context, state) => const PromoScreen(),
              ),
            ],
          ),
          // Branch 2: Activity
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.activity,
                builder: (context, state) => const ActivityScreen(),
              ),
            ],
          ),
          // Branch 3: Settings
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

      // Halaman yang dibuka dari Pengaturan. Dibuat di luar shell supaya bottom nav
      // ikut tertutup — halaman ini punya tombol kembali sendiri.
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.savedAddresses,
        builder: (context, state) => const SavedAddressesScreen(),
      ),
      GoRoute(
        path: AppRoutes.help,
        builder: (context, state) => const HelpScreen(),
      ),
      GoRoute(
        path: AppRoutes.about,
        builder: (context, state) => const AboutScreen(),
      ),
      // Isi saldo ConnectPay — dibuka dari kartu saldo di beranda.
      GoRoute(
        path: AppRoutes.topUp,
        builder: (context, state) => const TopUpScreen(),
      ),
      // Riwayat isi saldo — dibuka dari tombol riwayat di layar isi saldo.
      GoRoute(
        path: AppRoutes.topUpHistory,
        builder: (context, state) => const TopUpHistoryScreen(),
      ),

      // Booking (full-screen, no bottom nav)
      GoRoute(
        path: AppRoutes.booking,
        builder: (context, state) {
          final args = state.extra as BookingArguments?;
          return BookingScreen(
            serviceType: args?.serviceId ?? 'ojek',
            initialDestination: args?.destination,
          );
        },
      ),

      // Order routes
      GoRoute(
        path: '/order/:orderId',
        builder: (context, state) => OrderDetailScreen(
          orderId: state.pathParameters['orderId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/order/:orderId/searching',
        builder: (context, state) => SearchingDriverScreen(
          orderId: state.pathParameters['orderId'] ?? '',
        ),
      ),
      GoRoute(
        path: '/order/:orderId/driver',
        builder: (context, state) => DriverTrackingScreen(
          orderId: state.pathParameters['orderId'] ?? '',
        ),
      ),
      // Chat dibuka sebagai halaman **di atas** pelacakan (bukan penggantinya) supaya peta
      // dan status order tetap hidup di belakang — socket order-nya memang dipakai bersama
      // (lihat `orderRealtimeProvider`), jadi tidak ada koneksi kedua.
      GoRoute(
        path: '/order/:orderId/chat',
        builder: (context, state) => ChatScreen(
          orderId: state.pathParameters['orderId'] ?? '',
        ),
      ),

      // Activity detail
      GoRoute(
        path: '/activity/:id',
        builder: (context, state) => OrderDetailScreen(
          orderId: state.pathParameters['id'] ?? '',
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
