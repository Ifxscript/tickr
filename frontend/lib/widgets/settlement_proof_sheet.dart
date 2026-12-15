import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../theme/tailpulse_theme.dart';
import 'shared_components.dart';

/// Shared adaptive presenter: centered pop-up modal on desktop (>= 680px),
/// compact solid bottom sheet on mobile (< 680px).
Future<void> _presentResultModal(
  BuildContext context, {
  required Widget Function(BuildContext ctx, bool isDialog) builder,
}) {
  final isDesktop = MediaQuery.sizeOf(context).width >= 680;
  if (isDesktop) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: builder(ctx, true),
      ),
    );
  }
  return withMobileSheetChrome<void>(
    context,
    () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(top: false, child: builder(ctx, false)),
    ),
  );
}

/// Clean WON / LOST result popup when a Single bet settles on the backend.
Future<void> showSingleResultModal(
  BuildContext context, {
  required SettledSingleBetRecord bet,
  VoidCallback? onPlayAgain,
}) {
  final isUp = bet.direction == PredictionDirection.up;
  final pickLabel = '${isUp ? "▲ UP" : "▼ DOWN"} · ${bet.lockedOdds.toStringAsFixed(2)}x';
  return _presentResultModal(
    context,
    builder: (ctx, isDialog) => _ResultCard(
      isDialog: isDialog,
      won: bet.won,
      amountText: bet.won
          ? '+${bet.payoutSol.toStringAsFixed(3)} SOL'
          : '-${bet.stakeSol.toStringAsFixed(2)} SOL',
      title: '${bet.symbol} · ${bet.timeframeLabel}',
      subtitle: pickLabel,
      stakeSol: bet.stakeSol,
      payoutSol: bet.won ? bet.payoutSol : 0.0,
      primaryLabel: onPlayAgain != null ? 'Play Again' : 'Done',
      onPrimary: () {
        Navigator.of(ctx).pop();
        onPlayAgain?.call();
      },
      onClose: () => Navigator.of(ctx).pop(),
    ),
  );
}

/// Clean WON / LOST result popup when a Combo bet settles on the backend.
Future<void> showComboResultModal(
  BuildContext context, {
  required ComboBetRecord combo,
}) {
  final won = combo.status == 'WON';
  return _presentResultModal(
    context,
    builder: (ctx, isDialog) => _ResultCard(
      isDialog: isDialog,
      won: won,
      amountText: won
          ? '+${combo.potentialPayoutSol.toStringAsFixed(3)} SOL'
          : '-${combo.stakeSol.toStringAsFixed(2)} SOL',
      title: '${combo.legs.length}-Leg Combo',
      subtitle: '${combo.totalOdds.toStringAsFixed(2)}x Combined Odds',
      stakeSol: combo.stakeSol,
      payoutSol: won ? combo.potentialPayoutSol : 0.0,
      legs: combo.legs,
      primaryLabel: 'Done',
      onPrimary: () => Navigator.of(ctx).pop(),
      onClose: () => Navigator.of(ctx).pop(),
    ),
  );
}

/// Clean WON / LOST result popup for local/arena single round settlement.
Future<void> showSettlementProofSheet(
  BuildContext context, {
  required SettledRoundRecord record,
  VoidCallback? onPlayNextRound,
  VoidCallback? onBackToMarkets,
}) {
  final upWon = record.winningDirection == PredictionDirection.up;
  final isWin = record.userWon;
  final participated = record.userParticipated;

  return _presentResultModal(
    context,
    builder: (ctx, isDialog) => _ResultCard(
      isDialog: isDialog,
      won: participated ? isWin : upWon,
      neutralLabel: participated ? null : (upWon ? '▲ UP WON' : '▼ DOWN WON'),
      amountText: participated
          ? (isWin
              ? '+${record.userPayoutSol.toStringAsFixed(3)} SOL'
              : '-${record.userStakeSol.toStringAsFixed(2)} SOL')
          : '${record.priceChangePct >= 0 ? "+" : ""}${record.priceChangePct.toStringAsFixed(2)}%',
      title: '${record.symbol} · ${record.timeframe.label}',
      subtitle: participated
          ? (record.userDirection == PredictionDirection.up ? 'Picked ▲ UP' : 'Picked ▼ DOWN')
          : 'Round Settled',
      stakeSol: participated ? record.userStakeSol : null,
      payoutSol: participated ? (isWin ? record.userPayoutSol : 0.0) : null,
      primaryLabel: onPlayNextRound != null ? 'Play Next Round' : 'Done',
      secondaryLabel: onBackToMarkets != null ? 'Markets' : null,
      onPrimary: onPlayNextRound ?? () => Navigator.of(ctx).pop(),
      onSecondary: onBackToMarkets,
      onClose: () => Navigator.of(ctx).pop(),
    ),
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.isDialog,
    required this.won,
    required this.amountText,
    required this.title,
    required this.subtitle,
    required this.primaryLabel,
    required this.onPrimary,
    required this.onClose,
    this.neutralLabel,
    this.stakeSol,
    this.payoutSol,
    this.legs,
    this.secondaryLabel,
    this.onSecondary,
  });

  final bool isDialog;
  final bool won;
  final String? neutralLabel;
  final String amountText;
  final String title;
  final String subtitle;
  final double? stakeSol;
  final double? payoutSol;
  final List<ComboLegRecord>? legs;
  final String primaryLabel;
  final String? secondaryLabel;
  final VoidCallback onPrimary;
  final VoidCallback? onSecondary;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final accent = won ? c.signalGreen : c.signalRed;
    final accentTint = won ? c.signalGreenTint : c.signalRedTint;
    final badgeText = neutralLabel ?? (won ? 'YOU WON' : 'YOU LOST');

    return Container(
      constraints: const BoxConstraints(maxWidth: 400),
      padding: EdgeInsets.fromLTRB(22, isDialog ? 20 : 14, 22, 22),
      decoration: BoxDecoration(
        color: c.chrome,
        borderRadius: isDialog
            ? BorderRadius.circular(22)
            : const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top close button
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              onTap: onClose,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(LucideIcons.x, size: 18, color: c.textTertiary),
              ),
            ),
          ),

          // Big unmistakable WON / LOST icon + headline
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: accentTint,
                shape: BoxShape.circle,
              ),
              child: Icon(
                won ? LucideIcons.check : LucideIcons.x,
                size: 28,
                color: accent,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            badgeText,
            textAlign: TextAlign.center,
            style: TailPulseTheme.mono(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: accent,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            amountText,
            textAlign: TextAlign.center,
            style: TailPulseTheme.mono(
              fontSize: 32,
              fontWeight: FontWeight.w900,
              color: accent,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$title · $subtitle',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: c.textSecondary,
            ),
          ),

          // Combo legs summary (only if combo)
          if (legs != null && legs!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  for (int i = 0; i < legs!.length; i++) ...[
                    _legRow(c, legs![i]),
                    if (i < legs!.length - 1) const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ],

          // Crisp Stake -> Payout bar
          if (stakeSol != null && payoutSol != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('STAKE', style: TailPulseTheme.mono(fontSize: 10, color: c.textTertiary)),
                      const SizedBox(height: 2),
                      Text(
                        '${stakeSol!.toStringAsFixed(2)} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('PAYOUT', style: TailPulseTheme.mono(fontSize: 10, color: c.textTertiary)),
                      const SizedBox(height: 2),
                      Text(
                        '${payoutSol!.toStringAsFixed(3)} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: won ? c.signalGreen : c.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Action buttons
          if (secondaryLabel != null && onSecondary != null)
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: onSecondary,
                      style: FilledButton.styleFrom(
                        backgroundColor: c.subtle,
                        foregroundColor: c.textPrimary,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        secondaryLabel!,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: onPrimary,
                      style: FilledButton.styleFrom(
                        backgroundColor: won ? c.signalGreen : c.textPrimary,
                        foregroundColor: won ? c.onSignalGreen : c.canvas,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        primaryLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: onPrimary,
                style: FilledButton.styleFrom(
                  backgroundColor: won ? c.signalGreen : c.textPrimary,
                  foregroundColor: won ? c.onSignalGreen : c.canvas,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  primaryLabel,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _legRow(TailPulseColors c, ComboLegRecord leg) {
    final lWon = leg.status == 'WON';
    final lLost = leg.status == 'LOST';
    final color = lWon ? c.signalGreen : (lLost ? c.signalRed : c.textTertiary);
    return Row(
      children: [
        Icon(
          lWon ? LucideIcons.check : (lLost ? LucideIcons.x : LucideIcons.clock),
          size: 14,
          color: color,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${leg.symbol} · ${leg.sideLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
        ),
        Text(
          '${leg.lockedOdds.toStringAsFixed(2)}x',
          style: TailPulseTheme.mono(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}
