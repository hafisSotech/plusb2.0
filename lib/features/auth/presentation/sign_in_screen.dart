import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_error.dart';
import '../../../core/session/session_notifier.dart';
import '../../../core/storage/profile_cache.dart';
import '../../../core/widgets/app_widgets.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _idController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isBusy = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _loadRememberedId();
  }

  Future<void> _loadRememberedId() async {
    final savedId = await ref.read(profileCacheProvider).getRememberedUserId();
    if (mounted && savedId != null && savedId.isNotEmpty) {
      _idController.text = savedId;
    }
  }

  @override
  void dispose() {
    _idController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final userId = _idController.text.trim();
    final password = _passwordController.text;

    if (userId.isEmpty || password.isEmpty) {
      setState(() => _inlineError = 'Please enter your ID and password.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isBusy = true;
      _inlineError = null;
    });

    try {
      await ref
          .read(sessionProvider.notifier)
          .signIn(userId: userId, password: password);
      // Clear password field once sign-in finishes or transitions
      if (mounted) _passwordController.clear();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _inlineError = e.userMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionMessage = ref.watch(sessionProvider).message;
    final displayError = _inlineError ?? sessionMessage;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('PlusB')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 24,
              vertical: 28,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Welcome',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Sign in with your PlusB ID',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.72,
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextField(
                    controller: _idController,
                    enabled: !_isBusy,
                    maxLength: 30,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'ID',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppPasswordField(
                    controller: _passwordController,
                    label: 'Password',
                    enabled: !_isBusy,
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 24),
                  AppPrimaryButton(
                    label: 'Sign in',
                    busyLabel: 'Signing in...',
                    isBusy: _isBusy,
                    onPressed: _submit,
                  ),
                  if (displayError != null && displayError.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      displayError,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w500,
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
