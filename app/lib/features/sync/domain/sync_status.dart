/// The account a device is signed in to.
final class SyncAccount {
  const SyncAccount({required this.serverUrl, required this.username});

  final String serverUrl;
  final String username;
}

/// Why the last sync failed, as shown in the settings.
enum SyncProblem {
  /// The server cannot be reached; changes wait in the outbox.
  offline,

  /// The device was signed out on the server (removed, password reset).
  signedOut,

  /// The server refused the data or failed.
  server,
}

/// State of the sync engine for the UI.
final class SyncStatus {
  const SyncStatus({
    this.account,
    this.syncing = false,
    this.lastSyncAt,
    this.problem,
  });

  static const disabled = SyncStatus();

  /// Null when sync is not set up (SYNC-1).
  final SyncAccount? account;
  final bool syncing;
  final DateTime? lastSyncAt;
  final SyncProblem? problem;

  bool get enabled => account != null;

  SyncStatus copyWith({
    bool? syncing,
    DateTime? lastSyncAt,
    SyncProblem? problem,
    bool clearProblem = false,
  }) => SyncStatus(
    account: account,
    syncing: syncing ?? this.syncing,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    problem: clearProblem ? null : problem ?? this.problem,
  );
}
