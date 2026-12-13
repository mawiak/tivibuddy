import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/data/secure_storage.dart';

import '../domain/sync_secrets.dart';

class SecureSyncSecrets implements SyncSecrets {
  SecureSyncSecrets([FlutterSecureStorage? storage])
    : _storage = storage ?? appSecureStorage();

  final FlutterSecureStorage _storage;

  static const _token = 'sync.token';
  static const _dataKey = 'sync.dataKey';

  @override
  Future<String?> readToken() => _storage.read(key: _token);

  @override
  Future<String?> readDataKey() => _storage.read(key: _dataKey);

  @override
  Future<void> write({required String token, required String dataKey}) async {
    await _storage.write(key: _token, value: token);
    await _storage.write(key: _dataKey, value: dataKey);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _token);
    await _storage.delete(key: _dataKey);
  }
}
