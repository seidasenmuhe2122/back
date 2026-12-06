import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'admin_dashboard_screen.dart';
import '../services/admin_auth_service.dart';

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key, required this.baseUrl, this.authService});

  final String? baseUrl;
  final AdminAuthService? authService;

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  late final AdminAuthService _authService =
      widget.authService ?? AdminAuthService();
  bool _isSubmitting = false;
  String? _errorMessage;
  String? _verificationMessage;
  bool _emailVerificationRequired = false;
  bool _isCheckingVerification = false;
  bool _isResendingVerification = false;
  bool get _usesFirebaseAuth => AppConfig.firebaseBackendEnabled;

  String get _serviceUnavailableMessage => AppConfig.firebaseEmulatorsEnabled
      ? 'The Firebase Auth Emulator is unavailable. Check that it is running and reachable.'
      : 'Unable to reach Firebase Authentication. Check your connection and try again.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _emailVerificationRequired) {
      unawaited(_checkEmailVerification());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final baseUrl = widget.baseUrl;
    if (baseUrl == null && !AppConfig.firebaseBackendEnabled) {
      setState(() {
        _errorMessage = 'Admin Login is unavailable because the production API is not configured.';
      });
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _verificationMessage = null;
      _emailVerificationRequired = false;
    });

    try {
      final session = await _authService.login(
        identifier: _identifierController.text.trim(),
        password: _passwordController.text,
        baseUrl: baseUrl ?? '',
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => AdminDashboardScreen(
            baseUrl: baseUrl ?? '',
            session: session,
            authService: _authService,
            loginScreenBuilder: (_) =>
                AdminLoginScreen(baseUrl: baseUrl, authService: _authService),
          ),
        ),
      );
    } on AdminAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _authErrorMessage(error);
        _emailVerificationRequired = error.requiresEmailVerification;
      });
    } on http.ClientException {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'Unable to reach the server. Check your connection and try again.',
      );
    } on TimeoutException {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'The request timed out. Check your connection and try again.',
      );
    } on SocketException {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'Unable to reach the server. Check your connection and try again.',
      );
    } catch (error) {
      debugPrint('Admin sign-in failed (${error.runtimeType}).');
      if (!mounted) return;
      setState(() {
        _errorMessage = _usesFirebaseAuth ? _serviceUnavailableMessage : 'Unable to reach the server. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _resendVerificationEmail() async {
    setState(() {
      _isResendingVerification = true;
      _verificationMessage = null;
    });
    try {
      final sent = await _authService.resendEmailVerification();
      if (!mounted) return;
      setState(() {
        _emailVerificationRequired = sent;
        _verificationMessage = sent
            ? 'A verification email was sent. Follow its instructions, then return here.'
            : 'Your email is already verified. Sign in again to continue.';
      });
    } on AdminAuthException catch (error) {
      if (!mounted) return;
      setState(() => _verificationMessage = error.message);
    } catch (error) {
      debugPrint('Verification email resend failed (${error.runtimeType}).');
      if (!mounted) return;
      setState(() {
        _verificationMessage = 'Unable to send a verification email. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _isResendingVerification = false);
    }
  }

  Future<void> _checkEmailVerification() async {
    if (_isCheckingVerification) return;
    setState(() {
      _isCheckingVerification = true;
      _verificationMessage = null;
    });
    try {
      final verified = await _authService.refreshEmailVerificationStatus();
      if (!mounted) return;
      setState(() {
        _emailVerificationRequired = !verified;
        _verificationMessage = verified
            ? 'Your email is verified. Sign in again to continue.'
            : 'Your email is not verified yet. Follow the verification email and try again.';
      });
    } on AdminAuthException catch (error) {
      if (!mounted) return;
      setState(() => _verificationMessage = error.message);
    } catch (error) {
      debugPrint(
        'Email verification status check failed (${error.runtimeType}).',
      );
      if (!mounted) return;
      setState(() {
        _verificationMessage = 'Unable to check email verification. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _isCheckingVerification = false);
    }
  }

  String _authErrorMessage(AdminAuthException error) {
    if (error.statusCode == 401) {
      return _usesFirebaseAuth
          ? 'Invalid email or password.'
          : 'Invalid username/email or password.';
    }
    if (error.statusCode == 403) {
      return 'This account is not authorized to access the Admin Dashboard.';
    }
    if (error.statusCode >= 500) {
      return error.message;
    }
    return error.message;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Login')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          Icons.admin_panel_settings_outlined,
                          size: 48,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Sign in to Admin Dashboard',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 24),
                        TextFormField(
                          controller: _identifierController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [
                            AutofillHints.username,
                            AutofillHints.email,
                          ],
                          decoration: InputDecoration(
                            labelText: _usesFirebaseAuth
                                ? 'Email'
                                : 'Username or email',
                            prefixIcon: const Icon(Icons.person_outline),
                            border: const OutlineInputBorder(),
                          ),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? _usesFirebaseAuth
                                    ? 'Enter your email.'
                                    : 'Enter your username or email.'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: true,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _submit(),
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            prefixIcon: Icon(Icons.lock_outline),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? 'Enter your password.'
                              : null,
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            _errorMessage!,
                            key: const Key('admin-login-error'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        if (_emailVerificationRequired) ...[
                          const SizedBox(height: 8),
                          if (_verificationMessage != null)
                            Text(
                              _verificationMessage!,
                              key: const Key('email-verification-status'),
                              textAlign: TextAlign.center,
                            ),
                          TextButton.icon(
                            onPressed: _isResendingVerification || _isSubmitting
                                ? null
                                : _resendVerificationEmail,
                            icon: _isResendingVerification
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.mark_email_read_outlined),
                            label: const Text('Resend verification email'),
                          ),
                          TextButton(
                            onPressed: _isCheckingVerification || _isSubmitting
                                ? null
                                : _checkEmailVerification,
                            child: Text(
                              _isCheckingVerification
                                  ? 'Checking verification…'
                                  : 'I’ve verified — check again',
                            ),
                          ),
                        ],
                        if (widget.baseUrl == null &&
                            !AppConfig.firebaseBackendEnabled &&
                            _errorMessage == null) ...[
                          const SizedBox(height: 16),
                          Text(
                            'Admin sign-in is unavailable in this build. '
                            'For local debug, select the Firebase Auth '
                            'Emulator profile or configure a verified '
                            'development API.',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          onPressed:
                              _isSubmitting ||
                                  (widget.baseUrl == null &&
                                      !AppConfig.firebaseBackendEnabled)
                              ? null
                              : _submit,
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.login),
                          label: Text(
                            _isSubmitting ? 'Signing in…' : 'Admin Login',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
