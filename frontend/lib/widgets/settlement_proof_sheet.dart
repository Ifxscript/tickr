import 'package:flutter/material.dart';
import '../models/market_models.dart';
import '../theme/tailpulse_theme.dart';

/// Manual-dismiss Settlement & CoinGecko TWAP Proof Sheet.
/// Never auto-dismisses on a timer (accessibility.md › Cognitive).
Future<void> showSettlementProofSheet(
  BuildContext context, {
  required SettledRoundRecord record,
  VoidCallback? onPlayNextRound,
  VoidCallback? onBackToMarkets,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final c = ctx.tp;
      final upWon = record.winningDirection == PredictionDirection.up;
      final isWin = record.userWon;

      String headline;
      if (record.userParticipated) {
        headline = isWin
            ? 'You Won +${record.userNetSol.toStringAsFixed(2)} SOL'
            : 'Round Settled · ${upWon ? "▲ UP" : "▼ DOWN"} Won';
      } else {
        headline = 'TWAP Proof · ${record.symbol} #${record.roundId}';
      }

      final visibleSamples = record.twapSamples.length > 6
          ? record.twapSamples.sublist(record.twapSamples.length - 6)
          : record.twapSamples;

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      headline,
                      style: Theme.of(ctx).textTheme.headlineMedium?.copyWith(
                            color: isWin ? c.signalGreen : c.textPrimary,
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: Icon(Icons.close, color: c.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${record.symbol} (${record.timeframe.label}) · ${record.dexName} · Settled by CoinGecko TWAP',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),

              // Start vs TWAP Settled Price card.
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Start Price', style: TextStyle(fontSize: 12, color: c.textTertiary)),
                          const SizedBox(height: 4),
                          Text(
                            formatPriceUsd(record.startPriceUsd),
                            style: TailPulseTheme.mono(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Settled TWAP (${record.priceChangePct >= 0 ? "+" : ""}${record.priceChangePct.toStringAsFixed(2)}%)',
                            style: TextStyle(fontSize: 12, color: c.textTertiary),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formatPriceUsd(record.settledTwapUsd),
                            style: TailPulseTheme.mono(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: upWon ? c.signalGreen : c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Round outcome summary.
              _ProofRow(
                label: 'Winning Side',
                value: upWon ? '▲ UP' : '▼ DOWN',
                highlight: upWon,
              ),
              _ProofRow(
                label: 'Total Pool',
                value: '${record.totalPoolSol.toStringAsFixed(2)} SOL',
              ),
              if (record.userParticipated)
                _ProofRow(
                  label: 'Your Payout',
                  value: '${record.userPayoutSol.toStringAsFixed(2)} SOL (Stake ${record.userStakeSol.toStringAsFixed(1)})',
                  highlight: isWin,
                ),
              const SizedBox(height: 16),

              // Verifiable CoinGecko TWAP Samples.
              Text(
                'Verifiable CoinGecko TWAP Samples (${record.twapSamples.length} averaged)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: c.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.canvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  children: visibleSamples.map((s) {
                    final hh = s.timestamp.hour.toString().padLeft(2, '0');
                    final mm = s.timestamp.minute.toString().padLeft(2, '0');
                    final ss = s.timestamp.second.toString().padLeft(2, '0');
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$hh:$mm:$ss UTC',
                            style: TailPulseTheme.mono(fontSize: 12, color: c.textTertiary),
                          ),
                          Text(
                            formatPriceUsd(s.priceUsd),
                            style: TailPulseTheme.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Data by CoinGecko API · Final-window average defeats last-second manipulation.',
                style: TextStyle(fontSize: 12, color: c.textTertiary),
              ),
              const SizedBox(height: 18),

              if (onPlayNextRound != null)
                Row(
                  children: [
                    if (onBackToMarkets != null) ...[
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: onBackToMarkets,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: c.textPrimary,
                              side: BorderSide(color: c.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Markets'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: onPlayNextRound,
                          style: FilledButton.styleFrom(
                            backgroundColor: c.signalGreen,
                            foregroundColor: c.onSignalGreen,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Play Next Round',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.downFill,
                      foregroundColor: c.onDownFill,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Done'),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _ProofRow extends StatelessWidget {
  const _ProofRow({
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
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 14, color: c.textSecondary)),
          Text(
            value,
            style: TailPulseTheme.mono(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: highlight ? c.signalGreen : c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
