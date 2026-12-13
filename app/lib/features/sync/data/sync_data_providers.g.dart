// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_data_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(localSyncStore)
final localSyncStoreProvider = LocalSyncStoreProvider._();

final class LocalSyncStoreProvider
    extends $FunctionalProvider<LocalSyncStore, LocalSyncStore, LocalSyncStore>
    with $Provider<LocalSyncStore> {
  LocalSyncStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localSyncStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localSyncStoreHash();

  @$internal
  @override
  $ProviderElement<LocalSyncStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LocalSyncStore create(Ref ref) {
    return localSyncStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LocalSyncStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LocalSyncStore>(value),
    );
  }
}

String _$localSyncStoreHash() => r'dc1251a19f05c91c110010e4551bc76afc7c90da';

@ProviderFor(syncStateStore)
final syncStateStoreProvider = SyncStateStoreProvider._();

final class SyncStateStoreProvider
    extends $FunctionalProvider<SyncStateStore, SyncStateStore, SyncStateStore>
    with $Provider<SyncStateStore> {
  SyncStateStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncStateStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncStateStoreHash();

  @$internal
  @override
  $ProviderElement<SyncStateStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SyncStateStore create(Ref ref) {
    return syncStateStore(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncStateStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncStateStore>(value),
    );
  }
}

String _$syncStateStoreHash() => r'92e0ce856cb2167050d4c7443aa4fb618ba9230b';

@ProviderFor(syncSecrets)
final syncSecretsProvider = SyncSecretsProvider._();

final class SyncSecretsProvider
    extends $FunctionalProvider<SyncSecrets, SyncSecrets, SyncSecrets>
    with $Provider<SyncSecrets> {
  SyncSecretsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncSecretsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncSecretsHash();

  @$internal
  @override
  $ProviderElement<SyncSecrets> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SyncSecrets create(Ref ref) {
    return syncSecrets(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncSecrets value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncSecrets>(value),
    );
  }
}

String _$syncSecretsHash() => r'40ddf8a64002036eb36b07a9ade43e71108ac322';

/// Creates a client for a server address.

@ProviderFor(syncRemoteFactory)
final syncRemoteFactoryProvider = SyncRemoteFactoryProvider._();

/// Creates a client for a server address.

final class SyncRemoteFactoryProvider
    extends
        $FunctionalProvider<
          SyncRemote Function(String),
          SyncRemote Function(String),
          SyncRemote Function(String)
        >
    with $Provider<SyncRemote Function(String)> {
  /// Creates a client for a server address.
  SyncRemoteFactoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncRemoteFactoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncRemoteFactoryHash();

  @$internal
  @override
  $ProviderElement<SyncRemote Function(String)> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SyncRemote Function(String) create(Ref ref) {
    return syncRemoteFactory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncRemote Function(String) value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncRemote Function(String)>(value),
    );
  }
}

String _$syncRemoteFactoryHash() => r'245bb0291b493be24b7e404ab5db05a06a26e082';

/// Name under which this device appears in the account, for example
/// "AFTKA (Fire TV)" or "iPhone".

@ProviderFor(syncDeviceName)
final syncDeviceNameProvider = SyncDeviceNameProvider._();

/// Name under which this device appears in the account, for example
/// "AFTKA (Fire TV)" or "iPhone".

final class SyncDeviceNameProvider
    extends $FunctionalProvider<AsyncValue<String>, String, FutureOr<String>>
    with $FutureModifier<String>, $FutureProvider<String> {
  /// Name under which this device appears in the account, for example
  /// "AFTKA (Fire TV)" or "iPhone".
  SyncDeviceNameProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncDeviceNameProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncDeviceNameHash();

  @$internal
  @override
  $FutureProviderElement<String> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<String> create(Ref ref) {
    return syncDeviceName(ref);
  }
}

String _$syncDeviceNameHash() => r'0fd977a055f46360f51eab1654902ec82c12d4eb';

/// Reports when the network changes, so a sync waiting for the server can
/// start as soon as the device is online again.

@ProviderFor(networkChanges)
final networkChangesProvider = NetworkChangesProvider._();

/// Reports when the network changes, so a sync waiting for the server can
/// start as soon as the device is online again.

final class NetworkChangesProvider
    extends
        $FunctionalProvider<
          Stream<bool> Function(),
          Stream<bool> Function(),
          Stream<bool> Function()
        >
    with $Provider<Stream<bool> Function()> {
  /// Reports when the network changes, so a sync waiting for the server can
  /// start as soon as the device is online again.
  NetworkChangesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'networkChangesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$networkChangesHash();

  @$internal
  @override
  $ProviderElement<Stream<bool> Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Stream<bool> Function() create(Ref ref) {
    return networkChanges(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Stream<bool> Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Stream<bool> Function()>(value),
    );
  }
}

String _$networkChangesHash() => r'733e8572b4bd2f66c74e359e0b8c4b4bc863f56d';
