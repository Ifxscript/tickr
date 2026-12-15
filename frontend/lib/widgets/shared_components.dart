import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/market_models.dart';
import '../services/solana_web_bridge.dart';
import '../theme/tailpulse_theme.dart';
import 'onboarding_sheets.dart';

/// Syncs iOS Safari's bottom safe-area / Liquid Glass chrome background to the
/// modal sheet surface color (#121212 dark / #F5F5F5 light) while a mobile
/// slide-up sheet is open, then restores the canvas color (#000000 / #FFFFFF).
Future<T?> withMobileSheetChrome<T>(
  BuildContext context,
  Future<T?> Function() openSheet,
) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  SolanaWebBridge.setChromeBg(isDark ? '#121212' : '#F5F5F5');
  try {
    return await openSheet();
  } finally {
    SolanaWebBridge.setChromeBg(isDark ? '#121212' : '#F5F5F5');
  }
}

/// Crisp isometric cube vector logo for tickr (Signal Green top face, primary side faces, crisp seams).
class TickrLogo extends StatelessWidget {
  const TickrLogo({
    super.key,
    this.size = 26,
    this.faceColor,
    this.topFaceColor,
    this.seamColor,
  });

  final double size;
  final Color? faceColor;
  final Color? topFaceColor;
  final Color? seamColor;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _TickrCubePainter(
          faceColor: faceColor ?? c.textPrimary,
          topFaceColor: topFaceColor ?? c.signalGreen,
          seamColor: seamColor ?? c.canvas,
        ),
      ),
    );
  }
}

class _TickrCubePainter extends CustomPainter {
  const _TickrCubePainter({
    required this.faceColor,
    required this.topFaceColor,
    required this.seamColor,
  });

  final Color faceColor;
  final Color topFaceColor;
  final Color seamColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Isometric hexagon vertices of the cube.
    final top = Offset(w * 0.50, h * 0.08);
    final topLeft = Offset(w * 0.12, h * 0.28);
    final topRight = Offset(w * 0.88, h * 0.28);
    final center = Offset(w * 0.50, h * 0.48);
    final botLeft = Offset(w * 0.12, h * 0.72);
    final botRight = Offset(w * 0.88, h * 0.72);
    final bottom = Offset(w * 0.50, h * 0.92);

    // Side faces (left & right) in primary monochrome.
    final sides = Path()
      ..moveTo(topLeft.dx, topLeft.dy)
      ..lineTo(center.dx, center.dy)
      ..lineTo(topRight.dx, topRight.dy)
      ..lineTo(botRight.dx, botRight.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..lineTo(botLeft.dx, botLeft.dy)
      ..close();
    canvas.drawPath(sides, Paint()..color = faceColor);

    // Top face in Signal Green.
    final topFace = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(topRight.dx, topRight.dy)
      ..lineTo(center.dx, center.dy)
      ..lineTo(topLeft.dx, topLeft.dy)
      ..close();
    canvas.drawPath(topFace, Paint()..color = topFaceColor);

    // Crisp seam lines (Y-edges + diagonal top box seam).
    final seamPaint = Paint()
      ..color = seamColor
      ..strokeWidth = (w * 0.075).clamp(1.4, 3.2)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Inner Y edges separating Top, Left, and Right faces.
    canvas.drawLine(topLeft, center, seamPaint);
    canvas.drawLine(topRight, center, seamPaint);
    canvas.drawLine(center, bottom, seamPaint);

    // Top-face center box seam (midpoint of top-topLeft to midpoint of topRight-center).
    final seamStart = Offset.lerp(top, topLeft, 0.5)!;
    final seamEnd = Offset.lerp(topRight, center, 0.5)!;
    canvas.drawLine(seamStart, seamEnd, seamPaint);
  }

  @override
  bool shouldRepaint(covariant _TickrCubePainter oldDelegate) =>
      oldDelegate.faceColor != faceColor ||
      oldDelegate.topFaceColor != topFaceColor ||
      oldDelegate.seamColor != seamColor;
}

/// Real CoinGecko token logo avatar with clean monogram fallback when offline or loading.
class TokenAvatar extends StatelessWidget {
  const TokenAvatar({
    super.key,
    required this.symbol,
    this.imageUrl,
    this.size = 38,
    this.borderRadius = 10,
    this.circular = false,
  });

  final String symbol;
  final String? imageUrl;
  final double size;
  final double borderRadius;
  final bool circular;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final radius = BorderRadius.circular(circular ? size / 2 : borderRadius);
    final monogram = symbol.substring(0, symbol.length >= 2 ? 2 : 1);

    Widget fallback() => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.subtle,
            borderRadius: radius,
            border: Border.all(color: c.border),
          ),
          child: Text(
            monogram,
            style: TailPulseTheme.mono(
              fontSize: (size * 0.34).clamp(10, 15),
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
        );

    final url = imageUrl;
    if (url == null || url.isEmpty) return fallback();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: radius,
        border: Border.all(color: c.border),
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback(),
        ),
      ),
    );
  }
}

/// Polymarket-style semi-circular probability arc gauge (strictly Black, White & Signal Green).
class UpChanceArcGauge extends StatelessWidget {
  const UpChanceArcGauge({
    super.key,
    required this.upShare,
    this.subtitle = 'Up',
    this.size = 54,
  });

  final double upShare;
  final String subtitle;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final pct = (upShare * 100).round().clamp(1, 99);

    return Semantics(
      label: '$pct percent up',
      child: SizedBox(
        width: size,
        height: size * 0.78,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            CustomPaint(
              size: Size(size, size * 0.78),
              painter: _ArcGaugePainter(
                progress: upShare.clamp(0.02, 0.98),
                activeColor: c.signalGreen,
                trackColor: c.border,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$pct%',
                    style: TailPulseTheme.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: c.textTertiary,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArcGaugePainter extends CustomPainter {
  _ArcGaugePainter({
    required this.progress,
    required this.activeColor,
    required this.trackColor,
  });

  final double progress;
  final Color activeColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      (size.width - stroke),
    );
    const startAngle = math.pi * 0.92;
    const sweepTotal = math.pi * 1.16;

    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final activePaint = Paint()
      ..color = activeColor
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepTotal, false, trackPaint);
    canvas.drawArc(rect, startAngle, sweepTotal * progress, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _ArcGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.trackColor != trackColor;
}

/// Deterministic 5x5 symmetric geometric Identicon from a Solana public key.
class SolanaIdenticon extends StatelessWidget {
  const SolanaIdenticon({
    super.key,
    required this.seed,
    this.size = 38,
    this.borderRadius = 10,
    this.padding = 5,
  });

  final String seed;
  final double size;
  final double borderRadius;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: c.border),
      ),
      child: CustomPaint(
        painter: _IdenticonPainter(
          seed: seed.isEmpty ? 'tailpulse' : seed,
          primaryColor: c.textPrimary,
          accentColor: c.signalGreen,
        ),
      ),
    );
  }
}

class _IdenticonPainter extends CustomPainter {
  _IdenticonPainter({
    required this.seed,
    required this.primaryColor,
    required this.accentColor,
  });

  final String seed;
  final Color primaryColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 5;
    int hash = 0;
    for (int i = 0; i < seed.length; i++) {
      hash = (hash * 31 + seed.codeUnitAt(i)) & 0x7fffffff;
    }

    for (int row = 0; row < 5; row++) {
      for (int col = 0; col < 3; col++) {
        final bit = (hash >> ((row * 3 + col) % 28)) & 1;
        if (bit == 1) {
          final isAccent = (row == 2 && col == 2) || ((row + col) == 3);
          final paint = Paint()..color = isAccent ? accentColor : primaryColor;
          final rectLeft = RRect.fromRectAndRadius(
            Rect.fromLTWH(col * cell + 0.8, row * cell + 0.8, cell - 1.6, cell - 1.6),
            const Radius.circular(2),
          );
          canvas.drawRRect(rectLeft, paint);
          if (col != 2) {
            final mirrorCol = 4 - col;
            final rectRight = RRect.fromRectAndRadius(
              Rect.fromLTWH(
                mirrorCol * cell + 0.8,
                row * cell + 0.8,
                cell - 1.6,
                cell - 1.6,
              ),
              const Radius.circular(2),
            );
            canvas.drawRRect(rectRight, paint);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _IdenticonPainter oldDelegate) =>
      oldDelegate.seed != seed;
}

class BalancePill extends StatelessWidget {
  const BalancePill({
    super.key,
    required this.balanceSol,
    required this.isDevnet,
    this.onTap,
  });

  final double balanceSol;
  final bool isDevnet;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Semantics(
      button: onTap != null,
      label: 'Balance ${balanceSol.toStringAsFixed(2)} SOL, ${isDevnet ? "Devnet" : "Play mode"}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.signalGreen,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${balanceSol.toStringAsFixed(2)} SOL',
                style: TailPulseTheme.mono(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LiquidityBadge extends StatelessWidget {
  const LiquidityBadge({
    super.key,
    required this.market,
    this.onTap,
  });

  final MemecoinMarket market;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final verified = market.tier == LiquidityTier.verified;
    return Semantics(
      button: onTap != null,
      label: '${market.tier.label} liquidity ${formatCompactUsd(market.liquidityUsd)} on ${market.dexName}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: verified ? c.signalGreenTint : c.subtle,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: verified ? c.signalGreen.withValues(alpha: 0.4) : c.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                verified ? Icons.verified_outlined : Icons.shield_outlined,
                size: 13,
                color: verified ? c.signalGreen : c.textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                '${formatCompactUsd(market.liquidityUsd)} Liq',
                style: TailPulseTheme.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: verified ? c.signalGreen : c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Parimutuel UP (Signal Green) vs DOWN (Crisp Monochrome) pool split bar.
class PoolSplitBar extends StatelessWidget {
  const PoolSplitBar({
    super.key,
    required this.upShare,
    required this.upMultiplier,
    required this.downMultiplier,
    this.sideALabel = '▲ UP',
    this.sideBLabel = '▼ DOWN',
    this.compact = false,
  });

  final double upShare;
  final double upMultiplier;
  final double downMultiplier;
  final String sideALabel;
  final String sideBLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final upPct = (upShare * 100).round();
    final downPct = 100 - upPct;

    return Semantics(
      label: 'Pool split: $upPct percent up at ${upMultiplier.toStringAsFixed(2)}x, $downPct percent down at ${downMultiplier.toStringAsFixed(2)}x',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$sideALabel $upPct% · ${upMultiplier.toStringAsFixed(2)}x',
                style: TailPulseTheme.mono(
                  fontSize: compact ? 12 : 13,
                  fontWeight: FontWeight.w600,
                  color: c.signalGreen,
                ),
              ),
              Text(
                '$sideBLabel $downPct% · ${downMultiplier.toStringAsFixed(2)}x',
                style: TailPulseTheme.mono(
                  fontSize: compact ? 12 : 13,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: compact ? 5 : 8,
              child: Row(
                children: [
                  Expanded(
                    flex: upPct.clamp(5, 95),
                    child: Container(color: c.signalGreen),
                  ),
                  Container(width: 2, color: c.canvas),
                  Expanded(
                    flex: downPct.clamp(5, 95),
                    child: Container(color: c.downFill),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CoinGeckoAttributionFooter extends StatelessWidget {
  const CoinGeckoAttributionFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 720;
        final padH = isDesktop ? 24.0 : 16.0;

        Widget link(String label, VoidCallback onTap) {
          return InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: c.textSecondary,
                ),
              ),
            ),
          );
        }

        final brandBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const TickrLogo(size: 22),
                const SizedBox(width: 7),
                Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                      letterSpacing: -0.4,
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
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: c.signalGreenTint,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'DEVNET',
                    style: TailPulseTheme.mono(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: c.signalGreen,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Long-tail Solana memecoin prediction arena · Fixed-odds House Vault & Combos.',
              style: TextStyle(
                fontSize: 12,
                color: c.textTertiary,
                height: 1.4,
              ),
            ),
          ],
        );

        final linksBlock = Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            link(
              'How it works',
              () => showHowItWorksSheet(context, isSignedIn: true),
            ),
            link(
              'Terms of Use',
              () => showTermsOfUseSheet(context),
            ),
            link(
              'Solana Explorer',
              () => SolanaWebBridge.openUrl('https://explorer.solana.com/?cluster=devnet'),
            ),
            link(
              'CoinGecko API',
              () => SolanaWebBridge.openUrl('https://www.coingecko.com/en/api'),
            ),
          ],
        );

        return Container(
          margin: const EdgeInsets.only(top: 28),
          padding: EdgeInsets.fromLTRB(padH, 22, padH, 24),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: c.border.withValues(alpha: 0.7))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isDesktop)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: brandBlock),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 6,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: linksBlock,
                      ),
                    ),
                  ],
                )
              else ...[
                brandBlock,
                const SizedBox(height: 12),
                linksBlock,
              ],
              const SizedBox(height: 16),
              Divider(height: 1, color: c.border.withValues(alpha: 0.5)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c.signalGreen,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'Data by CoinGecko API · Solana Onchain Pools',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: c.textTertiary,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '© 2026 tickr. · Solana Devnet · Test SOL only',
                    style: TailPulseTheme.mono(
                      fontSize: 11,
                      color: c.textTertiary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

void showSafetyGuardrailsSheet(BuildContext context, MemecoinMarket market) {
  Widget buildBody(BuildContext ctx, {required bool isDialog}) {
    final c = ctx.tp;
    final verified = market.tier == LiquidityTier.verified;
    return Container(
      constraints: const BoxConstraints(maxWidth: 440),
      padding: EdgeInsets.fromLTRB(20, isDialog ? 18 : 8, 20, 22),
      decoration: BoxDecoration(
        color: c.chrome,
        borderRadius: isDialog
            ? BorderRadius.circular(20)
            : const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${market.symbol} Guardrails',
                style: Theme.of(ctx).textTheme.headlineMedium,
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(ctx).pop(),
                icon: Icon(Icons.close, color: c.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Every market passes CoinGecko onchain liquidity checks and settles via final-window TWAP to block last-second manipulation.',
            style: Theme.of(ctx).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          _GuardrailRow(
            label: 'Eligibility Tier',
            value: verified ? 'Verified (Deep Pool)' : 'Watch (Elevated Volatility)',
            highlight: verified,
          ),
          _GuardrailRow(
            label: 'Pool Liquidity',
            value: formatCompactUsd(market.liquidityUsd),
          ),
          _GuardrailRow(
            label: '24h Volume',
            value: formatCompactUsd(market.volume24hUsd),
          ),
          _GuardrailRow(
            label: 'Primary Solana DEX',
            value: market.dexName,
          ),
          _GuardrailRow(
            label: 'Settlement Method',
            value: 'Final ${market.timeframe.twapWindowSeconds}s CoinGecko TWAP',
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: c.downFill,
                foregroundColor: c.onDownFill,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }

  final isDesktop = MediaQuery.sizeOf(context).width >= 680;
  if (isDesktop) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: buildBody(ctx, isDialog: true),
      ),
    );
    return;
  }

  withMobileSheetChrome<void>(
    context,
    () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(top: false, child: buildBody(ctx, isDialog: false)),
    ),
  );
}

class _GuardrailRow extends StatelessWidget {
  const _GuardrailRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 15, color: c.textSecondary)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TailPulseTheme.mono(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: highlight ? c.signalGreen : c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
