import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';

/// Saved location model for home screen.
class SavedLocation {
  const SavedLocation({
    required this.name,
    required this.address,
    required this.icon,
  });

  final String name;
  final String address;
  final IconData icon;
}

/// Home screen state.
class HomeState {
  const HomeState({
    required this.greeting,
    required this.currentLocation,
    required this.services,
    required this.savedLocations,
    this.selectedServiceId,
  });

  final String greeting;
  final String currentLocation;
  final List<ServiceType> services;
  final List<SavedLocation> savedLocations;
  final String? selectedServiceId;

  HomeState copyWith({
    String? greeting,
    String? currentLocation,
    List<ServiceType>? services,
    List<SavedLocation>? savedLocations,
    String? selectedServiceId,
  }) {
    return HomeState(
      greeting: greeting ?? this.greeting,
      currentLocation: currentLocation ?? this.currentLocation,
      services: services ?? this.services,
      savedLocations: savedLocations ?? this.savedLocations,
      selectedServiceId: selectedServiceId,
    );
  }
}

/// Notifier for home screen state.
class HomeStateNotifier extends StateNotifier<HomeState> {
  HomeStateNotifier() : super(_initialState());

  static HomeState _initialState() {
    return HomeState(
      greeting: _getGreeting(),
      currentLocation: 'RS Agung',
      services: const [
        ServiceType(
          id: 'ojek',
          name: 'Ojek',
          description: 'Motor, 1 orang',
          available: true,
        ),
        ServiceType(
          id: 'mobil',
          name: 'Mobil',
          description: 'Sampai 4 orang',
          available: false,
        ),
        ServiceType(
          id: 'makanan',
          name: 'Makanan',
          description: 'Antar dari warung',
          available: false,
        ),
        ServiceType(
          id: 'kirim',
          name: 'Kirim',
          description: 'Paket & dokumen',
          available: false,
        ),
      ],
      savedLocations: const [
        SavedLocation(
          name: 'Kantor',
          address: 'Gedung Prima, Lt. 8',
          icon: Icons.business,
        ),
        SavedLocation(
          name: 'Rumah',
          address: 'Jl. Melati No. 14',
          icon: Icons.home,
        ),
      ],
    );
  }

  void selectService(String serviceId) {
    state = state.copyWith(selectedServiceId: serviceId);
  }

  void updateLocation(String location) {
    state = state.copyWith(currentLocation: location);
  }

  void refreshGreeting() {
    state = state.copyWith(greeting: _getGreeting());
  }

  static String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 5) return 'Selamat malam, Penumpang';
    if (hour < 12) return 'Selamat pagi, Penumpang';
    if (hour < 17) return 'Selamat siang, Penumpang';
    if (hour < 21) return 'Selamat sore, Penumpang';
    return 'Selamat malam, Penumpang';
  }
}

final homeStateProvider =
    StateNotifierProvider<HomeStateNotifier, HomeState>((ref) {
  return HomeStateNotifier();
});
