import 'package:flutter/material.dart';

import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/widgets.dart';

enum ActivityFilter { all, ongoing, completed, cancelled }

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final _tabs = const [
    Tab(text: 'Semua'),
    Tab(text: 'Berlangsung'),
    Tab(text: 'Selesai'),
    Tab(text: 'Dibatalkan'),
  ];

  // Mock order data
  final _orders = [
    Order(
      id: 'ORD-20260830-0009',
      status: OrderStatus.completed,
      pickup: const LocationPoint(
        latitude: -6.2088,
        longitude: 106.8456,
        address: 'RS Agung',
      ),
      destination: const LocationPoint(
        latitude: -6.2146,
        longitude: 106.8110,
        address: 'Kantor',
      ),
      fare: const FareEstimate(
        serviceId: 'ojek',
        distanceMeters: 2400,
        durationSeconds: 480,
        baseFare: 12500,
        discount: 0,
        totalFare: 12500,
      ),
      paymentMethod: const PaymentMethod(
        id: 'cash',
        name: 'Tunai',
        available: true,
      ),
    ),
    Order(
      id: 'ORD-20260829-0008',
      status: OrderStatus.cancelled,
      pickup: const LocationPoint(
        latitude: -6.1754,
        longitude: 106.8272,
        address: 'Rumah',
      ),
      destination: const LocationPoint(
        latitude: -6.2088,
        longitude: 106.8456,
        address: 'RS Agung',
      ),
      fare: const FareEstimate(
        serviceId: 'ojek',
        distanceMeters: 3500,
        durationSeconds: 700,
        baseFare: 17500,
        discount: 0,
        totalFare: 17500,
      ),
      paymentMethod: const PaymentMethod(
        id: 'cash',
        name: 'Tunai',
        available: true,
      ),
    ),
    Order(
      id: 'ORD-20260828-0007',
      status: OrderStatus.completed,
      pickup: const LocationPoint(
        latitude: -6.2088,
        longitude: 106.8456,
        address: 'RS Agung',
      ),
      destination: const LocationPoint(
        latitude: -6.1754,
        longitude: 106.8272,
        address: 'Rumah',
      ),
      fare: const FareEstimate(
        serviceId: 'ojek',
        distanceMeters: 4200,
        durationSeconds: 840,
        baseFare: 21000,
        discount: 3000,
        totalFare: 18000,
      ),
      paymentMethod: const PaymentMethod(
        id: 'connectpay',
        name: 'Saldo',
        available: true,
      ),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<Order> _filteredOrders(ActivityFilter filter) {
    switch (filter) {
      case ActivityFilter.all:
        return _orders;
      case ActivityFilter.ongoing:
        return _orders
            .where((o) =>
                o.status != OrderStatus.completed &&
                o.status != OrderStatus.cancelled)
            .toList();
      case ActivityFilter.completed:
        return _orders.where((o) => o.status == OrderStatus.completed).toList();
      case ActivityFilter.cancelled:
        return _orders.where((o) => o.status == OrderStatus.cancelled).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Aktivitas'),
        bottom: TabBar(
          controller: _tabController,
          tabs: _tabs,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primary,
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _OrderList(orders: _filteredOrders(ActivityFilter.all)),
          _OrderList(orders: _filteredOrders(ActivityFilter.ongoing)),
          _OrderList(orders: _filteredOrders(ActivityFilter.completed)),
          _OrderList(orders: _filteredOrders(ActivityFilter.cancelled)),
        ],
      ),
    );
  }
}

class _OrderList extends StatelessWidget {
  const _OrderList({required this.orders});

  final List<Order> orders;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return const EmptyState(
        icon: Icons.receipt_long,
        title: 'Belum ada aktivitas',
        message: 'Riwayat pesananmu akan muncul di sini',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: orders.length,
      itemBuilder: (context, index) {
        final order = orders[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: _OrderCard(order: order),
        );
      },
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.subtle,
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Service name + status
          Row(
            children: [
              const Text(
                'Connect Motor',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              OrderStatusBadge(status: order.status),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          // Route
          Row(
            children: [
              Column(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.textSecondary,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 20,
                    color: AppColors.border,
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.pickup.address,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      order.destination.address,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.md),

          // Price
          Row(
            children: [
              Text(
                order.paymentMethod.name,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                'Rp ${_formatPrice(order.fare.totalFare)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _formatPrice(int price) {
  return price.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
}
