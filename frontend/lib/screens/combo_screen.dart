import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/shared_components.dart';

/// Dedicated Combo / Accumulator Tab (Bet9ja-style multi-leg builder).
/// Users tap multiple odds pills across live Solana markets to stack combined odds
/// and place one single onchain Devnet transaction for a higher locked payout.
class ComboScreen extends StatefulWidget {
  const ComboScreen({
    super.key,
    required this.store,
    this.searchQuery = '',
    this.selectedCategory = 'All',
  });

  final TailPulseStore store;
  final String searchQuery;
  final String selectedCategory;

  @override
  State<ComboScreen> createState() => _ComboScreenState();
}

class _ComboScreenState extends State<ComboScreen> {
  int _rightTab = 0; // 0 = Slip, 1 = My Combos
  double _stake = 0.1;
  bool _submitting = false;
  String? _error;
  String? _focusedSymbol;
  final TextEditingController _stakeController = TextEditingController(text: '0.1');

  static const _stakes = [0.05, 0.1, 0.25, 0.5];

  String _formatStake(double v) {
    if (v <= 0) return '0';
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v
        .toStringAsFixed(4)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _setStake(double v) {
    final clean = v < 0 ? 0.0 : v;
    final formatted = _formatStake(clean);
    setState(() {
      _stake = clean;
      _error = null;
      _stakeController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    });
  }

  @override
  void initState() {
    super.initState();
    widget.store.syncCombosFromBackend();
  }

  @override
  void dispose() {
    _stakeController.dispose();
    super.dispose();
  }

  /// Every market in Combo must be 1h or 24h+ (5m/15m are Singles-only).
  bool _isComboEligible(MemecoinMarket m) {
    if (m.secondsRemaining <= 8) return false;
    return m.timeframe.durationSeconds >= 3600;
  }

  /// Counts how many total open Combo-eligible markets exist for a given token symbol.
  int _marketCountForSymbol(String symbol) {
    final sym = symbol.toUpperCase();
    int count = 0;
    for (final m in widget.store.markets) {
      if (!_isComboEligible(m)) continue;
      if (m.symbol.toUpperCase() == sym ||
          m.opponentSymbol?.toUpperCase() == sym) {
        count++;
      }
    }
    return count;
  }

  /// Returns all open Combo-eligible markets for the currently focused token symbol.
  List<MemecoinMarket> _marketsForSymbol(String symbol) {
    final sym = symbol.toUpperCase();
    return widget.store.markets.where((m) {
      if (!_isComboEligible(m)) return false;
      return m.symbol.toUpperCase() == sym ||
          m.opponentSymbol?.toUpperCase() == sym;
    }).toList();
  }

  List<MemecoinMarket> _filteredMarkets() {
    final q = widget.searchQuery.trim().toLowerCase();
    final matched = widget.store.markets.where((m) {
      if (!_isComboEligible(m)) return false;
      if (q.isNotEmpty) {
        final match = m.symbol.toLowerCase().contains(q) ||
            m.name.toLowerCase().contains(q) ||
            m.displayTitle.toLowerCase().contains(q);
        if (!match) return false;
      }
      switch (widget.selectedCategory) {
        case 'Live':
          return m.secondsRemaining <= 900;
        case 'Up/Down':
          return m.kind == MarketKind.upDown;
        case 'Battles':
          return m.kind == MarketKind.battle;
        case 'Flow':
          return m.kind == MarketKind.buySell;
        case 'Targets':
          return m.kind == MarketKind.target;
        case 'Top 10':
          return m.kind == MarketKind.survival;
        case 'Volume':
          return m.kind == MarketKind.volume;
        case 'Verified':
          return m.tier == LiquidityTier.verified;
        default:
          return true;
      }
    }).toList();

    // Deduplicate by symbol on the main Combo list so each token gets one clean row
    // (tapping the row opens all timeframes & prop markets for that token).
    final seen = <String>{};
    final deduped = <MemecoinMarket>[];
    for (final m in matched) {
      final key = m.symbol.toUpperCase();
      if (seen.add(key)) {
        deduped.add(m);
        if (deduped.length >= 40) break;
      }
    }
    return deduped;
  }

  Future<void> _submitCombo() async {
    if (!widget.store.isSignedIn) {
      final signedIn = await showSignInModal(
        context,
        store: widget.store,
        actionContext: 'Sign in to place a Combo bet on Solana Devnet',
      );
      if (!signedIn || !mounted) return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final err = await widget.store.placeComboBet(stakeSol: _stake);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _submitting = false;
        _error = err;
      });
    } else {
      setState(() {
        _submitting = false;
        _rightTab = 1; // Switch to My Combos to show the newly placed ticket!
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Combo signed & locked on Solana Devnet (${_stake.toStringAsFixed(2)} SOL)!',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _toggleLeg(MemecoinMarket m, PredictionDirection dir) {
    final err = widget.store.toggleComboSlipLeg(m, dir);
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;

    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final markets = _filteredMarkets();
        final slip = widget.store.comboSlip;
        final combos = widget.store.combos;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 920;
            final pad = isDesktop ? 24.0 : 14.0;

            final builderList = _focusedSymbol != null
                ? _buildTokenComboPropsView(c, _focusedSymbol!, slip)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!isDesktop) ...[
                        Text(
                          'Tap odds to add · Tap any coin for all timeframes & props',
                          style: TextStyle(fontSize: 12.5, color: c.textTertiary),
                        ),
                        const SizedBox(height: 8),
                      ],

                      if (markets.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Text(
                            'No open markets match this filter right now.',
                            style: TextStyle(fontSize: 13.5, color: c.textSecondary),
                          ),
                        )
                      else
                        ...markets.map((m) => _buildPickRow(c, m, slip)),
                    ],
                  );

            if (!isDesktop) {
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(pad, 16, pad, 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    builderList,
                    const CoinGeckoAttributionFooter(),
                  ],
                ),
              );
            }

            // Desktop 2-column layout: Left = Quick-Pick Builder, Right = Sticky Combo Slip / My Combos
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(pad, 20, pad, 48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 7, child: builderList),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 4,
                        child: _buildDesktopRightPanel(c, slip, combos),
                      ),
                    ],
                  ),
                  const CoinGeckoAttributionFooter(),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// Dedicated Combo Token Markets View: shows all open markets & timeframes
  /// for a single token (Up/Down 5m/15m, Top 10 24h/7d/30d, Battles, Targets, Flow, Volume)
  /// so users can stack legs into their Combo Slip without ever opening a single-bet page.
  Widget _buildTokenComboPropsView(
    TailPulseColors c,
    String symbol,
    List<ComboSlipLeg> slip,
  ) {
    final all = _marketsForSymbol(symbol);
    final lead = all.isNotEmpty ? all.first : null;
    final pickedCount = slip.where((l) => l.symbol.toUpperCase() == symbol).length;

    final groups = <String, List<MemecoinMarket>>{
      'Up or Down': all.where((m) => m.kind == MarketKind.upDown).toList()
        ..sort((a, b) => a.timeframe.durationSeconds.compareTo(b.timeframe.durationSeconds)),
      'Top 10 Race': all.where((m) => m.kind == MarketKind.survival).toList()
        ..sort((a, b) => a.timeframe.durationSeconds.compareTo(b.timeframe.durationSeconds)),
      'Head-to-Head Battles': all.where((m) => m.kind == MarketKind.battle).toList(),
      'Price Targets': all.where((m) => m.kind == MarketKind.target).toList(),
      'DEX Swap Flow': all.where((m) => m.kind == MarketKind.buySell).toList(),
      'Volume Surges': all.where((m) => m.kind == MarketKind.volume).toList(),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Back to All Combos + Token Header
        Row(
          children: [
            InkWell(
              onTap: () => setState(() => _focusedSymbol = null),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_back_rounded, size: 17, color: c.textSecondary),
                    const SizedBox(width: 5),
                    Text(
                      'All Combos',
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
            const Spacer(),
            if (pickedCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: c.signalGreenTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$pickedCount leg${pickedCount > 1 ? 's' : ''} in slip',
                  style: TailPulseTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.signalGreen,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (lead != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                TokenAvatar(
                  symbol: lead.symbol,
                  imageUrl: lead.imageUrl,
                  size: 38,
                  circular: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${lead.symbol} Combo Markets',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${all.length} open options · tap any odds to add to slip',
                        style: TextStyle(fontSize: 12, color: c.textTertiary),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatPriceUsd(lead.currentPriceUsd),
                  style: TailPulseTheme.mono(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        if (all.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'No open Combo markets for $symbol right now.',
              style: TextStyle(fontSize: 13.5, color: c.textSecondary),
            ),
          )
        else
          for (final entry in groups.entries)
            if (entry.value.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 8),
                child: Text(
                  entry.key.toUpperCase(),
                  style: TailPulseTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.textTertiary,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < entry.value.length; i++)
                      _buildPropMarketRow(
                        c,
                        entry.value[i],
                        slip,
                        showDivider: i < entry.value.length - 1,
                      ),
                  ],
                ),
              ),
            ],
      ],
    );
  }

  Widget _buildPropMarketRow(
    TailPulseColors c,
    MemecoinMarket m,
    List<ComboSlipLeg> slip, {
    required bool showDivider,
  }) {
    ComboSlipLeg? picked;
    for (final l in slip) {
      if (l.marketId == m.id) {
        picked = l;
        break;
      }
    }
    final upPicked = picked?.direction == PredictionDirection.up;
    final downPicked = picked?.direction == PredictionDirection.down;

    final subtitle = m.kind == MarketKind.survival
        ? (m.trendingRank > 0 && m.trendingRank <= 10
            ? '#${m.trendingRank} · Stays Top 10 (${m.timeframe.label}) · ${formatCountdown(m.secondsRemaining)}'
            : '#${m.trendingRank} · Breaks Top 10 (${m.timeframe.label}) · ${formatCountdown(m.secondsRemaining)}')
        : '${m.timeframe.label} · ${formatCountdown(m.secondsRemaining)}';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: showDivider
          ? BoxDecoration(
              border: Border(
                bottom: BorderSide(color: c.border.withValues(alpha: 0.45)),
              ),
            )
          : null,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.kind == MarketKind.upDown
                      ? '${m.symbol} Up or Down · ${m.timeframe.label}'
                      : m.displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TailPulseTheme.mono(
                    fontSize: 11,
                    color: c.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          _OddsPickButton(
            label: m.sideALabel,
            odds: m.multiplierFor(PredictionDirection.up),
            selected: upPicked,
            isPrimarySide: true,
            locked: m.isSideLocked(PredictionDirection.up),
            onTap: () => _toggleLeg(m, PredictionDirection.up),
          ),
          const SizedBox(width: 6),
          _OddsPickButton(
            label: m.sideBLabel,
            odds: m.multiplierFor(PredictionDirection.down),
            selected: downPicked,
            isPrimarySide: false,
            locked: m.isSideLocked(PredictionDirection.down),
            onTap: () => _toggleLeg(m, PredictionDirection.down),
          ),
        ],
      ),
    );
  }

  Widget _buildPickRow(
    TailPulseColors c,
    MemecoinMarket m,
    List<ComboSlipLeg> slip,
  ) {
    ComboSlipLeg? picked;
    for (final l in slip) {
      if (l.marketId == m.id) {
        picked = l;
        break;
      }
    }
    final upPicked = picked?.direction == PredictionDirection.up;
    final downPicked = picked?.direction == PredictionDirection.down;
    final totalForCoin = _marketCountForSymbol(m.symbol);
    final extraCount = totalForCoin > 1 ? totalForCoin - 1 : 0;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: c.border.withValues(alpha: 0.55)),
        ),
      ),
      child: Row(
        children: [
          // Tapping the coin info opens the dedicated Combo Token Markets view (never Single Bet page).
          Expanded(
            child: InkWell(
              onTap: () => setState(() => _focusedSymbol = m.symbol.toUpperCase()),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    TokenAvatar(
                      symbol: m.symbol,
                      imageUrl: m.imageUrl,
                      size: 32,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${m.timeframe.label} · ${formatCountdown(m.secondsRemaining)} · ${formatPriceUsd(m.currentPriceUsd)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TailPulseTheme.mono(
                                    fontSize: 11,
                                    color: c.textTertiary,
                                  ),
                                ),
                              ),
                              if (extraCount > 0) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '+$extraCount ›',
                                  style: TailPulseTheme.mono(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: c.signalGreen,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Side A odds button (only toggles leg in Combo Slip)
          _OddsPickButton(
            label: m.sideALabel,
            odds: m.multiplierFor(PredictionDirection.up),
            selected: upPicked,
            isPrimarySide: true,
            locked: m.isSideLocked(PredictionDirection.up),
            onTap: () => _toggleLeg(m, PredictionDirection.up),
          ),
          const SizedBox(width: 6),
          // Side B odds button (only toggles leg in Combo Slip)
          _OddsPickButton(
            label: m.sideBLabel,
            odds: m.multiplierFor(PredictionDirection.down),
            selected: downPicked,
            isPrimarySide: false,
            locked: m.isSideLocked(PredictionDirection.down),
            onTap: () => _toggleLeg(m, PredictionDirection.down),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopRightPanel(
    TailPulseColors c,
    List<ComboSlipLeg> slip,
    List<ComboBetRecord> combos,
  ) {
    final totalOdds = widget.store.comboSlipTotalOdds;
    final estPayout = _stake * totalOdds;
    final canSubmit = slip.length >= 2 && _stake > 0 && !_submitting;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Segmented toggle: Slip | My Combos
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: c.subtle,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _rightTab = 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: _rightTab == 0 ? c.card : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Center(
                        child: Text(
                          'Combo Slip (${slip.length})',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _rightTab == 0 ? FontWeight.w700 : FontWeight.w500,
                            color: _rightTab == 0 ? c.textPrimary : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _rightTab = 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: _rightTab == 1 ? c.card : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Center(
                        child: Text(
                          'My Combos (${combos.length})',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _rightTab == 1 ? FontWeight.w700 : FontWeight.w500,
                            color: _rightTab == 1 ? c.textPrimary : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (_rightTab == 1)
            _buildMyCombosList(c, combos)
          else if (slip.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Icon(LucideIcons.layers, size: 26, color: c.textTertiary),
                  const SizedBox(height: 10),
                  Text(
                    'Your Combo Slip is empty',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap 2 to 6 odds on the left to multiply your payout into one ticket.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                  ),
                ],
              ),
            )
          else ...[
            ...slip.map((leg) {
              final isUp = leg.direction == PredictionDirection.up;
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: c.border.withValues(alpha: 0.5)),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${leg.symbol} · ${leg.timeframeLabel}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                          Text(
                            'Pick: ${leg.sideLabel}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isUp ? c.signalGreen : c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${leg.lockedOdds.toStringAsFixed(2)}x',
                      style: TailPulseTheme.mono(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: c.signalGreen,
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () => widget.store.removeComboSlipLeg(leg.marketId),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(LucideIcons.x, size: 13, color: c.textTertiary),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 12),

            // Editable custom stake input + quick-tap presets
            Builder(
              builder: (_) {
                final maxSpendable = widget.store.isSignedIn
                    ? (((widget.store.balanceSol - 0.005).clamp(0.0, 1000000.0)) * 100)
                            .floorToDouble() /
                        100.0
                    : 0.5;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: c.canvas,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Text(
                            'Stake',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.textTertiary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _stakeController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'^\d*\.?\d{0,4}'),
                                ),
                              ],
                              onChanged: (raw) {
                                final parsed = double.tryParse(raw.trim());
                                setState(() {
                                  _stake = (parsed != null && parsed > 0) ? parsed : 0.0;
                                  _error = null;
                                });
                              },
                              style: TailPulseTheme.mono(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                hintText: '0.1',
                                hintStyle: TailPulseTheme.mono(
                                  fontSize: 14,
                                  color: c.textTertiary,
                                ),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          Text(
                            'SOL',
                            style: TailPulseTheme.mono(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        ..._stakes.map((s) {
                          final sel = (_stake - s).abs() < 1e-6;
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 5),
                              child: InkWell(
                                onTap: () => _setStake(s),
                                borderRadius: BorderRadius.circular(9),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  decoration: BoxDecoration(
                                    color: sel ? c.signalGreenTint : c.canvas,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Center(
                                    child: Text(
                                      _formatStake(s),
                                      style: TailPulseTheme.mono(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: sel ? c.signalGreen : c.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        Expanded(
                          child: InkWell(
                            onTap: maxSpendable > 0 ? () => _setStake(maxSpendable) : null,
                            borderRadius: BorderRadius.circular(9),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                color: maxSpendable > 0 && (_stake - maxSpendable).abs() < 1e-6
                                    ? c.signalGreenTint
                                    : c.canvas,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Center(
                                child: Text(
                                  'Max',
                                  style: TailPulseTheme.mono(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: maxSpendable > 0 ? c.textPrimary : c.textTertiary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Combined Odds', style: TextStyle(fontSize: 12.5, color: c.textTertiary)),
                Text(
                  '${totalOdds.toStringAsFixed(2)}x',
                  style: TailPulseTheme.mono(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
            if (widget.store.comboSlipHasCorrelatedLegs) ...[
              const SizedBox(height: 2),
              Text(
                'Same-coin legs are linked, so their odds are reduced.',
                style: TextStyle(fontSize: 11.5, color: c.textTertiary),
              ),
            ],
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Locked Payout', style: TextStyle(fontSize: 12.5, color: c.textTertiary)),
                Text(
                  '${estPayout.toStringAsFixed(3)} SOL',
                  style: TailPulseTheme.mono(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: c.signalGreen,
                  ),
                ),
              ],
            ),

            if (slip.length < 2) ...[
              const SizedBox(height: 10),
              Text(
                'Pick at least 1 more market to lock a Combo.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: c.textTertiary),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444)),
              ),
            ],
            const SizedBox(height: 14),

            SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: canSubmit ? _submitCombo : null,
                style: FilledButton.styleFrom(
                  backgroundColor: c.signalGreen,
                  foregroundColor: c.onSignalGreen,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                child: _submitting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.onSignalGreen,
                        ),
                      )
                    : Text(
                        'Confirm & Sign · ${estPayout.toStringAsFixed(2)} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: c.onSignalGreen,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: _submitting ? null : widget.store.clearComboSlip,
              child: Text(
                'Clear Slip',
                style: TextStyle(fontSize: 12, color: c.textTertiary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMyCombosList(TailPulseColors c, List<ComboBetRecord> combos) {
    if (combos.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'No Combo tickets yet. Pick 2+ markets to build your first accumulator.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: c.textSecondary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: combos.map((combo) {
        final won = combo.status == 'WON';
        final lost = combo.status == 'LOST';
        final statusColor = won
            ? c.signalGreen
            : (lost ? const Color(0xFFEF4444) : c.textSecondary);
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.canvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${combo.legs.length}-Leg Combo · ${combo.totalOdds.toStringAsFixed(2)}x',
                    style: TailPulseTheme.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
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
                final lColor = lWon
                    ? c.signalGreen
                    : (lLost ? const Color(0xFFEF4444) : c.textTertiary);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Icon(
                        lWon
                            ? LucideIcons.check
                            : (lLost ? LucideIcons.x : LucideIcons.clock),
                        size: 12,
                        color: lColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${leg.symbol} ${leg.sideLabel} (${leg.timeframeLabel})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.textPrimary),
                        ),
                      ),
                      Text(
                        '${leg.lockedOdds.toStringAsFixed(2)}x',
                        style: TailPulseTheme.mono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: lColor,
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 8),
              Divider(height: 1, color: c.border.withValues(alpha: 0.6)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Stake ${combo.stakeSol.toStringAsFixed(2)} SOL',
                    style: TailPulseTheme.mono(fontSize: 11.5, color: c.textTertiary),
                  ),
                  Text(
                    won
                        ? 'Paid +${combo.potentialPayoutSol.toStringAsFixed(3)} SOL'
                        : 'To win ${combo.potentialPayoutSol.toStringAsFixed(3)} SOL',
                    style: TailPulseTheme.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: won ? c.signalGreen : c.textPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _OddsPickButton extends StatelessWidget {
  const _OddsPickButton({
    required this.label,
    required this.odds,
    required this.selected,
    required this.isPrimarySide,
    required this.onTap,
    this.locked = false,
  });

  final String label;
  final double odds;
  final bool selected;
  final bool isPrimarySide;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    if (locked) {
      return Container(
        constraints: const BoxConstraints(minWidth: 74),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: c.subtle.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.border.withValues(alpha: 0.6)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: c.textTertiary,
              ),
            ),
            const SizedBox(height: 1),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded, size: 11, color: c.textTertiary),
                const SizedBox(width: 3),
                Text(
                  'Locked',
                  style: TailPulseTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.textTertiary,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    final bg = selected
        ? (isPrimarySide ? c.signalGreen : c.signalRed)
        : c.subtle;
    final fg = selected
        ? (isPrimarySide ? c.onSignalGreen : c.onSignalRed)
        : c.textPrimary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: const BoxConstraints(minWidth: 74),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: selected ? fg : c.textSecondary,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '${odds.toStringAsFixed(2)}x',
              style: TailPulseTheme.mono(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: selected ? fg : (isPrimarySide ? c.signalGreen : c.signalRed),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
