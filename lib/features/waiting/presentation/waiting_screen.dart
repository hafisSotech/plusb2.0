import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/session/session_notifier.dart';
import '../../../core/session/session_state.dart';
import '../../../core/widgets/app_widgets.dart';

class WaitingScreen extends ConsumerStatefulWidget {
  const WaitingScreen({super.key});

  @override
  ConsumerState<WaitingScreen> createState() => _WaitingScreenState();
}

class _WaitingScreenState extends ConsumerState<WaitingScreen> {
  Timer? _tickTimer;
  int _cooldownSeconds = 0;
  bool _isChecking = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _syncCooldown();
    _tickTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _syncCooldown(),
    );
  }

  void _syncCooldown() {
    final remaining = ref
        .read(sessionProvider.notifier)
        .waitingCooldownRemainingSeconds();
    if (mounted && remaining != _cooldownSeconds) {
      setState(() => _cooldownSeconds = remaining);
    }
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  Future<void> _onCheckAgain() async {
    setState(() {
      _isChecking = true;
      _statusMessage = null;
    });

    final error = await ref.read(sessionProvider.notifier).checkApprovalAgain();

    if (mounted) {
      setState(() {
        _isChecking = false;
        _statusMessage = error;
      });
      _syncCooldown();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final theme = Theme.of(context);
    final isPhoneWaiting = session.status == SessionStatus.phoneWaiting;

    final subtitle = isPhoneWaiting
        ? 'Your administrator must approve this phone. You do not need to do anything else.'
        : 'Your administrator must approve your account before you can sign in.';

    final buttonLabel = _cooldownSeconds > 0
        ? 'Check again (${_cooldownSeconds}s)'
        : 'Check again';

    return Scaffold(
      appBar: AppBar(title: const Text('PlusB')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 24,
              vertical: 32,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    LucideIcons.clock,
                    size: 52,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Waiting for approval',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.75,
                      ),
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 32),
                  AppPrimaryButton(
                    label: buttonLabel,
                    busyLabel: 'Checking...',
                    isBusy: _isChecking,
                    onPressed: _cooldownSeconds > 0 ? null : _onCheckAgain,
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    button: true,
                    label: 'Back to sign in',
                    child: OutlinedButton(
                      onPressed: _isChecking
                          ? null
                          : () => ref
                                .read(sessionProvider.notifier)
                                .backToSignIn(),
                      child: const Text('Back to sign in'),
                    ),
                  ),
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _statusMessage!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ],
                  if (session.pendingCompanyName != null &&
                      session.pendingCompanyName!.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    Text(
                      'Company: ${session.pendingCompanyName}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
