// Alamat tersimpan hidup di perangkat: modelnya harus bolak-balik lewat JSON dengan utuh, dan
// daftarnya harus benar-benar ditulis ke penyimpanan setiap kali berubah — kalau tidak, alamat
// yang "tersimpan" hanya ada sampai aplikasi ditutup.

import 'package:connect/features/profile/data/saved_address.dart';
import 'package:connect/features/profile/data/saved_addresses_data.dart';
import 'package:connect/features/profile/presentation/saved_addresses_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeStore implements SavedAddressStore {
  _FakeStore([this._items = const []]);

  List<SavedAddress> _items;
  int writes = 0;

  List<SavedAddress> get items => _items;

  @override
  Future<List<SavedAddress>> read() async => _items;

  @override
  Future<void> write(List<SavedAddress> addresses) async {
    writes++;
    _items = addresses;
  }
}

const _home = SavedAddress(
  id: 'a1',
  label: 'Rumah',
  address: 'Jl. Melati No. 14, Bandung',
  latitude: -6.9271,
  longitude: 107.6330,
  kind: SavedAddressKind.home,
);

ProviderContainer _container(_FakeStore store) {
  final container = ProviderContainer(
    overrides: [savedAddressStoreProvider.overrideWithValue(store)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('SavedAddress', () {
    test('bolak-balik JSON mempertahankan semua medan', () {
      final restored = SavedAddress.fromJson(_home.toJson());

      expect(restored.id, _home.id);
      expect(restored.label, _home.label);
      expect(restored.address, _home.address);
      expect(restored.latitude, _home.latitude);
      expect(restored.longitude, _home.longitude);
      expect(restored.kind, SavedAddressKind.home);
    });

    test('jenis yang tidak dikenal jatuh ke other, bukan melempar', () {
      final json = _home.toJson()..['kind'] = 'jenis_lama';

      expect(SavedAddress.fromJson(json).kind, SavedAddressKind.other);
    });

    test('toApiLocation memakai alamat dan koordinat yang sama', () {
      final location = _home.toApiLocation();

      expect(location.address, _home.address);
      expect(location.lat, _home.latitude);
      expect(location.lng, _home.longitude);
    });
  });

  group('SavedAddressesController', () {
    test('menambah, mengganti, dan menghapus menulis ulang penyimpanan', () async {
      final store = _FakeStore();
      final container = _container(store);

      expect(await container.read(savedAddressesProvider.future), isEmpty);

      await container.read(savedAddressesProvider.notifier).add(_home);
      expect(store.items.map((address) => address.id), ['a1']);
      expect(store.writes, 1);

      await container.read(savedAddressesProvider.notifier).replace(
        const SavedAddress(
          id: 'a1',
          label: 'Rumah Baru',
          address: 'Jl. Melati No. 14, Bandung',
          latitude: -6.9271,
          longitude: 107.6330,
          kind: SavedAddressKind.home,
        ),
      );
      expect(store.items.single.label, 'Rumah Baru');

      await container.read(savedAddressesProvider.notifier).remove('a1');
      expect(store.items, isEmpty);
    });

    test('daftar awal dibaca dari penyimpanan perangkat', () async {
      final container = _container(_FakeStore([_home]));

      final items = await container.read(savedAddressesProvider.future);

      expect(items.single.label, 'Rumah');
    });
  });

  group('SavedAddressesScreen', () {
    testWidgets('menampilkan alamat yang tersimpan di perangkat', (tester) async {
      final store = _FakeStore([_home]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(store),
          child: const MaterialApp(home: SavedAddressesScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rumah'), findsOneWidget);
      expect(find.text('Jl. Melati No. 14, Bandung'), findsOneWidget);
    });

    testWidgets('menghapus alamat membuangnya dari penyimpanan', (tester) async {
      final store = _FakeStore([_home]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: _container(store),
          child: const MaterialApp(home: SavedAddressesScreen()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Hapus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();

      expect(store.items, isEmpty);
      expect(find.text('Belum ada alamat'), findsOneWidget);
    });
  });
}
