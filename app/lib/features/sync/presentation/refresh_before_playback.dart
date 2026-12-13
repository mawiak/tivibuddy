import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/sync_controller.dart';

/// Asks the sync engine for the latest viewing state when a page that can
/// start playback opens, so its resume position includes other devices.
class RefreshBeforePlayback extends ConsumerStatefulWidget {
  const RefreshBeforePlayback({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<RefreshBeforePlayback> createState() =>
      _RefreshBeforePlaybackState();
}

class _RefreshBeforePlaybackState extends ConsumerState<RefreshBeforePlayback> {
  @override
  void initState() {
    super.initState();
    ref.read(syncControllerProvider.notifier).refreshBeforePlayback();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
