// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(syncService)
final syncServiceProvider = SyncServiceProvider._();

final class SyncServiceProvider
    extends $FunctionalProvider<SyncService, SyncService, SyncService>
    with $Provider<SyncService> {
  SyncServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncServiceHash();

  @$internal
  @override
  $ProviderElement<SyncService> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SyncService create(Ref ref) {
    return syncService(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncService>(value),
    );
  }
}

String _$syncServiceHash() => r'c6af18eb8a6a40fe3c4f86122a21b2029a8cf6d5';

/// Decides when the device syncs (see `docs/sync.md`): after start, when
/// the app comes back, shortly after local changes (at most every 30 s
/// while a video plays), when a player closes or the app goes to the
/// background, when the network returns and every five minutes. Failed
/// syncs are retried with a growing pause.

@ProviderFor(SyncController)
final syncControllerProvider = SyncControllerProvider._();

/// Decides when the device syncs (see `docs/sync.md`): after start, when
/// the app comes back, shortly after local changes (at most every 30 s
/// while a video plays), when a player closes or the app goes to the
/// background, when the network returns and every five minutes. Failed
/// syncs are retried with a growing pause.
final class SyncControllerProvider
    extends $NotifierProvider<SyncController, SyncStatus> {
  /// Decides when the device syncs (see `docs/sync.md`): after start, when
  /// the app comes back, shortly after local changes (at most every 30 s
  /// while a video plays), when a player closes or the app goes to the
  /// background, when the network returns and every five minutes. Failed
  /// syncs are retried with a growing pause.
  SyncControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncControllerHash();

  @$internal
  @override
  SyncController create() => SyncController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncStatus value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncStatus>(value),
    );
  }
}

String _$syncControllerHash() => r'55e22680708920807d6c2d54acb3bdd83a2ba655';

/// Decides when the device syncs (see `docs/sync.md`): after start, when
/// the app comes back, shortly after local changes (at most every 30 s
/// while a video plays), when a player closes or the app goes to the
/// background, when the network returns and every five minutes. Failed
/// syncs are retried with a growing pause.

abstract class _$SyncController extends $Notifier<SyncStatus> {
  SyncStatus build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SyncStatus, SyncStatus>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SyncStatus, SyncStatus>,
              SyncStatus,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
