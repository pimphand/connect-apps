import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/activity/presentation/activity_screen.dart';
import '../../features/booking/presentation/booking_screen.dart';
import '../../features/driver_tracking/presentation/driver_tracking_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/order/presentation/searching_driver_screen.dart';
import '../../features/promo/presentation/promo_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import 'main_navigation_shell.dart';

/// Centralized route paths to avoid string typos across the app.
abstract final class AppRoutes {
  static const login = '/login';
  static const home = '/home';
  static const booking = '/booking';
  static const bookingLocation = '/booking/location';
  static const bookingVoucher = '/booking/voucher';
  static String order(String id) => '/order/$id';
  static String orderSearching(String id) => '/order/$id/searching';
  static String orderDriver(String id) => '/order/$id/driver';
  static String orderCancel(String id) => '/order/$id/cancel';
  static const activity = '/activity';
  static String activityDetail(String id) => '/activity/$id';
  static const promo = '/promo';
  static const settings = '/settings';
}

/// Arguments passed to the booking page.
class BookingArguments {
  const BookingArguments({required this.serviceId});

  final String serviceId;
}

/// Arguments required to build a rider search page.
class RiderSearchArguments {
  const RiderSearchArguments({required this.orderId});

  final String orderId;
}

/// Returns the active route graph for the app.
final appRouterProvider = Provider<GoRouter>((ref) => _buildRouter());

GoRouter _buildRouter() {
  return GoRouter(
    initialLocation: AppRoutes.home,
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const _PlaceholderScreen(title: 'Login'),
      ),

      // Shell route for bottom navigation
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainNavigationShell(
            navigationShell: navigationShell,
          );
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

      // Booking routes (full-screen, no bottom nav)
      GoRoute(
        path: AppRoutes.booking,
        builder: (context, state) {
          final args = state.extra as BookingArguments?;
          return BookingScreen(
            serviceId: args?.serviceId ?? 'ojek',
          );
        },
      ),
      GoRoute(
        path: AppRoutes.bookingLocation,
        builder: (context, state) =>
            const _PlaceholderScreen(title: 'Pilih Lokasi'),
      ),
      GoRoute(
        path: AppRoutes.bookingVoucher,
        builder: (context, state) =>
            const _PlaceholderScreen(title: 'Pilih Voucher'),
      ),

      // Order routes
      GoRoute(
        path: '/order/:orderId',
        builder: (context, state) =>
            const _PlaceholderScreen(title: 'Order Detail'),
      ),
      GoRoute(
        path: '/order/:orderId/searching',
        builder: (context, state) {
          final orderId = state.pathParameters['orderId'] ?? '';
          return SearchingDriverScreen(orderId: orderId);
        },
      ),
      GoRoute(
        path: '/order/:orderId/driver',
        builder: (context, state) {
          final orderId = state.pathParameters['orderId'] ?? '';
          return DriverTrackingScreen(orderId: orderId);
        },
      ),
      GoRoute(
        path: '/order/:orderId/cancel',
        builder: (context, state) =>
            const _PlaceholderScreen(title: 'Batalkan Order'),
      ),

      // Activity detail
      GoRoute(
        path: '/activity/:id',
        builder: (context, state) =>
            const _PlaceholderScreen(title: 'Detail Aktivitas'),
      ),
    ],
  );
}

/// Temporary scaffold until real screens are wired in subsequent phases.
class _PlaceholderScreen extends StatelessWidget {
  const _PlaceholderScreen({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(child: Text('$title — belum diimplementasikan')),
    );
  }
}
