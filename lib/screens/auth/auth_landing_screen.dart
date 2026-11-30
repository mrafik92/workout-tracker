import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../providers/auth_providers.dart';
import '../../services/supabase_config.dart';
import '../../widgets/glass_background.dart';
import '../../widgets/liquid_glass_container.dart';

/// Liquid-Glass Sign-In / Create-Account screen for **StrengthMaxxing**.
///
/// Used both as the initial launch landing screen (with a minimal
/// `Continue offline →` link at the bottom) and as a pushed screen when signing
/// in later from Hub / Profile (`isModal: true`).
class AuthLandingScreen extends ConsumerStatefulWidget {
  final bool isModal;

  const AuthLandingScreen({super.key, this.isModal = false});

  @override
  ConsumerState<AuthLandingScreen> createState() => _AuthLandingScreenState();
}

class _AuthLandingScreenState extends ConsumerState<AuthLandingScreen> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitEmail() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorText = 'Enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      setState(() => _errorText = 'Password must be at least 6 characters.');
      return;
    }

    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      setState(
        () => _errorText =
            'Cloud auth is not configured in this build. Tap Continue offline.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      if (_isSignUp) {
        final res = await client.auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: SupabaseConfig.oauthRedirectUrl,
        );
        if (!mounted) return;
        if (res.session == null) {
          // Email confirmation is enabled on Supabase — let the user verify
          // their 6-digit code in-app (or confirm via email link).
          final verified = await _showSignupVerifySheet(email);
          if (verified && mounted && widget.isModal) {
            Navigator.of(context).maybePop();
          }
          return;
        }
      } else {
        await client.auth.signInWithPassword(
          email: email,
          password: password,
        );
      }
      if (!mounted) return;
      if (widget.isModal) {
        Navigator.of(context).maybePop();
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } catch (e) {
      if (mounted) setState(() => _errorText = 'Connection failed. Try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _signInWithGoogle() async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) {
      setState(
        () => _errorText =
            'Cloud auth is not configured in this build. Tap Continue offline.',
      );
      return;
    }
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: SupabaseConfig.oauthRedirectUrl,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      // Session arrives asynchronously via deep link (authUserProvider).
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _errorText = 'Could not launch Google Sign-In.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<bool> _showSignupVerifySheet(String email) async {
    final res = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VerifySignupOtpSheet(email: email),
    );
    return res ?? false;
  }

  Future<void> _openForgotPasswordSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ForgotPasswordSheet(
        initialEmail: _emailCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Auto-close modal when Google OAuth completes via deep link.
    if (widget.isModal) {
      ref.listen(authUserProvider, (prev, next) {
        if (prev?.valueOrNull == null &&
            next.valueOrNull != null &&
            mounted) {
          Navigator.of(context).maybePop();
        }
      });
    }

    final accent = Theme.of(context).colorScheme.primary;
    const skyAccent = Color(0xFF38BDF8);

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: GlassBackground()),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight - 40,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Optional back button when pushed from Hub / Profile
                        if (widget.isModal)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: IconButton(
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: const Icon(Icons.close_rounded),
                              tooltip: 'Close',
                            ),
                          )
                        else
                          const SizedBox(height: 8),

                        // ── Hero Brand Header ──────────────────────────────
                        Column(
                          children: [
                            Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    accent.withValues(alpha: 0.30),
                                    skyAccent.withValues(alpha: 0.16),
                                  ],
                                ),
                                border: Border.all(
                                  color: skyAccent.withValues(alpha: 0.35),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.28),
                                    blurRadius: 24,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.fitness_center_rounded,
                                color: skyAccent,
                                size: 28,
                              ),
                            ),
                            const SizedBox(height: 14),
                            RichText(
                              text: TextSpan(
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                      fontSize: 26,
                                    ),
                                children: const [
                                  TextSpan(
                                    text: 'Strength',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                  TextSpan(
                                    text: 'Maxxing',
                                    style: TextStyle(color: skyAccent),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        // ── Liquid-Glass Auth Card ─────────────────────────
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: LiquidGlassContainer(
                            borderRadius: 28,
                            blurSigma: 18,
                            padding: const EdgeInsets.all(20),
                            child: AutofillGroup(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Segmented Switcher: Sign In | Create Account
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.32),
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color:
                                            Colors.white.withValues(alpha: 0.06),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _ModeTabButton(
                                            label: 'Sign In',
                                            selected: !_isSignUp,
                                            onTap: () => setState(() {
                                              _isSignUp = false;
                                              _errorText = null;
                                            }),
                                          ),
                                        ),
                                        Expanded(
                                          child: _ModeTabButton(
                                            label: 'Create Account',
                                            selected: _isSignUp,
                                            onTap: () => setState(() {
                                              _isSignUp = true;
                                              _errorText = null;
                                            }),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),

                                  // Email Field
                                  Text(
                                    'Email',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          Colors.white.withValues(alpha: 0.78),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _emailCtrl,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.email],
                                    autocorrect: false,
                                    decoration: InputDecoration(
                                      hintText: 'you@example.com',
                                      hintStyle: TextStyle(
                                        color:
                                            Colors.white.withValues(alpha: 0.3),
                                        fontSize: 14,
                                      ),
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 13,
                                      ),
                                      filled: true,
                                      fillColor: const Color(0xB80F172A),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(13),
                                        borderSide: BorderSide(
                                          color: Colors.white
                                              .withValues(alpha: 0.12),
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(13),
                                        borderSide: BorderSide(
                                          color: Colors.white
                                              .withValues(alpha: 0.12),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),

                                  // Password Header + Forgot Password
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Password',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white
                                              .withValues(alpha: 0.78),
                                        ),
                                      ),
                                      if (!_isSignUp)
                                        GestureDetector(
                                          onTap: _openForgotPasswordSheet,
                                          child: const Text(
                                            'Forgot password?',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: skyAccent,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _passwordCtrl,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: [
                                      _isSignUp
                                          ? AutofillHints.newPassword
                                          : AutofillHints.password,
                                    ],
                                    onSubmitted: (_) => _submitEmail(),
                                    decoration: InputDecoration(
                                      hintText: 'At least 6 characters',
                                      hintStyle: TextStyle(
                                        color:
                                            Colors.white.withValues(alpha: 0.3),
                                        fontSize: 14,
                                      ),
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 13,
                                      ),
                                      filled: true,
                                      fillColor: const Color(0xB80F172A),
                                      suffixIconConstraints:
                                          const BoxConstraints(minWidth: 56),
                                      suffixIcon: TextButton(
                                        onPressed: () => setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        ),
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        child: Text(
                                          _obscurePassword ? 'Show' : 'Hide',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white
                                                .withValues(alpha: 0.6),
                                          ),
                                        ),
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(13),
                                        borderSide: BorderSide(
                                          color: Colors.white
                                              .withValues(alpha: 0.12),
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(13),
                                        borderSide: BorderSide(
                                          color: Colors.white
                                              .withValues(alpha: 0.12),
                                        ),
                                      ),
                                    ),
                                  ),

                                  if (_errorText != null) ...[
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.redAccent
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: Colors.redAccent
                                              .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Text(
                                        _errorText!,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFFFCA5A5),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],

                                  const SizedBox(height: 18),

                                  // Primary CTA Button
                                  FilledButton(
                                    onPressed:
                                        _submitting ? null : _submitEmail,
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size.fromHeight(48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                    ),
                                    child: _submitting
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(
                                            _isSignUp
                                                ? 'Create Account'
                                                : 'Sign In',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14.5,
                                            ),
                                          ),
                                  ),

                                  // "or" Divider + Continue with Google BELOW email
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Divider(
                                          color: Colors.white
                                              .withValues(alpha: 0.10),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Text(
                                          'or',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.white
                                                .withValues(alpha: 0.45),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Divider(
                                          color: Colors.white
                                              .withValues(alpha: 0.10),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),

                                  OutlinedButton(
                                    onPressed:
                                        _submitting ? null : _signInWithGoogle,
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      backgroundColor:
                                          Colors.white.withValues(alpha: 0.05),
                                      side: BorderSide(
                                        color: Colors.white
                                            .withValues(alpha: 0.16),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        _GoogleGLogo(size: 18),
                                        SizedBox(width: 10),
                                        Flexible(
                                          child: Text(
                                            'Continue with Google',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        // ── Minimal Offline Action (No extra subtitle clutter) ──
                        if (!widget.isModal)
                          TextButton(
                            onPressed: () {
                              ref
                                  .read(continueOfflineProvider.notifier)
                                  .setContinueOffline(true);
                            },
                            child: Text(
                              'Continue offline  →',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.55),
                              ),
                            ),
                          )
                        else
                          const SizedBox(height: 8),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color:
              selected ? accent.withValues(alpha: 0.30) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected
              ? Border.all(color: accent.withValues(alpha: 0.55))
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color:
                selected ? Colors.white : Colors.white.withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }
}

/// Crisp vector Google 'G' mark rendered without external network/asset files.
class _GoogleGLogo extends StatelessWidget {
  final double size;
  const _GoogleGLogo({this.size = 18});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GoogleGPainter(),
    );
  }
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.20;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    // Red top-left
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.35, 1.65, false, paint);
    // Yellow bottom-left
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.35, 1.25, false, paint);
    // Green bottom-right
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.85, 1.50, false, paint);
    // Blue right + crossbar
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.15, 1.00, false, paint);

    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * 0.50,
        size.height * 0.41,
        size.width * 0.46,
        stroke * 0.92,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 2-step Forgot Password bottom sheet (Request 6-digit recovery OTP → set new password).
class _ForgotPasswordSheet extends StatefulWidget {
  final String initialEmail;
  const _ForgotPasswordSheet({required this.initialEmail});

  @override
  State<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<_ForgotPasswordSheet> {
  late final TextEditingController _emailCtrl =
      TextEditingController(text: widget.initialEmail);
  final _codeCtrl = TextEditingController();
  final _newPwdCtrl = TextEditingController();

  bool _codeSent = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _newPwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter your account email.');
      return;
    }
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await client.auth.resetPasswordForEmail(
        email,
        redirectTo: SupabaseConfig.oauthRedirectUrl,
      );
      if (mounted) setState(() => _codeSent = true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Failed to send reset email.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyAndReset() async {
    final code = _codeCtrl.text.replaceAll(' ', '').trim();
    final newPwd = _newPwdCtrl.text;
    if (code.length < 6) {
      setState(() => _error = 'Enter the 6-digit code from your email.');
      return;
    }
    if (newPwd.length < 6) {
      setState(() => _error = 'New password must be at least 6 characters.');
      return;
    }
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await client.auth.verifyOTP(
        email: _emailCtrl.text.trim(),
        token: code,
        type: OtpType.recovery,
      );
      await client.auth.updateUser(UserAttributes(password: newPwd));
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        const SnackBar(content: Text('Password updated & signed in!')),
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not verify reset code.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _codeSent ? 'New Password' : 'Reset Password',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!_codeSent) ...[
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFFCA5A5),
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _loading ? null : _sendCode,
                  child: Text(_loading ? 'Sending…' : 'Send Reset Code'),
                ),
              ] else ...[
                TextField(
                  controller: _codeCtrl,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    letterSpacing: 4,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: const InputDecoration(
                    labelText: '6-Digit Code from Email',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _newPwdCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New Password',
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFFCA5A5),
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _loading ? null : _verifyAndReset,
                  child: Text(_loading ? 'Updating…' : 'Update Password'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown after Sign-Up when Supabase email confirmation (`mailer_autoconfirm = false`)
/// requires confirming the 6-digit code sent to the user's inbox.
class _VerifySignupOtpSheet extends StatefulWidget {
  final String email;
  const _VerifySignupOtpSheet({required this.email});

  @override
  State<_VerifySignupOtpSheet> createState() => _VerifySignupOtpSheetState();
}

class _VerifySignupOtpSheetState extends State<_VerifySignupOtpSheet> {
  final _codeCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.replaceAll(' ', '').trim();
    if (code.length < 6) {
      setState(() => _error = 'Enter the 6-digit code sent to ${widget.email}.');
      return;
    }
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await client.auth.verifyOTP(
        email: widget.email,
        token: code,
        type: OtpType.signup,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Verification failed.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Confirm Your Email',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'We sent a confirmation email to ${widget.email}. Enter the 6-digit code (or tap the link in your inbox).',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.white.withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _codeCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  letterSpacing: 4,
                  fontWeight: FontWeight.w700,
                ),
                decoration: const InputDecoration(labelText: '6-Digit Code'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFFCA5A5),
                    fontSize: 12,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loading ? null : _verify,
                child: Text(_loading ? 'Verifying…' : 'Verify & Sign In'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable Change Password sheet for authenticated users in Hub / Profile.
Future<void> showChangePasswordSheet(BuildContext context) async {
  final ctrl = TextEditingController();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      bool saving = false;
      String? err;
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                border:
                    Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Change Password',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: ctrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'New Password (min 6 characters)',
                      ),
                    ),
                    if (err != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        err!,
                        style: const TextStyle(
                          color: Color(0xFFFCA5A5),
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              final pwd = ctrl.text;
                              if (pwd.length < 6) {
                                setSheetState(() =>
                                    err = 'Enter at least 6 characters.');
                                return;
                              }
                              final client = SupabaseConfig.clientOrNull;
                              if (client == null) return;
                              setSheetState(() {
                                saving = true;
                                err = null;
                              });
                              try {
                                final messenger =
                                    ScaffoldMessenger.maybeOf(context);
                                final nav = Navigator.of(ctx);
                                await client.auth.updateUser(
                                  UserAttributes(password: pwd),
                                );
                                nav.pop();
                                messenger?.showSnackBar(
                                  const SnackBar(
                                    content: Text('Password updated.'),
                                  ),
                                );
                              } on AuthException catch (e) {
                                setSheetState(() {
                                  saving = false;
                                  err = e.message;
                                });
                              } catch (_) {
                                setSheetState(() {
                                  saving = false;
                                  err = 'Could not update password.';
                                });
                              }
                            },
                      child: Text(saving ? 'Saving…' : 'Update Password'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
