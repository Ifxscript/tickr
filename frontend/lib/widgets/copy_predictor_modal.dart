import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import 'shared_components.dart';

/// Responsive modal to Auto-Copy a verified Leaderboard Predictor (5% net profit share, 0% on losses).
/// - Compact (< 600px, mobile): Native slide-up bottom sheet.
/// - Regular (>= 600px, desktop): Centered 440px rounded popup dialog.
Future<void> showCopyPredictorModal(
  BuildContext context, {
  required TailPulseStore store,
  required LeaderboardEntry predictor,
}) async {
  final isCompact = MediaQuery.sizeOf(context).width < 600;
  final existing = store.subscriptionFor(predictor.handle);

  double selectedBudget = existing?.budgetSol ?? 1.0;
  double selectedStake = existing?.stakePerRoundSol ?? 0.25;

  const budgets = [0.5, 1.0, 2.0];
  const stakes = [0.1, 0.25, 0.5];

  Widget buildContent(BuildContext ctx, StateSetter setModalState, {required bool isSheet}) {
    final c = ctx.tp;
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    final stopRed = isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
    final isAlreadyCopying = store.isCopying(predictor.handle);

    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isSheet ? 22 : 34,
            isSheet ? 10 : 36,
            isSheet ? 22 : 34,
            isSheet ? 26 : 30,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Predictor identity header.
              Row(
                children: [
                  SolanaIdenticon(
                    seed: predictor.handle,
                    size: 46,
                    borderRadius: 12,
                    padding: 6,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              predictor.handle,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(LucideIcons.badgeCheck, size: 16, color: c.signalGreen),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Rank #${predictor.rank} · ${predictor.copierCount} copiers',
                          style: TextStyle(fontSize: 12, color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Predictor stats strip.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: c.canvas,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _MiniStat(
                      label: 'Win Rate',
                      value: '${predictor.winRatePct.toStringAsFixed(0)}%',
                      highlight: true,
                    ),
                    _MiniStat(
                      label: 'Net P&L',
                      value: '+${predictor.netProfitSol.toStringAsFixed(1)} SOL',
                      highlight: true,
                    ),
                    _MiniStat(
                      label: 'Streak',
                      value: '${predictor.streak}W',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              if (isAlreadyCopying && existing != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.subtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AUTO-COPY ACTIVE',
                        style: TailPulseTheme.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: c.signalGreen,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Budget: ${existing.remainingBudgetSol.toStringAsFixed(2)} / ${existing.budgetSol.toStringAsFixed(2)} SOL left · ${existing.stakePerRoundSol.toStringAsFixed(2)} SOL/round',
                        style: TailPulseTheme.mono(fontSize: 12, color: c.textPrimary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Copied ${existing.copiedRounds} rounds · 5% fees paid: ${existing.feePaidSol.toStringAsFixed(3)} SOL',
                        style: TailPulseTheme.mono(fontSize: 12, color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 50,
                  child: OutlinedButton(
                    onPressed: () {
                      store.stopCopyingPredictor(predictor.handle);
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Stopped auto-copying ${predictor.handle}.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: stopRed,
                      side: BorderSide(color: stopRed.withValues(alpha: 0.5)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Stop Auto-Copying',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  'Copy Budget (Devnet SOL)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: budgets.map((b) {
                    final selected = selectedBudget == b;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: b == budgets.last ? 0 : 8),
                        child: SizedBox(
                          height: 42,
                          child: OutlinedButton(
                            onPressed: () => setModalState(() {
                              selectedBudget = b;
                              if (selectedStake > b) selectedStake = b;
                            }),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: selected ? c.downFill : c.canvas,
                              foregroundColor: selected ? c.onDownFill : c.textPrimary,
                              side: BorderSide(
                                color: selected ? c.downFill : c.border,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: Text(
                              '${b.toStringAsFixed(1)} SOL',
                              style: TailPulseTheme.mono(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text(
                  'Stake per Mirrored Prediction',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: stakes.map((s) {
                    final selected = selectedStake == s;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: s == stakes.last ? 0 : 8),
                        child: SizedBox(
                          height: 42,
                          child: OutlinedButton(
                            onPressed: () => setModalState(() => selectedStake = s),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: selected ? c.subtle : c.canvas,
                              foregroundColor: c.textPrimary,
                              side: BorderSide(
                                color: selected ? c.textPrimary : c.border,
                                width: selected ? 1.4 : 1,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: Text(
                              '$s SOL',
                              style: TailPulseTheme.mono(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: () {
                      final err = store.startCopyingPredictor(
                        predictorHandle: predictor.handle,
                        budgetSol: selectedBudget,
                        stakePerRoundSol: selectedStake,
                      );
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            err ??
                                'Auto-copying ${predictor.handle} (${selectedStake.toStringAsFixed(2)} SOL/round · 5% profit share). Live bet mirrored!',
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: c.signalGreen,
                      foregroundColor: c.onSignalGreen,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Start Auto-Copying',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '5% profit share on winning calls only · 0% on losses',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: c.textTertiary),
                ),
              ],
            ],
          ),
        ),
        Positioned(
          top: isSheet ? 2 : 12,
          right: isSheet ? 8 : 12,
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
          child: StatefulBuilder(
            builder: (ctx, setModalState) => buildContent(ctx, setModalState, isSheet: true),
          ),
        ),
      ),
    );
  } else {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss copy predictor',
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
                builder: (ctx, setModalState) => ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: c.border),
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
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: c.textTertiary)),
        const SizedBox(height: 3),
        Text(
          value,
          style: TailPulseTheme.mono(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: highlight ? c.signalGreen : c.textPrimary,
          ),
        ),
      ],
    );
  }
}
