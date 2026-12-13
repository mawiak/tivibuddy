import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tivibuddy/features/sync/application/sync_controller.dart';
import 'package:tivibuddy/features/sync/data/sync_data_providers.dart';
import 'package:tivibuddy/features/sync/presentation/sync_screen.dart';

import '../../helpers/test_app.dart';
import 'sync_fakes.dart';

final _page = find
    .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
    .first;

void main() {
  testWidgets('wrong input is explained before anything is sent', (
    tester,
  ) async {
    await pumpTestApp(tester, const SyncScreen());
    await tester.scrollUntilVisible(
      find.text('Create account'),
      100,
      scrollable: _page,
    );
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid address'), findsOneWidget);
    expect(find.text('Enter the password'), findsOneWidget);
  });

  testWidgets('creating an account signs the device in', (tester) async {
    final server = FakeSyncServer();
    final container = await pumpTestApp(
      tester,
      const SyncScreen(),
      overrides: [
        syncSecretsProvider.overrideWithValue(FakeSyncSecrets()),
        syncRemoteFactoryProvider.overrideWithValue((_) => server.remote()),
        syncDeviceNameProvider.overrideWith((ref) async => 'Test TV'),
      ],
    );
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'nas:8080');
    await tester.enterText(fields.at(1), 'Home');
    await tester.enterText(fields.at(2), 'long-password');
    await tester.scrollUntilVisible(
      find.text('Create account'),
      100,
      scrollable: _page,
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Create account'));
      // Key derivation runs in another isolate.
      for (var i = 0; i < 100; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (container.read(syncControllerProvider).lastSyncAt != null) break;
      }
    });
    await tester.pumpAndSettle();

    final status = container.read(syncControllerProvider);
    expect(status.account?.username, 'home');
    expect(status.account?.serverUrl, 'http://nas:8080');
    expect(find.text('Signed in as home on http://nas:8080'), findsOneWidget);
    expect(find.text('Sync now'), findsOneWidget);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Sign out').last);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(container.read(syncControllerProvider).enabled, isFalse);
  });
}
