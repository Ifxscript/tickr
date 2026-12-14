import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/copy_predictor_modal.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/shared_components.dart';

/// Public Onchain Trader Profile — shares tickr.'s exact bare-canvas Profile layout
/// (squircle Identicon + Copy CTA, monospace ticker strip, terminal equity chart, bare activity list).
class TraderProfileScreen extends StatefulWidget {
  const TraderProfileScreen({
    super.key,
    required this.store,
    required this.predictor,
    this.embedded = false,
    this.onBack,
  });

  final TailPulseStore store;
  final LeaderboardEntry predictor;
  final bool embedded;
  final VoidCallback? onBack;

  @override
  State<TraderProfileScreen> createState() => _TraderProfileScreenState();
}

class _TraderProfileScreenState extends State<TraderProfileScreen> {
  String _chartRange = '30d';
  static const _ranges = ['24h', '7d', '30d', 'All'];
  double? _liveBalanceSol;

  @override
  void initState() {
    super.initState();
    _liveBalanceSol = widget.predictor.balanceSol;
    _refreshTraderBalance();
  }

  Future<void> _refreshTraderBalance() async {
    final addr = widget.predictor.walletAddress;
    if (addr == null || addr.isEmpty) return;
    final bal = await widget.store.fetchLiveBalanceForWallet(addr);
    if (bal != null && mounted) {
      setState(() => _liveBalanceSol = bal);
    }
  }

  List<double> _buildEquityCurve(LeaderboardEntry p) {
    if (p.roundsPlayed == 0) return const [0.0, 0.0];
    final rng = Random(p.handle.hashCode);
    final pts = <double>[0.0];
    double acc = 0;
    const steps = 10;
    final avgStep = p.netProfitSol / steps;
    for (int i = 1; i <= steps; i++) {
      if (i == steps) {
        acc = p.netProfitSol;
      } else {
        final jitter = (rng.nextDouble() - 0.35) * avgStep.abs() * 1.4;
        acc += avgStep + jitter;
      }
      pts.add(acc);
    }
    return pts;
  }

  List<_RecentCall> _buildRecentCalls(LeaderboardEntry p) {
    if (p.roundsPlayed == 0) return const [];
    final rng = Random(p.handle.hashCode ^ 0x5A);
    const coins = ['WIF', 'BONK', 'POPCAT', 'FARTCOIN', 'MEW'];
    const tfs = ['1m', '5m', '1m', '15m', '5m'];
    final count = min(5, p.roundsPlayed);
    return List.generate(count, (i) {
      final won = rng.nextDouble() * 100 < p.winRatePct;
      final isUp = rng.nextBool();
      final ownStake = 0.5 + rng.nextInt(4) * 0.5;
      final pnl = won ? ownStake * (0.72 + rng.nextDouble() * 0.35) : -ownStake;
      return _RecentCall(
        symbol: coins[i],
        timeframe: tfs[i],
        direction: isUp ? PredictionDirection.up : PredictionDirection.down,
        ownStakeSol: ownStake,
        netPnlSol: pnl,
        won: won,
        minutesAgo: (i + 1) * 7,
      );
    });
  }

  Future<void> _onCopyTap(BuildContext context) async {
    if (!widget.store.isSignedIn) {
      final signedIn = await showSignInModal(
        context,
        store: widget.store,
        actionContext: 'Sign in to copy ${widget.predictor.handle}',
      );
      if (!signedIn || !context.mounted) return;
    }
    if (!context.mounted) return;
    await showCopyPredictorModal(
      context,
      store: widget.store,
      predictor: widget.predictor,
    );
  }

  String _shortAddressFor(LeaderboardEntry p) {
    final w = p.walletAddress;
    if (w != null && w.length >= 10) {
      return '${w.substring(0, 4)}...${w.substring(w.length - 4)}';
    }
    return p.handle;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreenText = isDark ? Colors.black : Colors.white;
    final predictor = widget.predictor;
    final curve = _buildEquityCurve(predictor);
    final recentCalls = _buildRecentCalls(predictor);
    final shortAddr = _shortAddressFor(predictor);

    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final copying = widget.store.isCopying(predictor.handle);
        final sub = widget.store.subscriptionFor(predictor.handle);
        final positive = predictor.netProfitSol >= 0;

        final bodyContent = LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 820;
            final pad = isDesktop ? 24.0 : 16.0;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad, 16, pad, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.embedded) ...[
                              Align(
                                alignment: Alignment.centerLeft,
                                child: InkWell(
                                  onTap: widget.onBack ??
                                      () => Navigator.of(context).maybePop(),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                      horizontal: 2,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          LucideIcons.arrowLeft,
                                          size: 15,
                                          color: c.textSecondary,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Leaderboard',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: c.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],

                            // 1. Bare Identity Row (identical to My Profile)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                SolanaIdenticon(
                                  seed: predictor.handle,
                                  size: 48,
                                  borderRadius: 14,
                                  padding: 6,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              predictor.handle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.w800,
                                                color: c.textPrimary,
                                                letterSpacing: -0.4,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                          if (predictor.isBot)
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: c.subtle,
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: c.border),
                                              ),
                                              child: Text(
                                                'MM BOT',
                                                style: TailPulseTheme.mono(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: c.textSecondary,
                                                ),
                                              ),
                                            )
                                          else
                                            Icon(
                                              LucideIcons.badgeCheck,
                                              size: 15,
                                              color: c.signalGreen,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '$shortAddr · Rank #${predictor.rank}',
                                        style: TailPulseTheme.mono(
                                          fontSize: 12,
                                          color: c.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  height: 36,
                                  child: FilledButton(
                                    onPressed: () => _onCopyTap(context),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: copying
                                          ? c.signalGreenTint
                                          : c.signalGreen,
                                      foregroundColor:
                                          copying ? c.signalGreen : onGreenText,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                    child: Text(
                                      copying ? 'Copying ✓' : 'Copy Trader',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            if (copying && sub != null) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: c.signalGreen,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Auto-copying · ${sub.remainingBudgetSol.toStringAsFixed(2)} SOL left · ${sub.stakePerRoundSol.toStringAsFixed(2)} SOL/call',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TailPulseTheme.mono(
                                        fontSize: 11.5,
                                        color: c.signalGreen,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => widget.store
                                        .stopCopyingPredictor(predictor.handle),
                                    style: TextButton.styleFrom(
                                      foregroundColor: isDark
                                          ? const Color(0xFFEF4444)
                                          : const Color(0xFFDC2626),
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                    ),
                                    child: const Text(
                                      'Stop',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],

                            const SizedBox(height: 16),

                            // 2. Same Monospace Ticker Stats Strip (bare, hairline-divided)
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                border: Border.symmetric(
                                  horizontal: BorderSide(
                                    color: c.border.withValues(alpha: 0.55),
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  _tickerMetric(
                                    c,
                                    'WIN RATE',
                                    '${predictor.winRatePct.toStringAsFixed(0)}%',
                                    highlight: predictor.winRatePct >= 60,
                                  ),
                                  _vSep(c),
                                  _tickerMetric(
                                    c,
                                    'CALLS',
                                    '${predictor.roundsPlayed}',
                                  ),
                                  _vSep(c),
                                  _tickerMetric(
                                    c,
                                    'STREAK',
                                    '${predictor.streak}W',
                                    highlight: predictor.streak >= 2,
                                  ),
                                  _vSep(c),
                                  _tickerMetric(
                                    c,
                                    'COPIERS',
                                    '${predictor.copierCount}',
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 16),

                            // 3. Hero SOL Balance + Net P&L Pill + Range Capsule + Terminal Equity Chart
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${(_liveBalanceSol ?? predictor.balanceSol).toStringAsFixed(2)} SOL',
                                      style: TailPulseTheme.mono(
                                        fontSize: 30,
                                        fontWeight: FontWeight.w800,
                                        color: c.textPrimary,
                                        letterSpacing: -0.9,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: (positive ? c.signalGreen : c.textSecondary)
                                                .withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '${positive ? '+' : ''}${predictor.netProfitSol.toStringAsFixed(2)} SOL',
                                            style: TailPulseTheme.mono(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: positive ? c.signalGreen : c.textSecondary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '$_chartRange net P&L',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: c.textTertiary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.all(2.5),
                                  decoration: BoxDecoration(
                                    color: c.subtle,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: c.border.withValues(alpha: 0.7),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: _ranges.map((r) {
                                      final selected = _chartRange == r;
                                      return GestureDetector(
                                        onTap: () => setState(() => _chartRange = r),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: selected
                                                ? c.card
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            r,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: selected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: selected
                                                  ? c.textPrimary
                                                  : c.textTertiary,
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 12),

                            SizedBox(
                              height: 100,
                              child: CustomPaint(
                                painter: _TraderEquityPainter(
                                  points: curve,
                                  lineColor: positive ? c.signalGreen : c.textSecondary,
                                  baselineColor: c.border,
                                ),
                                size: Size.infinite,
                              ),
                            ),

                            const SizedBox(height: 18),
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: c.border.withValues(alpha: 0.55),
                            ),
                            const SizedBox(height: 12),

                            Text(
                              'Recent Calls',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                        ),
                      ),
                    ),

                    // 4. Bare Hairline-Separated Recent Calls
                    if (recentCalls.isEmpty)
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: pad, vertical: 14),
                        sliver: SliverToBoxAdapter(
                          child: Text(
                            'No settled predictions yet.',
                            style: TextStyle(fontSize: 13, color: c.textSecondary),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: pad),
                        sliver: SliverList.separated(
                          itemCount: recentCalls.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            thickness: 1,
                            color: c.border.withValues(alpha: 0.45),
                          ),
                          itemBuilder: (context, index) {
                            final call = recentCalls[index];
                            final isUp = call.direction == PredictionDirection.up;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${call.symbol} · ${call.timeframe}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          color: c.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        '${isUp ? "▲ UP" : "▼ DOWN"} · ${call.ownStakeSol.toStringAsFixed(1)} SOL · ${call.minutesAgo}m ago',
                                        style: TailPulseTheme.mono(
                                          fontSize: 11.5,
                                          color: c.textTertiary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  '${call.netPnlSol >= 0 ? "+" : ""}${call.netPnlSol.toStringAsFixed(2)} SOL',
                                  style: TailPulseTheme.mono(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: call.won ? c.signalGreen : c.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),

                    const SliverToBoxAdapter(child: CoinGeckoAttributionFooter()),
                  ],
                ),
              ),
            );
          },
        );

        if (widget.embedded) {
          return bodyContent;
        }

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Text(predictor.handle),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(height: 1, thickness: 1, color: c.border),
            ),
          ),
          body: SafeArea(child: bodyContent),
        );
      },
    );
  }

  Widget _tickerMetric(
    TailPulseColors c,
    String label,
    String value, {
    bool highlight = false,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TailPulseTheme.mono(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: c.textTertiary,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TailPulseTheme.mono(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: highlight ? c.signalGreen : c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _vSep(TailPulseColors c) {
    return Container(
      width: 1,
      height: 24,
      color: c.border.withValues(alpha: 0.55),
    );
  }
}

class _RecentCall {
  const _RecentCall({
    required this.symbol,
    required this.timeframe,
    required this.direction,
    required this.ownStakeSol,
    required this.netPnlSol,
    required this.won,
    required this.minutesAgo,
  });

  final String symbol;
  final String timeframe;
  final PredictionDirection direction;
  final double ownStakeSol;
  final double netPnlSol;
  final bool won;
  final int minutesAgo;
}

class _TraderEquityPainter extends CustomPainter {
  const _TraderEquityPainter({
    required this.points,
    required this.lineColor,
    required this.baselineColor,
  });

  final List<double> points;
  final Color lineColor;
  final Color baselineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final pts = points.length >= 2 ? points : [0.0, 0.0];
    double minV = 0.0;
    double maxV = 0.0;
    for (final p in pts) {
      if (p < minV) minV = p;
      if (p > maxV) maxV = p;
    }
    final flat = (maxV - minV).abs() < 1e-6;
    final range = flat ? 1.0 : (maxV - minV);
    const padY = 12.0;
    final usableH = (size.height - padY * 2).clamp(1.0, double.infinity);

    double yFor(double v) =>
        flat ? size.height * 0.55 : padY + (1.0 - ((v - minV) / range)) * usableH;

    final baseY = yFor(0.0);
    final dashPaint = Paint()
      ..color = baselineColor
      ..strokeWidth = 1;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, baseY),
        Offset((x + 4).clamp(0, size.width), baseY),
        dashPaint,
      );
      x += 8;
    }

    final path = Path();
    final stepX = (size.width - 8) / (pts.length - 1);
    Offset lastPt = Offset.zero;
    for (int i = 0; i < pts.length; i++) {
      final pt = Offset(i * stepX, yFor(pts[i]));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
      lastPt = pt;
    }

    final fillPath = Path.from(path)
      ..lineTo(lastPt.dx, size.height)
      ..lineTo(0, size.height)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.16),
          lineColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    canvas.drawCircle(lastPt, 7.5, Paint()..color = lineColor.withValues(alpha: 0.2));
    canvas.drawCircle(lastPt, 3.5, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _TraderEquityPainter old) {
    return old.points != points || old.lineColor != lineColor;
  }
}
