import 'package:flutter/material.dart';

import '../../screens/dashboard/main_shell.dart';

/// AppBar back button used by every screen so the arrow's look and
/// behaviour stay identical app-wide (added after the user reported
/// missing / inconsistent back buttons, e.g. on Analytics).
///
/// - Pushed route: pops normally, exactly like the plain implicit back.
/// - Root tab (Analytics / Transactions / More — nothing to pop to):
///   tapping the arrow restarts the shell on the Home tab, so the
///   arrow never becomes a dead affordance.
class AppBackButton extends StatelessWidget {
  const AppBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    return IconButton(
      icon: const Icon(Icons.arrow_back_rounded),
      tooltip: 'Back',
      onPressed: () {
        if (canPop) {
          Navigator.of(context).maybePop();
        } else {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const MainShell()),
            (_) => false,
          );
        }
      },
    );
  }
}
