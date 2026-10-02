import '../models/api_models.dart';
import '../repositories/auth_repository.dart';

/// Auth tiruan untuk `--dart-define=USE_MOCK_REPOSITORY=true`.
///
/// Menerima akun seed mana pun (password apa saja) supaya alur layar bisa dicoba
/// tanpa backend. Bukan untuk produksi.
class MockAuthRepository implements AuthRepository {
  static const _users = <String, ApiCustomerProfile>{
    'ayu@example.com': ApiCustomerProfile(
      id: '11111111-1111-4111-8111-111111111111',
      name: 'Ayu Lestari',
      email: 'ayu@example.com',
      phone: '081234567801',
      status: 'active',
      balance: 90000,
    ),
    'dimas@example.com': ApiCustomerProfile(
      id: '22222222-2222-4222-8222-222222222222',
      name: 'Dimas Prakoso',
      email: 'dimas@example.com',
      phone: '081234567802',
      status: 'active',
      balance: 25000,
    ),
  };

  static ApiCustomerProfile get defaultUser => _users['ayu@example.com']!;

  ApiCustomerProfile? _current;

  @override
  Future<ApiAuthSession> login({required String email, required String password}) async {
    await Future<void>.delayed(const Duration(milliseconds: 400));

    _current = _users[email.trim().toLowerCase()] ?? defaultUser;
    return _session(_current!);
  }

  @override
  Future<ApiAuthSession> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));

    _current = ApiCustomerProfile(
      id: 'mock-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      email: email,
      phone: phone,
      status: 'active',
      balance: 0,
    );

    return _session(_current!);
  }

  @override
  Future<ApiCustomerProfile> me() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return _current ?? defaultUser;
  }

  @override
  Future<ApiCustomerProfile> updateProfile({required String name, required String phone}) async {
    final current = _current ?? defaultUser;
    _current = current.copyWith(name: name.trim(), phone: phone.trim());
    return _current!;
  }

  @override
  Future<void> registerDevice({required String token, required String platform}) async {
    // Mode mock tidak punya backend notifikasi; pendaftaran perangkat cukup jadi no-op.
  }

  @override
  Future<void> forgetDevice({required String token}) async {}

  @override
  Future<void> logout() async {
    _current = null;
  }

  ApiAuthSession _session(ApiCustomerProfile user) => ApiAuthSession(
    user: user,
    accessToken: 'mock-access-token',
    refreshToken: 'mock-refresh-token',
    expiresIn: 900,
  );
}
