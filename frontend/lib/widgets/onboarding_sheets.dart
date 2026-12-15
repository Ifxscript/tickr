import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../services/solana_web_bridge.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import 'shared_components.dart';

enum _AuthViewMode { main, email, emailOtp, wallet }

const String _googleSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
  <path fill="#4285F4" d="M23.745 12.27c0-.7-.06-1.4-.19-2.07H12v4.51h6.6c-.29 1.52-1.14 2.82-2.4 3.68v3.05h3.88c2.27-2.09 3.665-5.17 3.665-9.17z"/>
  <path fill="#34A853" d="M12 24c3.24 0 5.95-1.08 7.93-2.91l-3.88-3.05c-1.08.72-2.45 1.16-4.05 1.16-3.12 0-5.77-2.11-6.72-4.96H1.29v3.14C3.26 21.3 7.31 24 12 24z"/>
  <path fill="#FBBC05" d="M5.28 14.24c-.24-.72-.38-1.49-.38-2.24s.14-1.52.38-2.24V6.62H1.29C.47 8.24 0 10.06 0 12s.47 3.76 1.29 5.38l3.99-3.14z"/>
  <path fill="#EA4335" d="M12 4.75c1.77 0 3.35.61 4.6 1.8l3.42-3.42C17.95 1.19 15.24 0 12 0 7.31 0 3.26 2.7 1.29 6.62l3.99 3.14c.95-2.85 3.6-4.96 6.72-4.96z"/>
</svg>
''';

/// Responsive Polymarket-style Sign-In Modal:
/// - Compact (< 600px, mobile): Native slide-up bottom sheet with drag handle & swipe-to-dismiss.
/// - Regular (>= 600px, tablet/web): Centered 460px rounded dialog.
Future<bool> showSignInModal(
  BuildContext context, {
  required TailPulseStore store,
  String? actionContext,
}) async {
  final isCompact = MediaQuery.sizeOf(context).width < 600;
  final emailController = TextEditingController();
  final otpController = TextEditingController();
  _AuthViewMode mode = _AuthViewMode.main;
  bool busy = false;
  String busyMessage = 'Connecting with Privy...';

  Widget buildContent(BuildContext ctx, StateSetter setModalState, {required bool isSheet}) {
    final c = ctx.tp;
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    final darkBtnBg = c.subtle;
    final darkBtnBorder = c.border;
    final darkBtnHover = isDark ? const Color(0xFF262629) : const Color(0xFFE0E0E4);
    final footerColor = c.textTertiary;

    Future<void> completeEmbeddedSignIn({String? handle, String? email}) async {
      setModalState(() {
        busy = true;
        busyMessage = 'Provisioning Privy Solana Devnet wallet...';
      });
      try {
        final msg = await store.signUpWithNewDevnetWallet(
          handle: handle,
          email: email,
          autoAirdrop: false,
        );
        if (!ctx.mounted) return;
        Navigator.of(ctx).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
        );
      } catch (e) {
        if (!ctx.mounted) return;
        setModalState(() {
          busy = false;
          busyMessage = '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }

    Future<void> sendPrivyEmailCode() async {
      final email = emailController.text.trim();
      if (!email.contains('@') || email.length < 5) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter a valid email address.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      setModalState(() {
        busy = true;
        busyMessage = 'Sending 6-digit Privy code to $email...';
      });
      final res = await SolanaWebBridge.sendPrivyEmailCode(email);
      if (!ctx.mounted) return;
      if (res.ok) {
        otpController.clear();
        setModalState(() {
          busy = false;
          mode = _AuthViewMode.emailOtp;
        });
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('6-digit Privy verification code sent to $email'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        setModalState(() => busy = false);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.error ?? 'Could not send Privy verification code.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }

    Future<void> verifyPrivyEmailOtp() async {
      final email = emailController.text.trim();
      final code = otpController.text.trim();
      if (code.length < 6) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter the 6-digit code from your email.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      setModalState(() {
        busy = true;
        busyMessage = 'Verifying code with Privy...';
      });
      final res = await SolanaWebBridge.verifyPrivyEmailCode(email, code);
      if (!ctx.mounted) return;
      if (res.ok) {
        await completeEmbeddedSignIn(handle: null, email: email);
      } else {
        setModalState(() => busy = false);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.error ?? 'Invalid 6-digit code.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }

    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isSheet ? 24 : 40,
            isSheet ? 16 : 52,
            isSheet ? 24 : 40,
            isSheet ? MediaQuery.viewInsetsOf(ctx).bottom + 28 : 32,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Clean standalone tickr Isometric Cube Icon.
              const Center(
                child: TickrLogo(size: 54),
              ),
              const SizedBox(height: 22),

              // Bold Centered Title.
              Text(
                mode == _AuthViewMode.email
                    ? 'Continue with Email'
                    : mode == _AuthViewMode.emailOtp
                        ? 'Enter 6-Digit Code'
                        : mode == _AuthViewMode.wallet
                            ? 'Connect Wallet'
                            : (actionContext ?? 'Sign in to start trading'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isSheet ? 23 : 26,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                  letterSpacing: -0.5,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 24),

              if (busy) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 34),
                  child: Column(
                    children: [
                      SizedBox(
                        width: 26,
                        height: 26,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: c.signalGreen,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        busyMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, color: footerColor),
                      ),
                    ],
                  ),
                ),
              ] else if (mode == _AuthViewMode.main) ...[
                // 1. Solid Monochrome Primary Button: Continue with Google (real Privy Google OAuth).
                _PolymarketAuthButton(
                  backgroundColor: c.downFill,
                  hoverColor: c.downFill.withValues(alpha: 0.92),
                  borderColor: Colors.transparent,
                  foregroundColor: c.onDownFill,
                  leading: SvgPicture.string(_googleSvg, width: 20, height: 20),
                  label: 'Continue with Google',
                  onTap: () async {
                    if (busy) return;
                    setModalState(() {
                      busy = true;
                      busyMessage = 'Redirecting to Google via Privy...';
                    });
                    final res = await SolanaWebBridge.startPrivyGoogleOAuth();
                    if (!ctx.mounted) return;
                    if (!res.ok) {
                      setModalState(() => busy = false);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res.error ??
                                  'Enable Google under Privy Dashboard → Authentication → Socials.',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    }
                  },
                ),
                const SizedBox(height: 12),

                // 2. Dark Bordered Button: Continue with Email.
                _PolymarketAuthButton(
                  backgroundColor: darkBtnBg,
                  hoverColor: darkBtnHover,
                  borderColor: darkBtnBorder,
                  foregroundColor: c.textPrimary,
                  leading: Icon(LucideIcons.mail, size: 19, color: c.textPrimary),
                  label: 'Continue with Email',
                  onTap: () => setModalState(() => mode = _AuthViewMode.email),
                ),
                const SizedBox(height: 12),

                // 3. Dark Bordered Button: Connect Wallet/Social (triggers Phantom/Solflare directly!).
                _PolymarketAuthButton(
                  backgroundColor: darkBtnBg,
                  hoverColor: darkBtnHover,
                  borderColor: c.signalGreen.withValues(alpha: 0.4),
                  foregroundColor: c.textPrimary,
                  leading: Icon(LucideIcons.wallet, size: 19, color: c.signalGreen),
                  label: 'Connect Wallet/Social',
                  onTap: () async {
                    if (busy) return;
                    setModalState(() => busy = true);
                    final msg = await store.connectRealSolanaWallet();
                    if (!ctx.mounted) return;
                    if (store.isSignedIn) {
                      Navigator.of(ctx).pop(true);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(msg),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    } else {
                      // No browser wallet detected or user cancelled: show fallback wallet view + toast
                      setModalState(() {
                        busy = false;
                        mode = _AuthViewMode.wallet;
                      });
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(msg),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    }
                  },
                ),
              ] else if (mode == _AuthViewMode.email) ...[
                TextField(
                  controller: emailController,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(fontSize: 15, color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'you@example.com',
                    hintStyle: TextStyle(fontSize: 15, color: footerColor),
                    filled: true,
                    fillColor: darkBtnBg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: darkBtnBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: darkBtnBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.textPrimary),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _PolymarketAuthButton(
                  backgroundColor: c.signalGreen,
                  hoverColor: c.signalGreen.withValues(alpha: 0.9),
                  borderColor: Colors.transparent,
                  foregroundColor: c.onSignalGreen,
                  label: 'Send 6-Digit Privy Code',
                  onTap: sendPrivyEmailCode,
                ),
              ] else if (mode == _AuthViewMode.emailOtp) ...[
                Text(
                  'We sent a 6-digit verification code to ${emailController.text.trim()}.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: c.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: otpController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: TailPulseTheme.mono(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                    letterSpacing: 6,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '000000',
                    hintStyle: TailPulseTheme.mono(
                      fontSize: 22,
                      color: footerColor,
                      letterSpacing: 6,
                    ),
                    filled: true,
                    fillColor: darkBtnBg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: darkBtnBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: darkBtnBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.signalGreen),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _PolymarketAuthButton(
                  backgroundColor: c.signalGreen,
                  hoverColor: c.signalGreen.withValues(alpha: 0.9),
                  borderColor: Colors.transparent,
                  foregroundColor: c.onSignalGreen,
                  label: 'Verify Code & Sign In',
                  onTap: verifyPrivyEmailOtp,
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: sendPrivyEmailCode,
                  child: Text(
                    'Resend 6-digit code',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textSecondary,
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  'Connect a real Solana browser wallet (set to Devnet in Settings → Developer Settings) to sign in and broadcast real Devnet transactions.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: c.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                _PolymarketAuthButton(
                  backgroundColor: c.signalGreen,
                  hoverColor: c.signalGreen.withValues(alpha: 0.9),
                  borderColor: Colors.transparent,
                  foregroundColor: c.onSignalGreen,
                  leading: Icon(LucideIcons.wallet, size: 18, color: c.onSignalGreen),
                  label: 'Connect Phantom / Solflare (Devnet)',
                  onTap: () async {
                    if (busy) return;
                    setModalState(() => busy = true);
                    final msg = await store.connectRealSolanaWallet();
                    if (!ctx.mounted) return;
                    if (store.isSignedIn) {
                      Navigator.of(ctx).pop(true);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(msg),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    } else {
                      setModalState(() => busy = false);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(msg),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    }
                  },
                ),
                const SizedBox(height: 10),
                _PolymarketAuthButton(
                  backgroundColor: darkBtnBg,
                  hoverColor: darkBtnHover,
                  borderColor: darkBtnBorder,
                  foregroundColor: c.textPrimary,
                  label: 'Install Phantom Wallet ↗',
                  onTap: () => SolanaWebBridge.openUrl('https://phantom.app/download'),
                ),
                const SizedBox(height: 10),
                _PolymarketAuthButton(
                  backgroundColor: darkBtnBg,
                  hoverColor: darkBtnHover,
                  borderColor: darkBtnBorder,
                  foregroundColor: c.textPrimary,
                  label: 'Get Real Devnet SOL (Solana Faucet ↗)',
                  onTap: () => SolanaWebBridge.openUrl('https://faucet.solana.com'),
                ),
              ],

              const SizedBox(height: 30),

              // Clean 2-line centered footer with clickable Terms of Use link.
              InkWell(
                onTap: () => showTermsOfUseSheet(ctx),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: 13.5,
                        color: footerColor,
                        height: 1.5,
                      ),
                      children: [
                        const TextSpan(text: "By continuing, you agree to tickr's\n"),
                        const TextSpan(text: 'Devnet demo terms. '),
                        TextSpan(
                          text: 'Review them here',
                          style: TextStyle(
                            color: c.signalGreen,
                            decoration: TextDecoration.underline,
                            decorationColor: c.signalGreen,
                          ),
                        ),
                        const TextSpan(text: '.'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Top-left back button (44x44 accessible hit target).
        if (mode != _AuthViewMode.main)
          Positioned(
            top: isSheet ? 4 : 14,
            left: isSheet ? 8 : 14,
            child: SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                tooltip: 'Back',
                onPressed: busy
                    ? null
                    : () => setModalState(() => mode = _AuthViewMode.main),
                icon: Icon(LucideIcons.arrowLeft, size: 20, color: c.textSecondary),
              ),
            ),
          ),

        // Top-right close × button (44x44 accessible hit target).
        Positioned(
          top: isSheet ? 4 : 14,
          right: isSheet ? 8 : 14,
          child: SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: 'Close',
              onPressed: busy ? null : () => Navigator.of(ctx).pop(false),
              icon: Icon(LucideIcons.x, size: 20, color: c.textSecondary),
            ),
          ),
        ),
      ],
    );
  }

  final bool? result;
  if (isCompact) {
    result = await withMobileSheetChrome<bool>(
      context,
      () => showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: context.tp.chrome,
        barrierColor: Colors.black.withValues(alpha: 0.78),
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => SafeArea(
          top: false,
          child: StatefulBuilder(
            builder: (ctx, setModalState) => buildContent(ctx, setModalState, isSheet: true),
          ),
        ),
      ),
    );
  } else {
    result = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss sign in',
      barrierColor: Colors.black.withValues(alpha: 0.78),
      transitionDuration: const Duration(milliseconds: 180),
      transitionBuilder: (ctx, anim, _, child) {
        if (MediaQuery.disableAnimationsOf(ctx)) return child;
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (ctx, _, __) {
        final c = ctx.tp;
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Material(
              color: Colors.transparent,
              child: StatefulBuilder(
                builder: (ctx, setModalState) {
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: c.border, width: 1),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isDark ? 0.65 : 0.16),
                            blurRadius: 48,
                            offset: const Offset(0, 22),
                          ),
                        ],
                      ),
                      child: buildContent(ctx, setModalState, isSheet: false),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  emailController.dispose();
  otpController.dispose();
  return result == true;
}

class _PolymarketAuthButton extends StatelessWidget {
  const _PolymarketAuthButton({
    required this.backgroundColor,
    required this.hoverColor,
    required this.borderColor,
    required this.foregroundColor,
    required this.label,
    required this.onTap,
    this.leading,
  });

  final Color backgroundColor;
  final Color hoverColor;
  final Color borderColor;
  final Color foregroundColor;
  final String label;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: hoverColor,
        child: SizedBox(
          height: 52,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: foregroundColor,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Responsive Polymarket-style 3-step "How It Works" modal:
/// - Compact (< 600px, mobile): Native slide-up bottom sheet with drag handle.
/// - Regular (>= 600px, tablet/desktop): Centered rounded popup dialog.
Future<void> showHowItWorksSheet(
  BuildContext context, {
  required bool isSignedIn,
  VoidCallback? onStartPlaying,
}) async {
  final isCompact = MediaQuery.sizeOf(context).width < 600;

  Widget buildBody(BuildContext ctx, {required bool isSheet}) {
    final c = ctx.tp;
    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isSheet ? 22 : 36,
            isSheet ? 10 : 40,
            isSheet ? 22 : 36,
            isSheet ? 26 : 32,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'How tickr Works',
                style: TextStyle(
                  fontSize: isSheet ? 22 : 24,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                  letterSpacing: -0.45,
                ),
              ),
              const SizedBox(height: 16),
              const _StepCard(
                stepLabel: '1',
                title: 'Sign Up & Claim Solana Devnet SOL',
                body:
                    'Sign in with Google, Email, or a Solana Devnet wallet to provision your Devnet account and receive free Devnet SOL tokens.',
              ),
              const SizedBox(height: 10),
              const _StepCard(
                stepLabel: '2',
                title: 'Predict UP or DOWN on Verified Memecoins',
                body:
                    'Every pool passes CoinGecko liquidity guardrails. Stake Devnet SOL in 1m, 5m, 15m, or 1h parimutuel pools with live odds.',
              ),
              const SizedBox(height: 10),
              const _StepCard(
                stepLabel: '3',
                title: 'Onchain CoinGecko TWAP Settlement',
                body:
                    'Rounds settle on the final-window CoinGecko TWAP average to defeat last-second manipulation. Winners split the pool minus a 2% fee.',
                highlightStep: true,
              ),
              const SizedBox(height: 20),
              _PolymarketAuthButton(
                backgroundColor: isSignedIn ? c.downFill : c.signalGreen,
                hoverColor: (isSignedIn ? c.downFill : c.signalGreen)
                    .withValues(alpha: 0.9),
                borderColor: Colors.transparent,
                foregroundColor: isSignedIn ? c.onDownFill : c.onSignalGreen,
                label: isSignedIn ? 'Got It' : 'Sign In to Start Trading',
                onTap: () {
                  Navigator.of(ctx).pop();
                  if (!isSignedIn && onStartPlaying != null) {
                    onStartPlaying();
                  }
                },
              ),
            ],
          ),
        ),
        Positioned(
          top: isSheet ? 2 : 14,
          right: isSheet ? 8 : 14,
          child: SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(ctx).pop(),
              icon: Icon(LucideIcons.x, size: 20, color: c.textSecondary),
            ),
          ),
        ),
      ],
    );
  }

  if (isCompact) {
    await withMobileSheetChrome<void>(
      context,
      () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: context.tp.chrome,
        barrierColor: Colors.black.withValues(alpha: 0.78),
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => SafeArea(
          top: false,
          child: buildBody(ctx, isSheet: true),
        ),
      ),
    );
  } else {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss how it works',
      barrierColor: Colors.black.withValues(alpha: 0.78),
      transitionDuration: const Duration(milliseconds: 180),
      transitionBuilder: (ctx, anim, _, child) {
        if (MediaQuery.disableAnimationsOf(ctx)) return child;
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder: (ctx, _, __) {
        final c = ctx.tp;
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Material(
              color: Colors.transparent,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Container(
                  decoration: BoxDecoration(
                    color: c.card,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: c.border, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.65 : 0.16),
                        blurRadius: 48,
                        offset: const Offset(0, 22),
                      ),
                    ],
                  ),
                  child: buildBody(ctx, isSheet: false),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.stepLabel,
    required this.title,
    required this.body,
    this.highlightStep = false,
  });

  final String stepLabel;
  final String title;
  final String body;
  final bool highlightStep;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: highlightStep ? c.signalGreenTint : c.subtle,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: highlightStep ? c.signalGreen : c.border,
              ),
            ),
            child: Text(
              stepLabel,
              style: TailPulseTheme.mono(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: highlightStep ? c.signalGreen : c.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 14,
                    color: c.textSecondary,
                    height: 1.35,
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

/// Responsive Terms of Use & Settlement Rules modal (slide-up on mobile, centered dialog on desktop).
Future<void> showTermsOfUseSheet(BuildContext context) async {
  final isMobile = MediaQuery.sizeOf(context).width < 600;
  if (isMobile) {
    await withMobileSheetChrome<void>(
      context,
      () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) => _TermsOfUseContent(
          isBottomSheet: true,
          onClose: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
    return;
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: _TermsOfUseContent(
          isBottomSheet: false,
          onClose: () => Navigator.of(ctx).pop(),
        ),
      ),
    ),
  );
}

class _TermsOfUseContent extends StatelessWidget {
  const _TermsOfUseContent({
    required this.isBottomSheet,
    required this.onClose,
  });

  final bool isBottomSheet;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Container(
      decoration: BoxDecoration(
        color: isBottomSheet ? c.chrome : c.card,
        borderRadius: isBottomSheet
            ? const BorderRadius.vertical(top: Radius.circular(22))
            : BorderRadius.circular(20),
        border: isBottomSheet ? null : Border.all(color: c.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isBottomSheet)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
            child: Row(
              children: [
                const TickrLogo(size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Terms of Use & Market Rules',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onClose,
                  icon: Icon(LucideIcons.x, size: 18, color: c.textSecondary),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: c.border),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _termsBlock(
                    context,
                    '1. Parimutuel Pool Model & Market-Neutral Seed Vault',
                    'Every tickr. market uses a parimutuel pool where users stake SOL on opposite sides (Up/Down, Yes/No, Contender A/B, or Buys/Sells). To ensure solo traders always have counterparty liquidity on long-tail Solana tokens, each round may be initialized by a market-neutral Protocol Seed Vault staking equal amounts on both sides.',
                  ),
                  _termsBlock(
                    context,
                    '2. One-Sided Round Auto-Refund (0% Fee)',
                    'If a pure peer-to-peer round closes with zero SOL on the opposite side, the round is automatically voided and 100% of every participant\'s stake is refunded immediately with a 0% platform fee.',
                  ),
                  _termsBlock(
                    context,
                    '3. Transparent Fee Schedule',
                    'Settled two-sided pools carry a flat 2% protocol fee deducted before proportional distribution to winners. When using Leaderboard Auto-Copy, a 5% performance share is charged strictly on net profits from winning calls — 0% is charged on losing trades.',
                  ),
                  _termsBlock(
                    context,
                    '4. CoinGecko Oracle & Anti-Manipulation TWAP',
                    'All markets settle deterministically using live CoinGecko Onchain & Market API feeds (final-window TWAP price averaging, 15m DEX swap flow, 1h volume, OHLCV breakout highs, or Top 10 Solana Meme rankings). Final-window TWAP protects rounds against last-second thin-liquidity spikes. Data by CoinGecko API.',
                  ),
                  _termsBlock(
                    context,
                    '5. Solana Devnet Demo & Regulatory Notice',
                    'tickr. currently operates exclusively on Solana Devnet using free test Devnet SOL with zero monetary value. Real-money prediction markets are subject to local financial and gaming regulations; live mainnet deployment is restricted to compliant jurisdictions.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _termsBlock(BuildContext context, String heading, String body) {
    final c = context.tp;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: TextStyle(
              fontSize: 12.5,
              color: c.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
