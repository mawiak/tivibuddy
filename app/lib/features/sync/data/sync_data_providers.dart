import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/database/app_database.dart';
import '../../playlists/data/playlist_data_providers.dart';
import '../domain/sync_remote.dart';
import '../domain/sync_secrets.dart';
import 'http_sync_remote.dart';
import 'local_sync_store.dart';
import 'secure_sync_secrets.dart';
import 'sync_state_store.dart';

part 'sync_data_providers.g.dart';

@Riverpod(keepAlive: true)
LocalSyncStore localSyncStore(Ref ref) =>
    LocalSyncStore(ref.watch(appDatabaseProvider));

@Riverpod(keepAlive: true)
SyncStateStore syncStateStore(Ref ref) =>
    SyncStateStore(ref.watch(appDatabaseProvider));

@Riverpod(keepAlive: true)
SyncSecrets syncSecrets(Ref ref) => SecureSyncSecrets();

/// Creates a client for a server address.
@Riverpod(keepAlive: true)
SyncRemote Function(String) syncRemoteFactory(Ref ref) {
  final client = ref.watch(httpClientProvider);
  return (url) => HttpSyncRemote(url, client: client);
}

/// Name under which this device appears in the account, for example
/// "AFTKA (Fire TV)" or "iPhone".
@Riverpod(keepAlive: true)
Future<String> syncDeviceName(Ref ref) async {
  try {
    final info = DeviceInfoPlugin();
    if (kIsWeb) return 'Web';
    if (Platform.isAndroid) {
      final android = await info.androidInfo;
      final brand = android.manufacturer;
      return '${brand[0].toUpperCase()}${brand.substring(1)} ${android.model}';
    }
    if (Platform.isIOS) return (await info.iosInfo).name;
    if (Platform.isMacOS) return (await info.macOsInfo).computerName;
    if (Platform.isWindows) return (await info.windowsInfo).computerName;
    if (Platform.isLinux) return (await info.linuxInfo).prettyName;
  } on Object catch (error) {
    debugPrint('device name unknown: $error');
  }
  return 'TiviBuddy';
}

/// Reports when the network changes, so a sync waiting for the server can
/// start as soon as the device is online again.
@Riverpod(keepAlive: true)
Stream<bool> Function() networkChanges(Ref ref) =>
    () => Connectivity().onConnectivityChanged.map(
      (results) => !results.contains(ConnectivityResult.none),
    );
