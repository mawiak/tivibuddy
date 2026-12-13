import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/sync_remote.dart';
import '../domain/sync_status.dart';

/// One line about the sync state, for the settings list.
String describeSyncStatus(BuildContext context, SyncStatus status) {
  final l10n = AppLocalizations.of(context);
  if (!status.enabled) return l10n.syncStatusOff;
  if (status.syncing) return l10n.syncStatusSyncing;
  switch (status.problem) {
    case SyncProblem.offline:
      return l10n.syncStatusOffline;
    case SyncProblem.signedOut:
      return l10n.syncStatusSignedOut;
    case SyncProblem.server:
      return l10n.syncStatusFailed;
    case null:
      break;
  }
  final last = status.lastSyncAt;
  if (last == null) return l10n.syncStatusNever;
  final locale = Localizations.localeOf(context).toLanguageTag();
  final local = last.toLocal();
  final now = DateTime.now();
  final sameDay =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  final time = sameDay
      ? DateFormat.Hm(locale).format(local)
      : DateFormat.yMd(locale).add_Hm().format(local);
  return l10n.syncStatusSynced(time);
}

/// Message for a failed sign-in or registration.
String describeSyncError(
  AppLocalizations l10n,
  Object error,
) => switch (error) {
  SyncUnreachableException() => l10n.syncErrorUnreachable,
  SyncRemoteException(code: 'invalid_credentials') => l10n.syncErrorCredentials,
  SyncRemoteException(code: 'too_many_attempts') ||
  SyncRemoteException(code: 'too_many_requests') => l10n.syncErrorLocked,
  SyncRemoteException(code: 'username_taken') => l10n.syncErrorTaken,
  SyncRemoteException(code: 'invalid_username') => l10n.syncErrorUsername,
  SyncRemoteException(code: 'invite_required') => l10n.syncErrorInviteRequired,
  SyncRemoteException(code: 'invalid_invite') => l10n.syncErrorInviteInvalid,
  SyncRemoteException(code: 'registration_closed') => l10n.syncErrorClosed,
  SyncRemoteException(:final code) when code.startsWith('http_') =>
    l10n.syncErrorNotServer,
  SyncRemoteException(:final code) => l10n.syncErrorOther(code),
  // A response that is not JSON of our API.
  FormatException() => l10n.syncErrorNotServer,
  // Secure storage or another platform service of this device.
  PlatformException(:final message, :final code) => l10n.syncErrorDevice(
    message ?? code,
  ),
  _ => l10n.syncErrorOther('$error'),
};
