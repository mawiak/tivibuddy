import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/tv_button.dart';
import '../../../shared/widgets/tv_dialogs.dart';
import '../../../shared/widgets/tv_text_field.dart';
import '../application/sync_controller.dart';
import '../data/http_sync_remote.dart';
import '../domain/sync_status.dart';
import 'sync_texts.dart';

/// Sets up sync with a household account, shows its state and signs out
/// (SYNC-3, SYNC-5).
class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

enum _Field { server, username, password }

class _SyncScreenState extends ConsumerState<SyncScreen> {
  final _server = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController();

  static final _usernamePattern = RegExp(r'^[a-z0-9][a-z0-9._@-]{2,63}$');

  Map<_Field, String> _errors = const {};
  String? _failure;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final account = ref.read(syncControllerProvider).account;
    if (account != null) {
      _server.text = account.serverUrl;
      _username.text = account.username;
    }
  }

  @override
  void dispose() {
    for (final controller in [_server, _username, _password, _invite]) {
      controller.dispose();
    }
    super.dispose();
  }

  bool _validate(AppLocalizations l10n, {required bool register}) {
    final password = _password.text;
    final errors = {
      if (normalizeSyncServerUrl(_server.text) == null)
        _Field.server: l10n.syncErrorServer,
      if (!_usernamePattern.hasMatch(_username.text.trim().toLowerCase()))
        _Field.username: l10n.syncErrorUsername,
      if (password.isEmpty)
        _Field.password: l10n.syncErrorPassword
      else if (register && password.length < 8)
        _Field.password: l10n.syncErrorPasswordShort,
    };
    setState(() {
      _errors = errors;
      _failure = null;
    });
    return errors.isEmpty;
  }

  Future<void> _submit({required bool register}) async {
    final l10n = AppLocalizations.of(context);
    if (!_validate(l10n, register: register)) return;
    setState(() => _busy = true);
    final controller = ref.read(syncControllerProvider.notifier);
    final server = normalizeSyncServerUrl(_server.text)!;
    final username = _username.text.trim().toLowerCase();
    try {
      if (register) {
        final invite = _invite.text.trim();
        await controller.register(
          serverUrl: server,
          username: username,
          password: _password.text,
          inviteCode: invite.isEmpty ? null : invite,
        );
      } else {
        await controller.signIn(
          serverUrl: server,
          username: username,
          password: _password.text,
        );
      }
      _password.clear();
      _invite.clear();
    } on Object catch (error) {
      if (mounted) setState(() => _failure = describeSyncError(l10n, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showTvConfirmDialog(
      context,
      title: l10n.syncSignOut,
      message: l10n.syncSignOutMessage,
      confirmLabel: l10n.syncSignOut,
    );
    if (!confirmed) return;
    await ref.read(syncControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final status = ref.watch(syncControllerProvider);
    final account = status.account;
    final signedIn = account != null && status.problem != SyncProblem.signedOut;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: FocusTraversalGroup(
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(l10n.syncTitle, style: textTheme.headlineSmall),
                  const SizedBox(height: 12),
                  Text(
                    l10n.syncIntro,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (account != null) ...[
                    _StatusBox(
                      title: l10n.syncSignedInAs(
                        account.username,
                        account.serverUrl,
                      ),
                      status: status,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (signedIn)
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        TvButton(
                          label: l10n.syncNow,
                          icon: Icons.sync,
                          style: TvButtonStyle.primary,
                          autofocus: true,
                          onPressed: status.syncing
                              ? null
                              : () => ref
                                    .read(syncControllerProvider.notifier)
                                    .syncNow(),
                        ),
                        TvButton(
                          label: l10n.syncSignOut,
                          icon: Icons.logout,
                          onPressed: _signOut,
                        ),
                        TvButton(
                          label: l10n.commonDone,
                          onPressed: () => context.pop(),
                        ),
                      ],
                    )
                  else
                    ..._form(l10n, reconnect: account != null),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _form(AppLocalizations l10n, {required bool reconnect}) => [
    TvTextField(
      controller: _server,
      label: l10n.syncServer,
      helperText: l10n.syncServerHint,
      errorText: _errors[_Field.server],
      keyboardType: TextInputType.url,
      autofocus: !reconnect,
    ),
    const SizedBox(height: 12),
    TvTextField(
      controller: _username,
      label: l10n.syncUsername,
      errorText: _errors[_Field.username],
      keyboardType: TextInputType.visiblePassword,
    ),
    const SizedBox(height: 12),
    TvTextField(
      controller: _password,
      label: l10n.syncPassword,
      helperText: reconnect ? null : l10n.syncPasswordHint,
      errorText: _errors[_Field.password],
      obscureText: true,
      autofocus: reconnect,
    ),
    if (!reconnect) ...[
      const SizedBox(height: 12),
      TvTextField(
        controller: _invite,
        label: l10n.syncInviteCode,
        helperText: l10n.syncInviteCodeHint,
        keyboardType: TextInputType.visiblePassword,
      ),
    ],
    const SizedBox(height: 16),
    if (_busy || _failure != null) ...[
      _Message(busy: _busy, text: _busy ? l10n.syncConnecting : _failure!),
      const SizedBox(height: 16),
    ],
    Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        TvButton(
          label: reconnect ? l10n.syncSignInAgain : l10n.syncSignIn,
          icon: Icons.login,
          style: TvButtonStyle.primary,
          onPressed: _busy ? null : () => _submit(register: false),
        ),
        if (!reconnect)
          TvButton(
            label: l10n.syncRegister,
            icon: Icons.person_add_alt,
            onPressed: _busy ? null : () => _submit(register: true),
          ),
        if (reconnect)
          TvButton(
            label: l10n.syncSignOut,
            icon: Icons.logout,
            onPressed: _busy ? null : _signOut,
          ),
        TvButton(label: l10n.commonCancel, onPressed: () => context.pop()),
      ],
    ),
  ];
}

class _StatusBox extends StatelessWidget {
  const _StatusBox({required this.title, required this.status});

  final String title;
  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final problem = status.problem;
    final color = problem == null ? AppColors.success : AppColors.danger;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          if (status.syncing)
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(
              problem == null ? Icons.cloud_done_outlined : Icons.cloud_off,
              color: color,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.bodyMedium),
                Text(
                  describeSyncStatus(context, status),
                  style: textTheme.bodySmall?.copyWith(
                    color: problem == null ? AppColors.textSecondary : color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.busy, required this.text});

  final bool busy;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        if (busy)
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          const Icon(Icons.error_outline, color: AppColors.danger),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: busy ? AppColors.textSecondary : AppColors.danger,
            ),
          ),
        ),
      ],
    ),
  );
}
