import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../services/solana_web_bridge.dart';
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
  int _segment = 0; // 0 = Active, 1 = Settled
  String _typeFilter = 'All'; // 'All', 'Singles', 'Combos'

  @override
  void initState() {
    super.initState();
    widget.store.syncUserActivityFromBackend();
  }

  String? _tokenImageFor(String symbol) {
    final sym = symbol.toUpperCase();
    for (final m in widget.store.markets) {
      if (m.symbol.toUpperCase() == sym && m.imageUrl != null && m.imageUrl!.isNotEmpty) {
        return m.imageUrl;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final width = MediaQuery.sizeOf(context).width;
    final hPad = width >= 820 ? 24.0 : 14.0;

    final activeSingles = widget.store.activeBets;
    final openCombos = widget.store.combos.where((x) => x.status == 'OPEN').toList();
    final settledSingles = widget.store.settledSingles;
    final closedCombos = widget.store.combos.where((x) => x.status != 'OPEN').toList();

    final totalActive = activeSingles.length + openCombos.length;
    final totalSettled = settledSingles.length + closedCombos.length;

    // Live portfolio summary stats
    double inPlaySol = 0.0;
    double potentialWinSol = 0.0;
    for (final b in activeSingles) {
      inPlaySol += b.stakeSol;
      potentialWinSol += b.stakeSol * b.lockedOdds;
    }
    for (final cb in openCombos) {
      inPlaySol += cb.stakeSol;
      potentialWinSol += cb.potentialPayoutSol;
    }
    double settledNetSol = 0.0;
    for (final s in settledSingles) {
      settledNetSol += s.netDeltaSol;
    }
    for (final cb in closedCombos) {
      if (cb.status == 'WON') {
        settledNetSol += (cb.potentialPayoutSol - cb.stakeSol);
      } else if (cb.status == 'LOST') {
        settledNetSol -= cb.stakeSol;
      }
    }

    // Filtered lists based on Singles / Combos pill
    final visibleOpenCombos = _typeFilter == 'Singles' ? const <ComboBetRecord>[] : openCombos;
    final visibleActiveSingles = _typeFilter == 'Combos' ? const <ActiveBet>[] : activeSingles;
    final visibleClosedCombos = _typeFilter == 'Singles' ? const <ComboBetRecord>[] : closedCombos;
    final visibleSettledSingles = _typeFilter == 'Combos' ? const <SettledSingleBetRecord>[] : settledSingles;

    final visibleActiveCount = visibleOpenCombos.length + visibleActiveSingles.length;
    final visibleSettledCount = visibleClosedCombos.length + visibleSettledSingles.length;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 14),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Row: Active | Settled capsule + Type filter (All | Singles | Combos)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _segPill(c, 0, 'Active ($totalActive)'),
                          _segPill(c, 1, 'Settled ($totalSettled)'),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _typePill(c, 'All'),
                          _typePill(c, 'Singles'),
                          _typePill(c, 'Combos'),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Compact 3-Metric Hairline Summary Strip (zero heavy boxes)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
                  decoration: BoxDecoration(
                    border: Border.symmetric(
                      horizontal: BorderSide(color: c.border.withValues(alpha: 0.55)),
                    ),
                  ),
                  child: Row(
                    children: [
                      _summaryMetric(
                        c,
                        label: 'IN PLAY',
                        value: '${inPlaySol.toStringAsFixed(2)} SOL',
                        valueColor: c.textPrimary,
                      ),
                      _vDivider(c),
                      _summaryMetric(
                        c,
                        label: 'TO WIN',
                        value: '${potentialWinSol.toStringAsFixed(2)} SOL',
                        valueColor: potentialWinSol > 0 ? c.signalGreen : c.textPrimary,
                      ),
                      _vDivider(c),
                      _summaryMetric(
                        c,
                        label: 'NET P&L',
                        value: '${settledNetSol >= 0 ? '+' : ''}${settledNetSol.toStringAsFixed(2)} SOL',
                        valueColor: settledNetSol > 0
                            ? c.signalGreen
                            : (settledNetSol < 0 ? c.signalRed : c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        if (_segment == 0) ...[
          if (visibleActiveCount == 0)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(
                c,
                icon: Icons.receipt_long_outlined,
                title: 'No active tickets',
                subtitle: 'Pick a live Single or stack a 1h/24h Combo to open a ticket.',
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              sliver: SliverList.separated(
                itemCount: visibleActiveCount,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (index < visibleOpenCombos.length) {
                    return _buildComboTicketCard(c, visibleOpenCombos[index]);
                  }
                  final bet = visibleActiveSingles[index - visibleOpenCombos.length];
                  return _buildActiveSingleCard(c, bet);
                },
              ),
            ),
        ] else ...[
          if (visibleSettledCount == 0)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(
                c,
                icon: Icons.history_rounded,
                title: 'No settled history yet',
                subtitle: 'Your completed Singles and Combos settle onchain and appear here.',
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              sliver: SliverList.separated(
                itemCount: visibleSettledCount,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (index < visibleClosedCombos.length) {
                    return _buildComboTicketCard(c, visibleClosedCombos[index]);
                  }
                  final bet = visibleSettledSingles[index - visibleClosedCombos.length];
                  return _buildSettledSingleCard(c, bet);
                },
              ),
            ),
        ],

        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: 12),
            child: CoinGeckoAttributionFooter(),
          ),
        ),
      ],
    );
  }

  Widget _segPill(TailPulseColors c, int idx, String label) {
    final selected = _segment == idx;
    return GestureDetector(
      onTap: () => setState(() => _segment = idx),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.textPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? c.canvas : c.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _typePill(TailPulseColors c, String label) {
    final selected = _typeFilter == label;
    return GestureDetector(
      onTap: () => setState(() => _typeFilter = label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.subtle : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? c.textPrimary : c.textTertiary,
          ),
        ),
      ),
    );
  }

  Widget _summaryMetric(
    TailPulseColors c, {
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TailPulseTheme.mono(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: c.textTertiary,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TailPulseTheme.mono(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _vDivider(TailPulseColors c) {
    return Container(
      width: 1,
      height: 24,
      color: c.border.withValues(alpha: 0.5),
    );
  }

  Widget _buildActiveSingleCard(TailPulseColors c, ActiveBet bet) {
    final market = widget.store.marketById(bet.marketId);
    final isUp = bet.direction == PredictionDirection.up;
    final winning = (isUp && market.currentPriceUsd >= bet.entryPriceUsd) ||
        (!isUp && market.currentPriceUsd < bet.entryPriceUsd);
    final estWin = bet.stakeSol * bet.lockedOdds;
    final sideColor = isUp ? c.signalGreen : c.signalRed;

    return Material(
      color: c.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onOpenMarket(bet.marketId),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  TokenAvatar(
                    symbol: bet.symbol,
                    imageUrl: market.imageUrl ?? _tokenImageFor(bet.symbol),
                    size: 34,
                    circular: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${bet.symbol} · ${bet.timeframe.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: c.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: sideColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${isUp ? "▲ UP" : "▼ DOWN"} ${bet.lockedOdds.toStringAsFixed(2)}x',
                                style: TailPulseTheme.mono(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: sideColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Entry ${formatPriceUsd(bet.entryPriceUsd)} → Now ${formatPriceUsd(market.currentPriceUsd)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(fontSize: 11.5, color: c.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: winning ? c.signalGreenTint : c.signalRedTint,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          winning ? 'WINNING' : 'TRAILING',
                          style: TailPulseTheme.mono(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: winning ? c.signalGreen : c.signalRed,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatCountdown(market.secondsRemaining),
                        style: TailPulseTheme.mono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: market.isInTwapWindow ? c.signalGreen : c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: c.border.withValues(alpha: 0.45)),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Stake ${bet.stakeSol.toStringAsFixed(2)} SOL',
                        style: TailPulseTheme.mono(fontSize: 12, color: c.textTertiary),
                      ),
                      if (bet.copiedFromHandle != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          '· Copied ${bet.copiedFromHandle}',
                          style: TailPulseTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: c.signalGreen,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    'To win ${estWin.toStringAsFixed(3)} SOL',
                    style: TailPulseTheme.mono(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: c.signalGreen,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettledSingleCard(TailPulseColors c, SettledSingleBetRecord bet) {
    final isUp = bet.direction == PredictionDirection.up;
    final net = bet.netDeltaSol;
    final sideColor = isUp ? c.signalGreen : c.signalRed;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TokenAvatar(
                symbol: bet.symbol,
                imageUrl: _tokenImageFor(bet.symbol),
                size: 34,
                circular: true,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${bet.symbol} · ${bet.timeframeLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${isUp ? "▲ UP" : "▼ DOWN"} ${bet.lockedOdds.toStringAsFixed(2)}x',
                          style: TailPulseTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: sideColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Round #${bet.roundId} · Entry ${formatPriceUsd(bet.entryPriceUsd)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TailPulseTheme.mono(fontSize: 11.5, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: bet.won ? c.signalGreenTint : c.signalRedTint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      bet.won ? 'WON' : 'LOST',
                      style: TailPulseTheme.mono(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: bet.won ? c.signalGreen : c.signalRed,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    bet.won
                        ? '+${bet.payoutSol.toStringAsFixed(3)} SOL'
                        : '${net.toStringAsFixed(2)} SOL',
                    style: TailPulseTheme.mono(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: bet.won ? c.signalGreen : c.signalRed,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: c.border.withValues(alpha: 0.45)),
          const SizedBox(height: 9),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Stake ${bet.stakeSol.toStringAsFixed(2)} SOL',
                style: TailPulseTheme.mono(fontSize: 11.5, color: c.textTertiary),
              ),
              if (bet.txSignature.isNotEmpty)
                InkWell(
                  onTap: () => SolanaWebBridge.openExplorerTx(bet.txSignature),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text(
                      'Solana Tx ↗',
                      style: TailPulseTheme.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComboTicketCard(TailPulseColors c, ComboBetRecord combo) {
    final won = combo.status == 'WON';
    final lost = combo.status == 'LOST';
    final statusColor = won ? c.signalGreen : (lost ? c.signalRed : c.signalGreen);
    final statusBg = won ? c.signalGreenTint : (lost ? c.signalRedTint : c.signalGreenTint);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: c.subtle,
                  shape: BoxShape.circle,
                ),
                child: Icon(LucideIcons.layers, size: 15, color: c.textPrimary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${combo.legs.length}-Leg Combo',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      'Combined odds ${combo.totalOdds.toStringAsFixed(2)}x',
                      style: TailPulseTheme.mono(fontSize: 11.5, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  combo.status,
                  style: TailPulseTheme.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: c.subtle.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                for (int i = 0; i < combo.legs.length; i++) ...[
                  _buildComboLegRow(c, combo.legs[i]),
                  if (i < combo.legs.length - 1)
                    Divider(height: 10, color: c.border.withValues(alpha: 0.35)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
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
                        ? '-${combo.stakeSol.toStringAsFixed(2)} SOL'
                        : 'To win ${combo.potentialPayoutSol.toStringAsFixed(3)} SOL'),
                style: TailPulseTheme.mono(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: won
                      ? c.signalGreen
                      : (lost ? c.signalRed : c.signalGreen),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComboLegRow(TailPulseColors c, ComboLegRecord leg) {
    final lWon = leg.status == 'WON';
    final lLost = leg.status == 'LOST';
    final mark = lWon ? '✓' : (lLost ? '✕' : '•');
    final lColor = lWon ? c.signalGreen : (lLost ? c.signalRed : c.textTertiary);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            child: Text(
              mark,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: lColor,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${leg.symbol} · ${leg.sideLabel} (${leg.timeframeLabel})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ),
          Text(
            '${leg.lockedOdds.toStringAsFixed(2)}x',
            style: TailPulseTheme.mono(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: lWon ? c.signalGreen : (lLost ? c.signalRed : c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    TailPulseColors c, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: c.card,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 22, color: c.textTertiary),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: c.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}
