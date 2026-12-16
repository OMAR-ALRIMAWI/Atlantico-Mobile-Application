import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/preferences.dart';
import '../../core/widgets.dart';
import 'auth_view_model.dart';
import 'auth_providers.dart';
import 'recovery_providers.dart';
import '../../core/localization.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key, this.register = false});
  final bool register;
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController(),
      confirm = TextEditingController();
  bool hidden = true, remember = false, terms = false;
  bool emailEdited = false, rememberEdited = false;
  @override
  void initState() {
    super.initState();
    final prefs = ref.read(preferencesProvider);
    remember = prefs.remember;
    email.text = prefs.rememberEmail;
  }

  @override
  void dispose() {
    for (final c in [name, email, password, confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final success = await ref
        .read(authProvider.notifier)
        .submit(
          email: email.text.trim(),
          password: password.text,
          name: widget.register ? name.text.trim() : null,
          register: widget.register,
          remember: remember,
        );
    if (success && mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(preferencesProvider, (previous, next) {
      // A slow local store may finish after this form first appears. Hydrate
      // only untouched fields, never replace something the user has entered.
      if (!emailEdited) {
        email.text = next.rememberEmail;
      }
      if (!rememberEdited) {
        setState(() => remember = next.remember);
      }
    });
    final state = ref.watch(authProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: context.tr('Explore as guest'),
          onPressed: () => context.go('/home'),
          icon: const Icon(Icons.close),
        ),
        actions: [
          IconButton(
            tooltip: context.tr('Appearance'),
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.brightness_6_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: form,
          child: PageBody(
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Brand(width: 180),
              ),
              const SizedBox(height: 32),
              UiText(
                widget.register
                    ? 'Your neighborhood\nis waiting.'
                    : 'Welcome back.',
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 10),
              UiText(
                widget.register
                    ? 'A great find starts with a connection.'
                    : 'Log in to your Atlantiko account.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 28),
              if (widget.register) ...[
                TextFormField(
                  key: const ValueKey('auth-name'),
                  controller: name,
                  textInputAction: TextInputAction.next,
                  validator: context.localizedValidator(displayNameValidator),
                  decoration: InputDecoration(
                    labelText: context.tr('Full name'),
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                key: const ValueKey('auth-email'),
                controller: email,
                onChanged: (_) => emailEdited = true,
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.emailAddress,
                validator: context.localizedValidator(emailValidator),
                decoration: InputDecoration(
                  labelText: context.tr('Email address'),
                  prefixIcon: Icon(Icons.alternate_email),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('auth-password'),
                controller: password,
                obscureText: hidden,
                validator: context.localizedValidator(passwordValidator),
                decoration: InputDecoration(
                  labelText: context.tr('Password'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: context.tr(
                      hidden ? 'Show password' : 'Hide password',
                    ),
                    onPressed: () => setState(() => hidden = !hidden),
                    icon: Icon(
                      hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              if (widget.register) ...[
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('auth-confirm'),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: confirm,
                  obscureText: hidden,
                  validator: (v) => v == password.text && v!.isNotEmpty
                      ? null
                      : context.tr('Passwords do not match'),
                  decoration: InputDecoration(
                    labelText: context.tr('Confirm password'),
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
                const SizedBox(height: 8),
                FormField<bool>(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (_) => terms
                      ? null
                      : context.tr('Please accept the terms to continue'),
                  builder: (field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: terms,
                        onChanged: (v) {
                          setState(() => terms = v!);
                          field.didChange(v);
                        },
                        title: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const UiText('I agree to the '),
                            TextButton(
                              onPressed: () => context.push('/info/terms'),
                              child: const UiText('Terms & Privacy'),
                            ),
                          ],
                        ),
                      ),
                      if (field.hasError)
                        Text(
                          field.errorText!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ] else ...[
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final rememberEmail = CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: remember,
                      onChanged: (v) => setState(() {
                        rememberEdited = true;
                        remember = v!;
                      }),
                      title: const UiText(
                        'Remember email',
                        style: TextStyle(fontSize: 12),
                      ),
                    );
                    final forgotPassword = TextButton(
                      onPressed: () {
                        ref.read(authProvider.notifier).clear();
                        context.push('/forgot-password');
                      },
                      child: const UiText(
                        'Forgot password?',
                        style: TextStyle(fontSize: 12),
                      ),
                    );
                    // Reserve room for the checkbox, tile spacing and button
                    // padding as well as the labels at the user's text size.
                    var requiredWidth = 112.0;
                    for (final label in [
                      'Remember email',
                      'Forgot password?',
                    ]) {
                      final painter = TextPainter(
                        text: TextSpan(
                          text: label,
                          style: DefaultTextStyle.of(
                            context,
                          ).style.copyWith(fontSize: 12),
                        ),
                        textDirection: Directionality.of(context),
                        textScaler: MediaQuery.textScalerOf(context),
                      )..layout();
                      requiredWidth += painter.width;
                      painter.dispose();
                    }
                    if (constraints.maxWidth < requiredWidth) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          rememberEmail,
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: forgotPassword,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: rememberEmail),
                        forgotPassword,
                      ],
                    );
                  },
                ),
              ],
              if (state.confirmationRequired)
                const UiText(
                  'Check your email to confirm your account, then return to sign in.',
                ),
              if (state.passwordUpdated)
                const UiText(
                  'Password updated. Sign in with your new password.',
                ),
              if (state.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    context.tr(state.error!),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('auth-submit'),
                onPressed: state.busy ? null : submit,
                child: state.busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : UiText(widget.register ? 'Create account' : 'Log in'),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () {
                  ref.read(authProvider.notifier).clear();
                  context.go(widget.register ? '/login' : '/register');
                },
                child: UiText(
                  widget.register
                      ? 'Already have an account? Log in'
                      : 'New to Atlantiko? Create an account',
                ),
              ),
              TextButton(
                onPressed: () => context.go('/home'),
                child: const UiText('Explore as a guest'),
              ),
              const SizedBox(height: 16),
              UiText(
                ref.watch(liveBackendProvider)
                    ? 'Authentication uses Supabase. Remember email saves only your email; your sign-in session is managed separately.'
                    : 'UI demo: no identity verification or server connection. Remember email saves your email only; passwords are never stored.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final code = TextEditingController();
  bool verifyingCode = false;
  String? codeError;
  @override
  void dispose() {
    email.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> verifyCode() async {
    final address = email.text.trim();
    final value = code.text.trim();
    final error = emailValidator(address);
    if (error != null || !RegExp(r'^\d{6,10}$').hasMatch(value)) {
      setState(
        () => codeError = error ?? 'Enter the code from your recovery email.',
      );
      return;
    }
    setState(() {
      verifyingCode = true;
      codeError = null;
    });
    try {
      final failure = await ref
          .read(recoveryCoordinatorProvider)
          .verifyEmailCode(address, value);
      if (mounted) setState(() => codeError = failure);
    } finally {
      if (mounted) setState(() => verifyingCode = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authProvider);
    final browserRecovery = kIsWeb && ref.watch(liveBackendProvider);
    return Scaffold(
      appBar: AppBar(title: const UiText('Reset password')),
      body: Form(
        key: form,
        child: PageBody(
          children: [
            const Brand(width: 160),
            const SizedBox(height: 35),
            Icon(
              state.resetComplete
                  ? Icons.mark_email_read_outlined
                  : Icons.lock_reset,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 24),
            UiText(
              state.resetComplete ? 'You’re all set.' : 'Forgot your password?',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Text(
              state.resetComplete
                  ? (ref.watch(liveBackendProvider)
                        ? context.tr(
                            'If this address has an account, check your email for reset instructions.',
                          )
                        : context.tr(
                            'The reset confirmation is ready for {email}. This prototype does not send an email.',
                            values: {'email': email.text},
                          ))
                  : context.tr(
                      'Enter your email to request reset instructions.',
                    ),
            ),
            const SizedBox(height: 24),
            if (!state.resetComplete) ...[
              TextFormField(
                key: const ValueKey('reset-email'),
                controller: email,
                validator: context.localizedValidator(emailValidator),
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: context.tr('Email address'),
                ),
              ),
              const SizedBox(height: 20),
              if (state.error != null) UiText(state.error!),
              if (state.resetDelayed)
                const UiText(
                  'This is taking longer than expected. Please wait and check your inbox before requesting another link.',
                ),
              FilledButton(
                onPressed: state.busy || verifyingCode
                    ? null
                    : () {
                        if (form.currentState!.validate()) {
                          ref
                              .read(authProvider.notifier)
                              .reset(email.text.trim());
                        }
                      },
                child: UiText(
                  state.busy ? 'Preparing…' : 'Send reset instructions',
                ),
              ),
            ] else ...[
              if (ref.watch(liveBackendProvider) && !browserRecovery)
                const UiText(
                  'Open the newest recovery email on this phone. Older or already used links will not work.',
                ),
              OutlinedButton(
                onPressed: state.busy || verifyingCode
                    ? null
                    : () => ref.read(authProvider.notifier).clear(),
                child: const UiText('Request another link'),
              ),
              FilledButton(
                onPressed: verifyingCode
                    ? null
                    : () {
                        ref.read(authProvider.notifier).clear();
                        context.go('/login');
                      },
                child: const UiText('Back to log in'),
              ),
            ],
            if (browserRecovery) ...[
              const SizedBox(height: 24),
              const UiText('Already have a reset code?'),
              TextField(
                controller: code,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.tr('Code from your email'),
                ),
              ),
              if (codeError != null) UiText(codeError!),
              OutlinedButton(
                onPressed: state.busy || verifyingCode ? null : verifyCode,
                child: UiText(
                  verifyingCode ? 'Checking code…' : 'Verify reset code',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
