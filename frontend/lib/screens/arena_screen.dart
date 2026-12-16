import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/live_twap_chart.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/settlement_proof_sheet.dart';
import '../widgets/shared_components.dart';

/// Polymarket-style single-timeframe Market Arena:
/// - Locked timeframe per market (no confusing in-place 1m/5m/15m mutation)
/// - "Price To Beat" | "Current Price" header + MM MIN SS SECS countdown
/// - Live TWAP Lock Band chart + Past/Live/Next round slot strip
/// - One-tap Buy order ticket (Select Side -> Tap 0.1 / 0.5 / 1.0 SOL card showing est. win)
/// - Clean Rules & CoinGecko Resolution Source + Related Markets switcher
class ArenaScreen extends StatefulWidget {
  const ArenaScreen({
    super.key,
    required this.store,
    required this.marketId,
    this.embedded = false,
    this.onBack,
    this.onSelectMarket,
  });

  final TailPulseStore store;
  final String marketId;
  final bool embedded;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectMarket;

  @override
  State<ArenaScreen> createState() => _ArenaScreenState();
}

class _ArenaScreenState extends State<ArenaScreen> {
  PredictionDirection _selectedDirection = PredictionDirection.up;
  double _selectedStake = 0.1;
  bool _isClosingBet = false;
  bool _isPostingComment = false;
  bool _modalOpen = false;
  String _relatedFilter = 'All';
  bool _holdersOnly = false;
  bool _showStickyHeader = false;
  final TextEditingController _commentController = TextEditingController();
  final TextEditingController _stakeController = TextEditingController(text: '0.1');

  static const _oneTapStakes = [0.1, 0.5, 1.0];

  String _formatStake(double v) {
    if (v <= 0) return '0';
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    final s = v.toStringAsFixed(4);
    return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  void _setStakeValue(double v) {
    final clean = v < 0 ? 0.0 : v;
    final formatted = _formatStake(clean);
    setState(() {
      _selectedStake = clean;
      _stakeController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    });
  }

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_checkSettlementModal);
    widget.store.loadCommentsForMarket(widget.marketId);
  }

  @override
  void didUpdateWidget(covariant ArenaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.marketId != widget.marketId) {
      widget.store.loadCommentsForMarket(widget.marketId);
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    _stakeController.dispose();
    widget.store.removeListener(_checkSettlementModal);
    super.dispose();
  }

  Future<void> _submitComment(MemecoinMarket market) async {
    if (_isPostingComment) return;
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    if (!widget.store.isSignedIn) {
      final signedIn = await showSignInModal(
        context,
        store: widget.store,
        actionContext: 'Sign in to join ${market.symbol} chat',
      );
      if (!signedIn || !mounted) return;
    }

    setState(() => _isPostingComment = true);
    final err = await widget.store.postMarketComment(
      marketId: market.id,
      text: text,
    );
    if (!mounted) return;
    setState(() => _isPostingComment = false);
    if (err == null) {
      _commentController.clear();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), behavior: SnackBarBehavior.floating),
      );
    }
  }

  void _checkSettlementModal() {
    final pending = widget.store.pendingSettlementModal;
    if (pending != null && pending.marketId == widget.marketId && !_modalOpen && mounted) {
      _modalOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        widget.store.clearPendingSettlementModal();
        await showSettlementProofSheet(
          context,
          record: pending,
          onPlayNextRound: () => Navigator.of(context).pop(),
          onBackToMarkets: () {
            Navigator.of(context).pop();
            if (widget.embedded) {
              widget.onBack?.call();
            } else {
              Navigator.of(context).maybePop();
            }
          },
        );
        _modalOpen = false;
      });
    }
  }

  PredictionDirection _effectiveDirection(MemecoinMarket market) {
    final upLocked = market.isSideLocked(PredictionDirection.up);
    final downLocked = market.isSideLocked(PredictionDirection.down);
    if (_selectedDirection == PredictionDirection.up && upLocked && !downLocked) {
      return PredictionDirection.down;
    }
    if (_selectedDirection == PredictionDirection.down && downLocked && !upLocked) {
      return PredictionDirection.up;
    }
    return _selectedDirection;
  }

  Future<void> _reviewAndConfirmBet(MemecoinMarket market, double stakeSol) async {
    final dir = _effectiveDirection(market);
    if (market.isSideLocked(dir)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This side is locked (heavy favorite).'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    if (_selectedDirection != dir) {
      _selectedDirection = dir;
    }
    if (!widget.store.isSignedIn) {
      final sideLabel = dir == PredictionDirection.up
          ? market.sideALabel
          : market.sideBLabel;
      final signedIn = await showSignInModal(
        context,
        store: widget.store,
        actionContext: 'Sign in to bet ${market.symbol} · $sideLabel',
      );
      if (!signedIn || !mounted) return;
    }

    if (!mounted) return;
    final c = context.tp;
    final isUp = dir == PredictionDirection.up;
    final sideLabel = isUp ? market.sideALabel : market.sideBLabel;
    final mult = market.multiplierFor(dir);
    final estWin = market.estimatedPayout(dir, stakeSol);
    final walletMethod = widget.store.isBrowserWalletConnected
        ? '${widget.store.walletProviderName ?? 'Solana'} Wallet'
        : 'Privy Embedded Wallet';

    bool signing = false;
    String? errorMsg;

    await showDialog<void>(
      context: context,
      barrierDismissible: !signing,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: c.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: c.border),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(LucideIcons.shieldCheck, size: 18, color: c.signalGreen),
                          const SizedBox(width: 8),
                          Text(
                            'Confirm & Sign Order',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          if (!signing)
                            IconButton(
                              onPressed: () => Navigator.of(dialogCtx).pop(),
                              icon: Icon(LucideIcons.x, size: 16, color: c.textTertiary),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _confirmRow(c, 'Market', '${market.symbol} · ${market.timeframe.label}'),
                      const SizedBox(height: 8),
                      _confirmRow(
                        c,
                        'Position',
                        '$sideLabel (${mult.toStringAsFixed(2)}x)',
                        valueColor: isUp ? c.signalGreen : c.textPrimary,
                      ),
                      const SizedBox(height: 8),
                      _confirmRow(c, 'Stake', '${stakeSol.toStringAsFixed(2)} SOL'),
                      const SizedBox(height: 8),
                      _confirmRow(
                        c,
                        'Est. Payout',
                        '~${estWin.toStringAsFixed(2)} SOL',
                        valueColor: c.signalGreen,
                      ),
                      const SizedBox(height: 8),
                      _confirmRow(
                        c,
                        'Signer',
                        '${widget.store.shortWalletAddress} · $walletMethod',
                      ),
                      if (errorMsg != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: c.subtle,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: c.border),
                          ),
                          child: Text(
                            errorMsg!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: signing
                                  ? null
                                  : () => Navigator.of(dialogCtx).pop(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: c.textSecondary,
                                side: BorderSide(color: c.border),
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                              child: const Text(
                                'Cancel',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: signing
                                  ? null
                                  : () async {
                                      setDialogState(() {
                                        signing = true;
                                        errorMsg = null;
                                      });
                                      HapticFeedback.mediumImpact();
                                      final err = await widget.store.placeBet(
                                        marketId: widget.marketId,
                                        direction: _selectedDirection,
                                        stakeSol: stakeSol,
                                      );
                                      if (!dialogCtx.mounted) return;
                                      if (err != null) {
                                        setDialogState(() {
                                          signing = false;
                                          errorMsg = err;
                                        });
                                      } else {
                                        Navigator.of(dialogCtx).pop();
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Signed & placed ${stakeSol.toStringAsFixed(2)} SOL on ${market.symbol} $sideLabel!',
                                              ),
                                              behavior: SnackBarBehavior.floating,
                                            ),
                                          );
                                        }
                                      }
                                    },
                              style: FilledButton.styleFrom(
                                backgroundColor: c.signalGreen,
                                foregroundColor: c.onSignalGreen,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
                                ),
                              ),
                              child: signing
                                  ? Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: c.onSignalGreen,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text(
                                          'Signing...',
                                          style: TextStyle(fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    )
                                  : const Text(
                                      'Confirm & Sign',
                                      style: TextStyle(fontWeight: FontWeight.w800),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _confirmRow(
    TailPulseColors c,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 12.5, color: c.textTertiary)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: TailPulseTheme.mono(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: valueColor ?? c.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _closePosition(MemecoinMarket market, ActiveBet activeBet) async {
    if (_isClosingBet) return;
    final cashOut = market.cashOutValueSol(activeBet);
    if (cashOut < 0.005) return;
    final netDelta = cashOut - activeBet.stakeSol;
    final inProfit = netDelta >= 0;
    final liveWinPct = (market.liveWinProbFor(activeBet.direction) * 100).round();
    final c = context.tp;
    final accentColor = inProfit ? c.signalGreen : c.signalRed;
    final sign = inProfit ? '+' : '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: Text(
          'Cash Out Position?',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: c.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Priced live against ${market.symbol} win odds ($liveWinPct% chance) minus the 6.5% House Vault spread.',
              style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.subtle,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Original Stake', style: TextStyle(fontSize: 12, color: c.textTertiary)),
                      Text(
                        '${activeBet.stakeSol.toStringAsFixed(3)} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Cash Out Value', style: TextStyle(fontSize: 12, color: c.textTertiary)),
                      Text(
                        '${cashOut.toStringAsFixed(3)} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Realized P&L', style: TextStyle(fontSize: 12, color: c.textTertiary)),
                      Text(
                        '$sign${netDelta.toStringAsFixed(3)} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Keep Open', style: TextStyle(color: c.textSecondary)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: inProfit ? Colors.black : Colors.white,
              elevation: 0,
            ),
            child: Text(
              'Cash Out ${cashOut.toStringAsFixed(3)} SOL',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isClosingBet = true);
    final result = await widget.store.closeActiveBet(activeBet.id);
    if (!mounted) return;
    setState(() => _isClosingBet = false);
    final settledSol = result.cashOutSol ?? cashOut;
    final settledDelta = settledSol - activeBet.stakeSol;
    final settledSign = settledDelta >= 0 ? '+' : '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.error ??
              'Cashed out ${settledSol.toStringAsFixed(3)} SOL ($settledSign${settledDelta.toStringAsFixed(3)} SOL)',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openRelatedMarket(String marketId) {
    if (widget.embedded && widget.onSelectMarket != null) {
      widget.onSelectMarket!(marketId);
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ArenaScreen(store: widget.store, marketId: marketId),
      ),
    );
  }

  Widget _buildBackRow(BuildContext context) {
    final c = context.tp;
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: widget.onBack ?? () => Navigator.of(context).maybePop(),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.arrowLeft, size: 15, color: c.textSecondary),
              const SizedBox(width: 6),
              Text(
                'Markets',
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;

    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final market = widget.store.marketById(widget.marketId);
        final activeBet = widget.store.activeBetForMarket(market.id);
        final isUp = market.deltaPct >= 0;

        final content = LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 820;

            if (isWide) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (widget.embedded) ...[
                                _buildBackRow(context),
                                const SizedBox(height: 12),
                              ],
                              _buildMarketHeader(context, market, isUp),
                              const SizedBox(height: 18),
                              LiveTwapChart(market: market, height: 290),
                              const SizedBox(height: 14),
                              _buildRoundTimelineStrip(context, market),
                              const SizedBox(height: 18),
                              _buildPoolBarCard(context, market),
                              const SizedBox(height: 18),
                              _buildTokenFundamentalsCard(context, market),
                              const SizedBox(height: 18),
                              _buildRulesAndSource(context, market),
                              const SizedBox(height: 22),
                              _buildHoldersChatSection(context, market),
                            ],
                          ),
                        ),
                      ),
                      VerticalDivider(width: 1, thickness: 1, color: c.border),
                      Expanded(
                        flex: 2,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildOrderTicketCard(context, market, activeBet),
                              const SizedBox(height: 18),
                              _buildRelatedMarkets(context, market),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            // Mobile layout: Sticky market title on scroll + Scrollable Chart + Rules + Related, Bet Panel pinned at bottom.
            return Column(
              children: [
                ClipRect(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    height: _showStickyHeader ? 46 : 0,
                    child: OverflowBox(
                      alignment: Alignment.bottomCenter,
                      minHeight: 46,
                      maxHeight: 46,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: c.chrome,
                          border: Border(bottom: BorderSide(color: c.border)),
                        ),
                        child: Row(
                          children: [
                            if (widget.embedded) ...[
                              InkWell(
                                onTap: widget.onBack ?? () => Navigator.of(context).maybePop(),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                                  child: Icon(
                                    Icons.arrow_back_rounded,
                                    size: 18,
                                    color: c.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                            TokenAvatar(
                              symbol: market.symbol,
                              imageUrl: market.imageUrl,
                              size: 22,
                              circular: true,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${market.displayTitle} ${market.timeframe.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: c.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatPriceUsd(market.currentPriceUsd),
                              style: TailPulseTheme.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isUp ? c.signalGreen : c.signalRed,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: c.subtle,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: c.border),
                              ),
                              child: Text(
                                formatCountdown(market.secondsRemaining),
                                style: TailPulseTheme.mono(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.axis == Axis.vertical) {
                        final shouldShow = n.metrics.pixels > 96;
                        if (shouldShow != _showStickyHeader) {
                          setState(() => _showStickyHeader = shouldShow);
                        }
                      }
                      return false; // Let notification bubble to AppShell for auto-hide header/nav
                    },
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.embedded) ...[
                            _buildBackRow(context),
                            const SizedBox(height: 10),
                          ],
                          _buildMarketHeader(context, market, isUp),
                          const SizedBox(height: 14),
                          LiveTwapChart(market: market, height: 215),
                          const SizedBox(height: 12),
                          _buildRoundTimelineStrip(context, market),
                          const SizedBox(height: 14),
                          _buildPoolBarCard(context, market),
                          const SizedBox(height: 16),
                          _buildTokenFundamentalsCard(context, market),
                          const SizedBox(height: 16),
                          _buildRulesAndSource(context, market),
                          const SizedBox(height: 18),
                          _buildHoldersChatSection(context, market),
                          const SizedBox(height: 18),
                          _buildRelatedMarkets(context, market),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: c.chrome,
                    border: Border(top: BorderSide(color: c.border)),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    14,
                    12,
                    14,
                    14 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: _buildOrderTicketBody(
                    context,
                    market,
                    activeBet,
                    compact: true,
                  ),
                ),
              ],
            );
          },
        );

        if (widget.embedded) {
          return content;
        }

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(
              children: [
                const TickrLogo(size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '${market.displayTitle} ${market.timeframe.label}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: widget.store.isSignedIn
                    ? BalancePill(
                        balanceSol: widget.store.balanceSol,
                        isDevnet: widget.store.isDevnetLinked,
                      )
                    : FilledButton(
                        onPressed: () => showSignInModal(context, store: widget.store),
                        style: FilledButton.styleFrom(
                          backgroundColor: c.signalGreen,
                          foregroundColor: c.onSignalGreen,
                          minimumSize: const Size(44, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Sign up',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(height: 1, thickness: 1, color: c.border),
            ),
          ),
          body: SafeArea(child: content),
        );
      },
    );
  }

  /// Polymarket-style Market Header:
  /// Row 1: Token Badge + Market Title + Round Window | Stacked MM MIN SS SECS Countdown
  /// Row 2: Price To Beat | Current Price (with delta)
  Widget _buildMarketHeader(BuildContext context, MemecoinMarket market, bool isUp) {
    final c = context.tp;
    final mins = (market.secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final secs = (market.secondsRemaining % 60).toString().padLeft(2, '0');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            TokenAvatar(
              symbol: market.symbol,
              imageUrl: market.imageUrl,
              size: 44,
              borderRadius: 12,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${market.displayTitle} ${market.timeframe.label}',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Round #${market.roundId} · ${market.dexName} · ${formatCompactUsd(market.liquidityUsd)} Liq',
                    style: TailPulseTheme.mono(fontSize: 12, color: c.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Stacked MM MIN / SS SECS countdown (Polymarket-style).
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TimerUnit(
                  value: mins,
                  label: 'MIN',
                  highlight: market.isInTwapWindow,
                ),
                const SizedBox(width: 10),
                _TimerUnit(
                  value: secs,
                  label: 'SECS',
                  highlight: market.isInTwapWindow,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Price To Beat | Current Price row.
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Price To Beat',
                    style: TextStyle(fontSize: 12, color: c.textTertiary),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatPriceUsd(market.startPriceUsd),
                    style: TailPulseTheme.mono(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Container(width: 1, height: 34, color: c.border),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Current Price',
                        style: TextStyle(fontSize: 12, color: c.textTertiary),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${isUp ? "▲ +" : "▼ "}${market.deltaPct.toStringAsFixed(2)}%',
                        style: TailPulseTheme.mono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isUp ? c.signalGreen : c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatPriceUsd(market.currentPriceUsd),
                    style: TailPulseTheme.mono(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: isUp ? c.signalGreen : c.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Polymarket-style Past / Live / Next Round Timeline Strip below the chart.
  Widget _buildRoundTimelineStrip(BuildContext context, MemecoinMarket market) {
    final c = context.tp;
    final pastForMarket = widget.store.history
        .where((r) => r.marketId == market.id)
        .take(3)
        .toList();

    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          // Past outcomes pill.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: c.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Past',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                if (pastForMarket.isEmpty)
                  Row(
                    children: [
                      Icon(Icons.arrow_drop_up, size: 18, color: c.signalGreen),
                      Icon(Icons.arrow_drop_down, size: 18, color: c.textSecondary),
                      Icon(Icons.arrow_drop_up, size: 18, color: c.signalGreen),
                    ],
                  )
                else
                  ...pastForMarket.map((rec) {
                    final up = rec.winningDirection == PredictionDirection.up;
                    return Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Container(
                        width: 18,
                        height: 18,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: up ? c.signalGreenTint : c.subtle,
                        ),
                        child: Text(
                          up ? '▲' : '▼',
                          style: TextStyle(
                            fontSize: 9,
                            color: up ? c.signalGreen : c.textSecondary,
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _SlotPill(label: '#${market.roundId - 1}', active: false),
          const SizedBox(width: 8),
          _SlotPill(label: '#${market.roundId} · Live', active: true),
          const SizedBox(width: 8),
          _SlotPill(label: '#${market.roundId + 1} · Next', active: false),
        ],
      ),
    );
  }

  /// CoinMarketCap-style bare-background line-by-line Token Info section.
  Widget _buildTokenFundamentalsCard(BuildContext context, MemecoinMarket market) {
    final c = context.tp;
    final total = market.totalSupply > 0 ? market.totalSupply : 1000000000.0;
    final circ = market.circulatingSupply > 0
        ? market.circulatingSupply.clamp(0.0, total)
        : total;
    final locked = market.lockedSupply >= 0
        ? market.lockedSupply
        : (total - circ).clamp(0.0, total);
    final circPct = ((circ / total) * 100).round().clamp(0, 100);
    final lockedPct = 100 - circPct;
    final launched = (market.launchedAt != null && market.launchedAt!.isNotEmpty)
        ? market.launchedAt!
        : 'Solana Mainnet';
    final platform = (market.launchPlatform != null && market.launchPlatform!.isNotEmpty)
        ? market.launchPlatform!
        : '${market.dexName} (Solana)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '${market.symbol} Token Info',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              'CoinGecko Onchain',
              style: TailPulseTheme.mono(
                fontSize: 11,
                color: c.textTertiary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _cmcInfoRow(context, 'Launched', launched),
        _cmcInfoRow(context, 'Launched On', platform),
        _cmcInfoRow(
          context,
          'Liquidity Pools',
          '${formatCompactUsd(market.liquidityUsd)} · ${market.dexName}',
          highlight: true,
        ),
        if (market.marketCapUsd > 0)
          _cmcInfoRow(context, 'Market Cap', formatCompactUsd(market.marketCapUsd)),
        if (market.volume24hUsd > 0)
          _cmcInfoRow(context, 'Volume (24h)', formatCompactUsd(market.volume24hUsd)),
        _cmcInfoRow(
          context,
          'Total Supply',
          '${formatCompactNumber(total)} ${market.symbol}',
        ),
        _cmcInfoRow(
          context,
          'Circulating Supply',
          '${formatCompactNumber(circ)} ${market.symbol} ($circPct%)',
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 4,
              child: Row(
                children: [
                  if (circPct > 0)
                    Expanded(flex: circPct, child: Container(color: c.signalGreen)),
                  if (circPct > 0 && lockedPct > 0)
                    Container(width: 2, color: c.canvas),
                  if (lockedPct > 0)
                    Expanded(flex: lockedPct, child: Container(color: c.border)),
                ],
              ),
            ),
          ),
        ),
        _cmcInfoRow(
          context,
          'Locked Supply',
          locked > 0
              ? '${formatCompactNumber(locked)} ${market.symbol} ($lockedPct%)'
              : '0 (100% Unlocked)',
        ),
      ],
    );
  }

  Widget _cmcInfoRow(
    BuildContext context,
    String label,
    String value, {
    bool highlight = false,
  }) {
    final c = context.tp;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '$label:',
            style: TextStyle(fontSize: 13, color: c.textSecondary),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TailPulseTheme.mono(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: highlight ? c.signalGreen : c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPoolBarCard(BuildContext context, MemecoinMarket market) {
    final c = context.tp;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PoolSplitBar(
            upShare: market.upShare,
            upMultiplier: market.multiplierFor(PredictionDirection.up),
            downMultiplier: market.multiplierFor(PredictionDirection.down),
            sideALabel: market.kind == MarketKind.upDown
                ? '▲ UP'
                : market.sideALabel.toUpperCase(),
            sideBLabel: market.kind == MarketKind.upDown
                ? '▼ DOWN'
                : market.sideBLabel.toUpperCase(),
          ),
          const SizedBox(height: 8),
          Text(
            'Fixed odds locked on confirmation · Paid by House Vault',
            style: TailPulseTheme.mono(fontSize: 12, color: c.textTertiary),
          ),
        ],
      ),
    );
  }

  /// Polymarket-style Rules + CoinGecko Resolution Source block.
  Widget _buildRulesAndSource(BuildContext context, MemecoinMarket market) {
    final c = context.tp;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Rules',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'This ${market.timeframe.label} market settles automatically using ${market.settlementSource} for ${market.symbol} on ${market.dexName}. Final-window TWAP averaging (${market.timeframe.twapWindowSeconds}s) prevents last-second price manipulation. Winners split the settled pool minus a 2% fee; rounds with a market-neutral seed ensure solo liquidity, and any one-sided void round is 100% refunded with 0% fee.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            onTap: () => showTermsOfUseSheet(context),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                'Read full Terms of Use →',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.signalGreen,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.signalGreenTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(LucideIcons.database, size: 17, color: c.signalGreen),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Resolution Source · Data by CoinGecko API',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'pro-api.coingecko.com/api/v3/onchain/networks/solana/tokens/${market.tokenAddress.substring(0, 8)}...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TailPulseTheme.mono(
                        fontSize: 11.5,
                        color: c.signalGreen,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Polymarket-style Comments & Holders Chat Box.
  Widget _buildHoldersChatSection(BuildContext context, MemecoinMarket market) {
    final c = context.tp;
    final allComments = widget.store.commentsForMarket(market.id);
    final comments = _holdersOnly
        ? allComments.where((m) => m.isHolder).toList()
        : allComments;

    String timeAgo(DateTime dt) {
      final diff = DateTime.now().difference(dt);
      if (diff.inSeconds < 60) return 'just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      return '${diff.inHours}h ago';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: Comments (N) + Holders filter toggle.
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Comments (${allComments.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            InkWell(
              onTap: () => setState(() => _holdersOnly = !_holdersOnly),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _holdersOnly ? c.signalGreenTint : c.card,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _holdersOnly ? c.signalGreen : c.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _holdersOnly ? LucideIcons.check : LucideIcons.users,
                      size: 13,
                      color: _holdersOnly ? c.signalGreen : c.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Holders',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _holdersOnly ? c.signalGreen : c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Comment input box + inline Post button.
        Container(
          padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _commentController,
                  onSubmitted: (_) => _submitComment(market),
                  style: TextStyle(fontSize: 14, color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Add a comment...',
                    hintStyle: TextStyle(fontSize: 14, color: c.textTertiary),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => _submitComment(market),
                style: FilledButton.styleFrom(
                  backgroundColor: c.subtle,
                  foregroundColor: c.textPrimary,
                  elevation: 0,
                  minimumSize: const Size(44, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'Post',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Subtle Polymarket-style safety notice.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(LucideIcons.shieldAlert, size: 14, color: c.textTertiary),
              const SizedBox(width: 6),
              Text(
                'Beware of external links.',
                style: TextStyle(fontSize: 12, color: c.textTertiary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (comments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              _holdersOnly
                  ? 'No holder comments yet. Place a bet to post with a Holder badge.'
                  : 'Be the first to share a take on ${market.symbol}.',
              style: TextStyle(fontSize: 13, color: c.textTertiary),
            ),
          )
        else
          ...comments.map((comment) {
            final isUpHolder = comment.holderDirection == PredictionDirection.up;
            final holderLabel = isUpHolder ? market.sideALabel : market.sideBLabel;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SolanaIdenticon(
                    seed: comment.authorHandle,
                    size: 32,
                    borderRadius: 9,
                    padding: 4,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              comment.authorHandle,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: c.textPrimary,
                              ),
                            ),
                            if (comment.isHolder)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isUpHolder ? c.signalGreenTint : c.subtle,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  '$holderLabel · ${comment.holderStakeSol.toStringAsFixed(1)} SOL',
                                  style: TailPulseTheme.mono(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: isUpHolder ? c.signalGreen : c.textSecondary,
                                  ),
                                ),
                              ),
                            Text(
                              timeAgo(comment.createdAt),
                              style: TextStyle(fontSize: 11.5, color: c.textTertiary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          comment.text,
                          style: TextStyle(
                            fontSize: 14,
                            color: c.textPrimary,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => widget.store
                              .toggleLikeComment(market.id, comment.id),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  comment.likedByMe
                                      ? Icons.favorite
                                      : LucideIcons.heart,
                                  size: 14,
                                  color: comment.likedByMe
                                      ? c.signalGreen
                                      : c.textTertiary,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '${comment.likes}',
                                  style: TailPulseTheme.mono(
                                    fontSize: 12,
                                    color: comment.likedByMe
                                        ? c.signalGreen
                                        : c.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildOrderTicketCard(
    BuildContext context,
    MemecoinMarket market,
    ActiveBet? activeBet,
  ) {
    final c = context.tp;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildOrderTicketBody(context, market, activeBet, compact: false),
          const SizedBox(height: 12),
          Center(
            child: InkWell(
              onTap: () => showTermsOfUseSheet(context),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(fontSize: 11.5, color: c.textTertiary),
                    children: [
                      const TextSpan(text: 'By trading, you agree to the '),
                      TextSpan(
                        text: 'Terms of Use',
                        style: TextStyle(
                          color: c.textSecondary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Polymarket One-Tap Buy Order Ticket:
  /// 1) Pick Side (Up / Down)
  /// 2) Tap any of the 3 One-Tap SOL boxes showing exact estimated payout!
  Widget _buildOrderTicketBody(
    BuildContext context,
    MemecoinMarket market,
    ActiveBet? activeBet, {
    required bool compact,
  }) {
    final c = context.tp;

    if (activeBet != null) {
      final isWinning = (activeBet.direction == PredictionDirection.up &&
              market.currentPriceUsd >= activeBet.entryPriceUsd) ||
          (activeBet.direction == PredictionDirection.down &&
              market.currentPriceUsd < activeBet.entryPriceUsd);
      final estPayout =
          activeBet.stakeSol * market.multiplierFor(activeBet.direction);
      final sideName = activeBet.direction == PredictionDirection.up
          ? market.sideALabel
          : market.sideBLabel;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isWinning ? c.signalGreen : c.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isWinning ? 'CURRENTLY WINNING' : 'CURRENTLY TRAILING',
                    style: TailPulseTheme.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isWinning ? c.signalGreen : c.textSecondary,
                    ),
                  ),
                ],
              ),
              Text(
                formatCountdown(market.secondsRemaining),
                style: TailPulseTheme.mono(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '$sideName · ${activeBet.stakeSol.toStringAsFixed(2)} SOL',
                style: TailPulseTheme.mono(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              Text(
                'Est. ${estPayout.toStringAsFixed(2)} SOL',
                style: TailPulseTheme.mono(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isWinning ? c.signalGreen : c.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Locked at ${formatPriceUsd(activeBet.entryPriceUsd)} · Settling via CoinGecko TWAP.',
            style: TextStyle(fontSize: 12.5, color: c.textSecondary),
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (_) {
              final isLocked = market.isCashOutLocked;
              final liveCashOut = market.cashOutValueSol(activeBet);
              final canClose = !isLocked && liveCashOut >= 0.005;
              final delta = liveCashOut - activeBet.stakeSol;
              final inProfit = delta >= 0;
              final btnColor = !canClose
                  ? c.textTertiary
                  : (inProfit ? c.signalGreen : c.signalRed);
              final sign = inProfit ? '+' : '';
              final String label;
              if (isLocked) {
                label = 'Cash Out Locked (TWAP Window)';
              } else if (!canClose) {
                label = 'Cash Out Suspended (Out of Money)';
              } else {
                label =
                    'Cash Out · ${liveCashOut.toStringAsFixed(3)} SOL ($sign${delta.toStringAsFixed(3)})';
              }
              return SizedBox(
                height: 42,
                child: OutlinedButton(
                  onPressed: (canClose && !_isClosingBet)
                      ? () => _closePosition(market, activeBet)
                      : null,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: canClose
                        ? btnColor.withValues(alpha: 0.10)
                        : Colors.transparent,
                    foregroundColor: btnColor,
                    side: BorderSide(
                      color: canClose
                          ? btnColor.withValues(alpha: 0.45)
                          : c.border,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: _isClosingBet
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          label,
                          style: TailPulseTheme.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: btnColor,
                          ),
                        ),
                ),
              );
            },
          ),
        ],
      );
    }

    final upLocked = market.isSideLocked(PredictionDirection.up);
    final downLocked = market.isSideLocked(PredictionDirection.down);
    final bothLocked = upLocked && downLocked;
    final activeDir = _effectiveDirection(market);
    final upSelected = activeDir == PredictionDirection.up;
    final upMult = market.multiplierFor(PredictionDirection.up);
    final downMult = market.multiplierFor(PredictionDirection.down);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!compact) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Place Prediction',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              Text(
                market.timeframe.label,
                style: TailPulseTheme.mono(fontSize: 12, color: c.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],

        // Row 1: Select Side (Signal Green Up vs Crisp Monochrome Down; Locked for heavy favorites).
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 46,
                child: FilledButton(
                  onPressed: upLocked
                      ? null
                      : () => setState(() => _selectedDirection = PredictionDirection.up),
                  style: FilledButton.styleFrom(
                    backgroundColor: upSelected && !upLocked ? c.signalGreen : c.subtle,
                    disabledBackgroundColor: c.subtle.withValues(alpha: 0.6),
                    foregroundColor: upSelected && !upLocked ? c.onSignalGreen : c.textSecondary,
                    disabledForegroundColor: c.textTertiary,
                    elevation: 0,
                    side: BorderSide(
                      color: upSelected && !upLocked ? c.signalGreen : c.border,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  child: upLocked
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock_outline_rounded, size: 14, color: c.textTertiary),
                            const SizedBox(width: 5),
                            Text(
                              '${market.sideALabel} · Locked',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TailPulseTheme.mono(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: c.textTertiary,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          '${market.sideALabel} ${upMult.toStringAsFixed(2)}x',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: upSelected ? c.onSignalGreen : c.textSecondary,
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 46,
                child: FilledButton(
                  onPressed: downLocked
                      ? null
                      : () => setState(() => _selectedDirection = PredictionDirection.down),
                  style: FilledButton.styleFrom(
                    backgroundColor: !upSelected && !downLocked
                        ? (market.kind == MarketKind.battle ? c.downFill : c.signalRed)
                        : c.subtle,
                    disabledBackgroundColor: c.subtle.withValues(alpha: 0.6),
                    foregroundColor: !upSelected && !downLocked
                        ? (market.kind == MarketKind.battle ? c.onDownFill : c.onSignalRed)
                        : c.textSecondary,
                    disabledForegroundColor: c.textTertiary,
                    elevation: 0,
                    side: BorderSide(
                      color: !upSelected && !downLocked
                          ? (market.kind == MarketKind.battle ? c.downFill : c.signalRed)
                          : c.border,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  child: downLocked
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock_outline_rounded, size: 14, color: c.textTertiary),
                            const SizedBox(width: 5),
                            Text(
                              '${market.sideBLabel} · Locked',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TailPulseTheme.mono(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: c.textTertiary,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          '${market.sideBLabel} ${downMult.toStringAsFixed(2)}x',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: !upSelected
                                ? (market.kind == MarketKind.battle ? c.onDownFill : c.onSignalRed)
                                : c.textSecondary,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Row 2: Editable Custom SOL Stake + Quick-Tap Presets & Max
        Builder(
          builder: (_) {
            final estWin = _selectedStake > 0
                ? market.estimatedPayout(activeDir, _selectedStake)
                : 0.0;
            final maxSpendable = widget.store.isSignedIn
                ? (((widget.store.balanceSol - 0.005).clamp(0.0, 1000000.0)) * 100)
                        .floorToDouble() /
                    100.0
                : 1.0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: c.canvas,
                    borderRadius: BorderRadius.circular(11),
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
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,4}')),
                          ],
                          onChanged: (raw) {
                            final parsed = double.tryParse(raw.trim());
                            setState(() {
                              _selectedStake = (parsed != null && parsed > 0) ? parsed : 0.0;
                            });
                          },
                          style: TailPulseTheme.mono(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: '0.1',
                            hintStyle: TailPulseTheme.mono(
                              fontSize: 14.5,
                              color: c.textTertiary,
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      Text(
                        'SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: c.signalGreenTint,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          'Win ${estWin.toStringAsFixed(2)}',
                          style: TailPulseTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: c.signalGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ..._oneTapStakes.map((stake) {
                      final selected = (_selectedStake - stake).abs() < 1e-6;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Material(
                            color: selected ? c.signalGreenTint : c.canvas,
                            borderRadius: BorderRadius.circular(9),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _setStakeValue(stake),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Center(
                                  child: Text(
                                    '${_formatStake(stake)} SOL',
                                    style: TailPulseTheme.mono(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: selected ? c.signalGreen : c.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    Expanded(
                      child: Material(
                        color: maxSpendable > 0 && (_selectedStake - maxSpendable).abs() < 1e-6
                            ? c.signalGreenTint
                            : c.canvas,
                        borderRadius: BorderRadius.circular(9),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: maxSpendable > 0 ? () => _setStakeValue(maxSpendable) : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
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
                    ),
                  ],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),

        // Row 3: Explicit Review & Sign CTA Button
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: (bothLocked || _selectedStake <= 0)
                ? null
                : () => _reviewAndConfirmBet(market, _selectedStake),
            style: FilledButton.styleFrom(
              backgroundColor: upSelected
                  ? c.signalGreen
                  : (market.kind == MarketKind.battle ? c.downFill : c.signalRed),
              disabledBackgroundColor: c.subtle,
              foregroundColor: upSelected
                  ? c.onSignalGreen
                  : (market.kind == MarketKind.battle ? c.onDownFill : c.onSignalRed),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            child: Text(
              bothLocked
                  ? 'Market Temporarily Locked'
                  : (_selectedStake <= 0
                      ? 'Enter Stake Amount'
                      : 'Review & Sign · ${upSelected ? market.sideALabel : market.sideBLabel} ${_formatStake(_selectedStake)} SOL'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TailPulseTheme.mono(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: (bothLocked || _selectedStake <= 0)
                    ? c.textTertiary
                    : (upSelected
                        ? c.onSignalGreen
                        : (market.kind == MarketKind.battle ? c.onDownFill : c.onSignalRed)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Polymarket-style Related Markets list (to switch between 1m / 5m / 15m markets cleanly).
  Widget _buildRelatedMarkets(BuildContext context, MemecoinMarket current) {
    final c = context.tp;
    final others = widget.store.markets.where((m) {
      if (m.id == current.id) return false;
      if (_relatedFilter == '5m') return m.timeframe == MarketTimeframe.fiveMin;
      if (_relatedFilter == '15m') return m.timeframe == MarketTimeframe.fifteenMin;
      return true;
    }).take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Related Markets',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            Wrap(
              spacing: 6,
              children: ['All', '5m', '15m'].map((f) {
                final sel = _relatedFilter == f;
                return InkWell(
                  onTap: () => setState(() => _relatedFilter = f),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: sel ? c.subtle : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: sel ? c.border : Colors.transparent),
                    ),
                    child: Text(
                      f,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                        color: sel ? c.textPrimary : c.textSecondary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...others.map((m) {
          final pct = (m.upShare * 100).round();
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => _openRelatedMarket(m.id),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    TokenAvatar(
                      symbol: m.symbol,
                      imageUrl: m.imageUrl,
                      size: 32,
                      borderRadius: 8,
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
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                          Text(
                            '${m.timeframe.label} · ${formatCountdown(m.secondsRemaining)}',
                            style: TailPulseTheme.mono(
                              fontSize: 11,
                              color: c.textTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.signalGreen,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$pct%',
                              style: TailPulseTheme.mono(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          m.gaugeSubtitle,
                          style: TextStyle(fontSize: 10.5, color: c.textTertiary),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _TimerUnit extends StatelessWidget {
  const _TimerUnit({
    required this.value,
    required this.label,
    required this.highlight,
  });

  final String value;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TailPulseTheme.mono(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: highlight ? c.signalGreen : c.textPrimary,
          ),
        ),
        Text(
          label,
          style: TailPulseTheme.mono(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: c.textTertiary,
          ),
        ),
      ],
    );
  }
}

class _SlotPill extends StatelessWidget {
  const _SlotPill({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? c.downFill : c.card,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: active ? c.downFill : c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (active) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.signalGreen,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TailPulseTheme.mono(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active ? c.onDownFill : c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
