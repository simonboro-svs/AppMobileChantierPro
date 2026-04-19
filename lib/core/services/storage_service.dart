import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stockage sécurisé pour les tokens JWT.
class StorageService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _keyAccess  = 'access_token';
  static const _keyRefresh = 'refresh_token';

  static Future<void> saveTokens({
    required String access,
    required String refresh,
  }) async {
    await Future.wait([
      _storage.write(key: _keyAccess,  value: access),
      _storage.write(key: _keyRefresh, value: refresh),
    ]);
  }

  static Future<String?> getAccessToken()  => _storage.read(key: _keyAccess);
  static Future<String?> getRefreshToken() => _storage.read(key: _keyRefresh);

  static Future<void> clearTokens() => Future.wait([
    _storage.delete(key: _keyAccess),
    _storage.delete(key: _keyRefresh),
  ]);

  static Future<bool> hasTokens() async {
    final token = await _storage.read(key: _keyAccess);
    return token != null && token.isNotEmpty;
  }
}
