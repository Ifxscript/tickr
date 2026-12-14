import 'package:flutter/material.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/shared_components.dart';

class BetsHistoryScreen extends StatefulWidget {
  const BetsHistoryScreen({
    super.key,
    required this.store,
    required this.onOpenMarket,
  });

  final TailPulseStore store;
  final ValueChanged<String> onOpenMarket;

  @override
  State<BetsHistoryScreen> createState() => _BetsHistoryScreenState();
}

class _BetsHistoryScreenState extends State<BetsHistoryScreen> {
  int _segment = 0; // 0 = Active Bets, 1 = Past Bets

  @override
  void initState() {
    super.initState();
    widget.store.syncUserActivityFromBackend();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final activeBets = widget.store.activeBets;
    final openCombos = widget.store.combos.where((x) => x.status == 'OPEN').toList();
    final settledSingles = widget.store.settledSingles;
    final closedCombos = widget.store.combos.where((x) => x.status != 'OPEN').toList();
    final totalActive = activeBets.length + openCombos.length;
    final totalPast = settledSingles.length + closedCombos.length;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bets & History', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: 0,
                        label: Text('Active ($totalActive)'),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text('Past Bets ($totalPast)'),
                      ),
                    ],
                    selected: {_segment},
                    onSelectionChanged: (set) => setState(() => _segment = set.first),
                    style: ButtonStyle(
                      backgroundColor: WidgetStateProperty.resolveWith((states) {
                        return states.contains(WidgetState.selected) ? c.downFill : c.card;
                      }),
                      foregroundColor: WidgetStateProperty.resolveWith((states) {
                        return states.contains(WidgetState.selected)
                            ? c.onDownFill
                            : c.textSecondary;
                      }),
                      side: WidgetStateProperty.all(BorderSide(color: c.border)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_segment == 0) ...[
          if (totalActive == 0)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'No active bets yet.',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Open any live Solana market or build a Combo to place a bet.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: totalActive,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  if (index < openCombos.length) {
                    return _buildComboTicketCard(c, openCombos[index]);
                  }
                  final bet = activeBets[index - openCombos.length];
                  final market = widget.store.marketById(bet.marketId);
                  final isUpBet = bet.direction == PredictionDirection.up;
                  final winning = (isUpBet && market.currentPriceUsd >= bet.entryPriceUsd) ||
                      (!isUpBet && market.currentPriceUsd < bet.entryPriceUsd);

                  return InkWell(
                    onTap: () => widget.onOpenMarket(bet.marketId),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: winning ? c.signalGreen : c.border,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${bet.symbol} · ${bet.timeframe.label} #${bet.roundId}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                formatCountdown(market.secondsRemaining),
                                style: TailPulseTheme.mono(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: market.isInTwapWindow ? c.signalGreen : c.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${isUpBet ? "▲ UP" : "▼ DOWN"} · ${bet.stakeSol.toStringAsFixed(1)} SOL',
                                style: TailPulseTheme.mono(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: isUpBet ? c.signalGreen : c.textPrimary,
                                ),
                              ),
                              Text(
                                winning ? 'WINNING' : 'TRAILING',
                                style: TailPulseTheme.mono(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: winning ? c.signalGreen : c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Entry ${formatPriceUsd(bet.entryPriceUsd)} → Now ${formatPriceUsd(market.currentPriceUsd)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TailPulseTheme.mono(fontSize: 12, color: c.textTertiary),
                                ),
                              ),
                              if (bet.copiedFromHandle != null) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: c.signalGreenTint,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Copied · ${bet.copiedFromHandle}',
                                    style: TailPulseTheme.mono(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: c.signalGreen,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ] else ...[
          if (totalPast == 0)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'No settled bets yet.',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your settled Singles and Combos will appear here automatically.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: totalPast,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (index < closedCombos.length) {
                    return _buildComboTicketCard(c, closedCombos[index]);
                  }
                  final bet = settledSingles[index - closedCombos.length];
                  final isUp = bet.direction == PredictionDirection.up;
                  final net = bet.netDeltaSol;
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: bet.won ? c.signalGreen : c.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${bet.symbol} · ${bet.timeframeLabel} #${bet.roundId}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: (bet.won ? c.signalGreen : c.textSecondary)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                bet.won ? 'WON' : 'SETTLED',
                                style: TailPulseTheme.mono(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: bet.won ? c.signalGreen : c.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${isUp ? "▲ UP" : "▼ DOWN"} · ${bet.lockedOdds.toStringAsFixed(2)}x · Entry ${formatPriceUsd(bet.entryPriceUsd)}',
                          style: TailPulseTheme.mono(fontSize: 12.5, color: c.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Stake ${bet.stakeSol.toStringAsFixed(2)} SOL',
                              style: TailPulseTheme.mono(fontSize: 12, color: c.textTertiary),
                            ),
                            Text(
                              bet.won
                                  ? 'Paid +${bet.payoutSol.toStringAsFixed(3)} SOL'
                                  : '${net.toStringAsFixed(2)} SOL',
                              style: TailPulseTheme.mono(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: bet.won ? c.signalGreen : c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
        const SliverToBoxAdapter(child: CoinGeckoAttributionFooter()),
      ],
    );
  }

  Widget _buildComboTicketCard(TailPulseColors c, ComboBetRecord combo) {
    final won = combo.status == 'WON';
    final lost = combo.status == 'LOST';
    final statusColor = won
        ? c.signalGreen
        : (lost ? const Color(0xFFEF4444) : c.signalGreen);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: won ? c.signalGreen : c.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${combo.legs.length}-Leg Combo · ${combo.totalOdds.toStringAsFixed(2)}x',
                style: TailPulseTheme.mono(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  combo.status,
                  style: TailPulseTheme.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...combo.legs.map((leg) {
            final lWon = leg.status == 'WON';
            final lLost = leg.status == 'LOST';
            final mark = lWon ? '✓' : (lLost ? '✕' : '●');
            final lColor = lWon
                ? c.signalGreen
                : (lLost ? const Color(0xFFEF4444) : c.textTertiary);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2.5),
              child: Row(
                children: [
                  Text(mark, style: TextStyle(fontSize: 11, color: lColor)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${leg.symbol} ${leg.sideLabel} (${leg.timeframeLabel})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: c.textPrimary),
                    ),
                  ),
                  Text(
                    '${leg.lockedOdds.toStringAsFixed(2)}x',
                    style: TailPulseTheme.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: lColor,
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          Divider(height: 1, color: c.border.withValues(alpha: 0.55)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Stake ${combo.stakeSol.toStringAsFixed(2)} SOL',
                style: TailPulseTheme.mono(fontSize: 12, color: c.textTertiary),
              ),
              Text(
                won
                    ? 'Paid +${combo.potentialPayoutSol.toStringAsFixed(3)} SOL'
                    : (lost
                        ? 'Lost -${combo.stakeSol.toStringAsFixed(2)} SOL'
                        : 'To win ${combo.potentialPayoutSol.toStringAsFixed(3)} SOL'),
                style: TailPulseTheme.mono(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: won ? c.signalGreen : c.textPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
