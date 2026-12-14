import 'package:flutter/material.dart';
import '../theme/tailpulse_theme.dart';
import 'shared_components.dart';

/// Full-screen black loading screen featuring the tickr isometric cube + "tickr."
/// wordmark and a minimal Signal Green progress bar. Matches web/index.html 1:1.
class TickrSplashScreen extends StatelessWidget {
  const TickrSplashScreen({
    super.key,
    this.statusLabel,
  });

  final String? statusLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      backgroundColor: c.canvas,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TickrLogo(size: 40),
                const SizedBox(width: 12),
                Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                      letterSpacing: -0.9,
                      height: 1.0,
                    ),
                    children: [
                      const TextSpan(text: 'tickr'),
                      TextSpan(
                        text: '.',
                        style: TextStyle(color: c.signalGreen),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 26),
            SizedBox(
              width: 120,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 2.5,
                  value: reduceMotion ? 1.0 : null,
                  backgroundColor: c.subtle,
                  valueColor: AlwaysStoppedAnimation<Color>(c.signalGreen),
                ),
              ),
            ),
            if (statusLabel != null) ...[
              const SizedBox(height: 14),
              Text(
                statusLabel!,
                style: TailPulseTheme.mono(
                  fontSize: 12,
                  color: c.textTertiary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
