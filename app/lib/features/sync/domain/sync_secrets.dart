/// Device token and data key of the sync account, in secure storage.
abstract interface class SyncSecrets {
  Future<String?> readToken();

  /// Data key that encrypts playlist passwords, base64.
  Future<String?> readDataKey();

  Future<void> write({required String token, required String dataKey});

  Future<void> clear();
}
