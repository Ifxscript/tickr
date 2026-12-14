import 'package:flutter/material.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/featured_combos_strip.dart';
import '../widgets/live_twap_chart.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/shared_components.dart';

class MarketsScreen extends StatelessWidget {
  const MarketsScreen({
    super.key,
    required this.store,
    required this.searchQuery,
    required this.selectedFilter,
    required this.onResetFilters,
    required this.onOpenMarket,
    this.isHomeMode = false,
    this.onOpenComboTab,
    this.onOpenSinglesTab,
  });

  final TailPulseStore store;
  final String searchQuery;
  final String selectedFilter;
  final VoidCallback onResetFilters;
  final ValueChanged<String> onOpenMarket;
  final bool isHomeMode;
  final VoidCallback? onOpenComboTab;
  final VoidCallback? onOpenSinglesTab;

  Future<void> _handleCardQuickPick(
    BuildContext context,
    MemecoinMarket market,
    PredictionDirection direction,
  ) async {
    if (!store.isSignedIn) {
      final sideLabel =
          direction == PredictionDirection.up ? market.sideALabel : market.sideBLabel;
      final signedIn = await showSignInModal(
        context,
        store: store,
        actionContext: 'Sign in to predict ${market.symbol} · $sideLabel',
      );
      if (!signedIn || !context.mounted) return;
    }
    onOpenMarket(market.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final filtered = store.markets.where((m) {
      final q = searchQuery.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          m.symbol.toLowerCase().contains(q) ||
          m.name.toLowerCase().contains(q) ||
          m.displayTitle.toLowerCase().contains(q) ||
          m.dexName.toLowerCase().contains(q) ||
          m.tokenAddress.toLowerCase().contains(q);
      if (!matchesQuery) return false;

      switch (selectedFilter) {
        case 'Live':
          return m.timeframe == MarketTimeframe.oneMin ||
              m.timeframe == MarketTimeframe.fiveMin;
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

    if (selectedFilter == 'All' && searchQuery.trim().isEmpty) {
      int survivalCount = 0;
      filtered.removeWhere((m) {
        if (m.kind == MarketKind.survival) {
          survivalCount++;
          return survivalCount > 4;
        }
        return false;
      });
    } else if (selectedFilter == 'Top 10') {
      filtered.sort((a, b) {
        final ra = a.trendingRank > 0 ? a.trendingRank : 999;
        final rb = b.trendingRank > 0 ? b.trendingRank : 999;
        return ra.compareTo(rb);
      });
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 1080
            ? 4
            : width >= 780
                ? 3
                : width >= 520
                    ? 2
                    : 1;
        final horizontalPad = width >= 820 ? 24.0 : 14.0;
        final showHomeHero = isHomeMode &&
            selectedFilter == 'All' &&
            searchQuery.trim().isEmpty &&
            filtered.length >= 2;
        final featuredMarkets = showHomeHero
            ? filtered
                .where((m) =>
                    m.kind == MarketKind.battle ||
                    m.kind == MarketKind.target ||
                    m.kind == MarketKind.upDown ||
                    m.kind == MarketKind.volume)
                .take(4)
                .toList()
            : const <MemecoinMarket>[];
        final featuredCombos = showHomeHero
            ? buildFeaturedCombos(store.markets)
            : const <FeaturedComboPreset>[];

        return CustomScrollView(
          slivers: [
            if (showHomeHero && (featuredMarkets.isNotEmpty || featuredCombos.isNotEmpty))
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(horizontalPad, 16, horizontalPad, 4),
                  child: HomeCombinedHeroCarousel(
                    store: store,
                    featuredMarkets: featuredMarkets,
                    featuredCombos: featuredCombos,
                    isDesktop: width >= 900,
                    singleCardBuilder: (m) => _MarketTypeCardRouter(
                      market: m,
                      activeBet: store.activeBetForMarket(m.id),
                      onOpenArena: () => onOpenMarket(m.id),
                      onQuickPick: (dir) => _handleCardQuickPick(context, m, dir),
                      onTapSafety: () => showSafetyGuardrailsSheet(context, m),
                    ),
                    onOpenComboTab: onOpenComboTab ?? () {},
                    onOpenMarket: onOpenMarket,
                    onOpenSinglesTab: onOpenSinglesTab,
                  ),
                ),
              ),
            if (showHomeHero && featuredCombos.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(horizontalPad, 18, horizontalPad, 4),
                  child: FeaturedCombosStrip(
                    store: store,
                    presets: featuredCombos,
                    onOpenComboTab: onOpenComboTab ?? () {},
                  ),
                ),
              ),
            if (showHomeHero && featuredMarkets.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(horizontalPad, 20, horizontalPad, 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Live Singles',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      if (onOpenSinglesTab != null)
                        InkWell(
                          onTap: onOpenSinglesTab,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Text(
                              'View all →',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: c.signalGreen,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'No Solana markets match "$selectedFilter".',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: onResetFilters,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.border),
                          ),
                          child: const Text('Reset Filters'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (selectedFilter == 'Top 10')
              SliverPadding(
                padding: EdgeInsets.fromLTRB(horizontalPad, 16, horizontalPad, 8),
                sliver: SliverToBoxAdapter(
                  child: _LongTailTrendingLeaderboard(
                    markets: filtered,
                    store: store,
                    isDesktop: width >= 860,
                    onOpenMarket: onOpenMarket,
                    onQuickPick: (m, dir) => _handleCardQuickPick(context, m, dir),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(horizontalPad, 16, horizontalPad, 8),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent: 214,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final market = filtered[index];
                      final activeBet = store.activeBetForMarket(market.id);
                      return _MarketTypeCardRouter(
                        market: market,
                        activeBet: activeBet,
                        onOpenArena: () => onOpenMarket(market.id),
                        onQuickPick: (dir) => _handleCardQuickPick(context, market, dir),
                        onTapSafety: () => showSafetyGuardrailsSheet(context, market),
                      );
                    },
                    childCount: filtered.length,
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: CoinGeckoAttributionFooter()),
          ],
        );
      },
    );
  }
}

/// Desktop Polymarket-style 2-Column Hero Showcase:
/// Left (~68%): Featured Hero Card (Outcomes + Live TWAP Chart) + < Prev / Dots / Next > bar.
/// Right (~32%): Auto-Copy Highlight Banner + Hot Solana Markets (1-5).
class _DesktopPolymarketHero extends StatefulWidget {
  const _DesktopPolymarketHero({
    required this.featuredMarkets,
    required this.hotMarkets,
    required this.onOpenMarket,
    required this.onQuickPick,
  });

  final List<MemecoinMarket> featuredMarkets;
  final List<MemecoinMarket> hotMarkets;
  final ValueChanged<String> onOpenMarket;
  final void Function(MemecoinMarket market, PredictionDirection dir) onQuickPick;

  @override
  State<_DesktopPolymarketHero> createState() => _DesktopPolymarketHeroState();
}

class _DesktopPolymarketHeroState extends State<_DesktopPolymarketHero> {
  int _index = 0;

  void _step(int delta) {
    final len = widget.featuredMarkets.length;
    setState(() {
      _index = (_index + delta + len) % len;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final len = widget.featuredMarkets.length;
    final market = widget.featuredMarkets[_index % len];
    final prevMarket = widget.featuredMarkets[(_index - 1 + len) % len];
    final nextMarket = widget.featuredMarkets[(_index + 1) % len];
    final upPct = (market.upShare * 100).round().clamp(1, 99);
    final downPct = 100 - upPct;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left Column: Hero Featured Card + Prev / Dots / Next controls.
        Expanded(
          flex: 7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () => widget.onOpenMarket(market.id),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: c.card,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Hero Header.
                      Row(
                        children: [
                          TokenAvatar(
                            symbol: market.symbol,
                            imageUrl: market.imageUrl,
                            size: 42,
                            borderRadius: 11,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              market.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: c.signalGreenTint,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '● ${market.timeframe.label} · ${formatCountdown(market.secondsRemaining)}',
                              style: TailPulseTheme.mono(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: c.signalGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Hero Split Body: Outcomes + Context (left) | Live TWAP Chart (right).
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _HeroOutcomeRow(
                                  label: market.sideALabel,
                                  pct: upPct,
                                  highlight: true,
                                  onTap: () => widget.onQuickPick(
                                    market,
                                    PredictionDirection.up,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                _HeroOutcomeRow(
                                  label: market.sideBLabel,
                                  pct: downPct,
                                  highlight: false,
                                  onTap: () => widget.onQuickPick(
                                    market,
                                    PredictionDirection.down,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  '${market.dexName} · ${formatCompactUsd(market.liquidityUsd)} Liquidity',
                                  style: TailPulseTheme.mono(
                                    fontSize: 12,
                                    color: c.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Settled automatically by ${market.settlementSource}.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: c.textTertiary,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(height: 22),
                                Row(
                                  children: [
                                    Text(
                                      '${market.totalPoolSol.toStringAsFixed(0)} SOL Pool',
                                      style: TailPulseTheme.mono(
                                        fontSize: 12,
                                        color: c.textTertiary,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '· ${formatPriceUsd(market.currentPriceUsd)}',
                                      style: TailPulseTheme.mono(
                                        fontSize: 12,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            flex: 6,
                            child: LiveTwapChart(market: market, height: 220),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Polymarket-style Bottom Hero Bar: < Prev Market | Dots | Next Market >
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => _step(-1),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.textSecondary,
                      backgroundColor: c.card,
                      side: BorderSide(color: c.border),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 210),
                      child: Text(
                        '<  ${prevMarket.displayTitle}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(len, (i) {
                        final active = i == _index;
                        return GestureDetector(
                          onTap: () => setState(() => _index = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: active ? 22 : 6,
                            height: 5,
                            decoration: BoxDecoration(
                              color: active ? c.textPrimary : c.border,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => _step(1),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.textSecondary,
                      backgroundColor: c.card,
                      side: BorderSide(color: c.border),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 210),
                      child: Text(
                        '${nextMarket.displayTitle}  >',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 18),

        // Right Sidebar: Auto-Copy Highlight + Hot Solana Markets (1-5).
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: c.signalGreen,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Auto-Copy Top Predictors',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Mirror verified Solana predictors on Rank automatically. 5% profit share on wins only.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: c.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Text(
                'Hot markets',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              ...List.generate(widget.hotMarkets.length, (i) {
                final m = widget.hotMarkets[i];
                return InkWell(
                  onTap: () => widget.onOpenMarket(m.id),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 22,
                          child: Text(
                            '${i + 1}',
                            style: TailPulseTheme.mono(
                              fontSize: 12.5,
                              color: c.textTertiary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            m.symbol,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          '${formatCompactUsd(m.liquidityUsd)} Liq',
                          style: TailPulseTheme.mono(
                            fontSize: 12,
                            color: c.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: c.textTertiary,
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeroOutcomeRow extends StatelessWidget {
  const _HeroOutcomeRow({
    required this.label,
    required this.pct,
    required this.highlight,
    required this.onTap,
  });

  final String label;
  final int pct;
  final bool highlight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: highlight ? c.signalGreen : c.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
            Text(
              '$pct%',
              style: TailPulseTheme.mono(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: highlight ? c.signalGreen : c.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Polymarket-style peeking Trending Carousel with expanding pill indicator dots.
class _TrendingFeaturedCarousel extends StatefulWidget {
  const _TrendingFeaturedCarousel({
    required this.markets,
    required this.viewportFraction,
    required this.onOpenMarket,
    required this.onQuickPick,
  });

  final List<MemecoinMarket> markets;
  final double viewportFraction;
  final ValueChanged<String> onOpenMarket;
  final void Function(MemecoinMarket market, PredictionDirection dir) onQuickPick;

  @override
  State<_TrendingFeaturedCarousel> createState() =>
      _TrendingFeaturedCarouselState();
}

class _TrendingFeaturedCarouselState extends State<_TrendingFeaturedCarousel> {
  late PageController _controller;
  int _activeIndex = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController(viewportFraction: widget.viewportFraction);
  }

  @override
  void didUpdateWidget(covariant _TrendingFeaturedCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.viewportFraction - widget.viewportFraction).abs() > 0.01) {
      _controller.dispose();
      _controller = PageController(
        viewportFraction: widget.viewportFraction,
        initialPage: _activeIndex,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final disableAnim = MediaQuery.disableAnimationsOf(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 196,
          child: PageView.builder(
            controller: _controller,
            padEnds: false,
            itemCount: widget.markets.length,
            onPageChanged: (i) => setState(() => _activeIndex = i),
            itemBuilder: (context, index) {
              final market = widget.markets[index];
              final upPct = (market.upShare * 100).round().clamp(1, 99);
              final downPct = 100 - upPct;

              return Padding(
                padding: EdgeInsets.only(
                  left: index == 0 ? 14 : 6,
                  right: index == widget.markets.length - 1 ? 14 : 6,
                ),
                child: InkWell(
                  onTap: () => widget.onOpenMarket(market.id),
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 15, 16, 13),
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Top Row: Emblem + Title + Countdown.
                        Row(
                          children: [
                            TokenAvatar(
                              symbol: market.symbol,
                              imageUrl: market.imageUrl,
                              size: 38,
                              circular: true,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    market.displayTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${market.timeframe.label} · ${formatCountdown(market.secondsRemaining)} left',
                                    style: TailPulseTheme.mono(
                                      fontSize: 11.5,
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Outcome Row 1 (Side A — Signal Green).
                        _CarouselOutcomeRow(
                          label: market.sideALabel,
                          pct: upPct,
                          barColor: c.signalGreen,
                          pillBg: c.signalGreen,
                          pillFg: c.onSignalGreen,
                          onTap: () =>
                              widget.onQuickPick(market, PredictionDirection.up),
                        ),
                        const SizedBox(height: 10),

                        // Outcome Row 2 (Side B — Crisp Monochrome).
                        _CarouselOutcomeRow(
                          label: market.sideBLabel,
                          pct: downPct,
                          barColor: c.textSecondary,
                          pillBg: c.subtle,
                          pillFg: c.textPrimary,
                          pillBorder: c.border,
                          onTap: () =>
                              widget.onQuickPick(market, PredictionDirection.down),
                        ),
                        const Spacer(),

                        // Footer: Pool Vol + CoinGecko source.
                        Text(
                          '${market.totalPoolSol.toStringAsFixed(0)} SOL Pool · ${market.kind.categoryLabel}',
                          style: TailPulseTheme.mono(
                            fontSize: 11.5,
                            color: c.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),

        // Polymarket-style dot + expanding active white pill indicator.
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.markets.length, (i) {
            final active = i == _activeIndex;
            return AnimatedContainer(
              duration: disableAnim
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 22 : 6,
              height: 5,
              decoration: BoxDecoration(
                color: active ? c.textPrimary : c.border,
                borderRadius: BorderRadius.circular(999),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _CarouselOutcomeRow extends StatelessWidget {
  const _CarouselOutcomeRow({
    required this.label,
    required this.pct,
    required this.barColor,
    required this.pillBg,
    required this.pillFg,
    required this.onTap,
    this.pillBorder,
  });

  final String label;
  final int pct;
  final Color barColor;
  final Color pillBg;
  final Color pillFg;
  final Color? pillBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 3,
                  child: Stack(
                    children: [
                      Container(color: c.border.withValues(alpha: 0.4)),
                      FractionallySizedBox(
                        widthFactor: (pct / 100).clamp(0.08, 1.0),
                        child: Container(color: barColor),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            width: 58,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(9),
              border: pillBorder != null ? Border.all(color: pillBorder!) : null,
            ),
            child: Text(
              '$pct%',
              style: TailPulseTheme.mono(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: pillFg,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Routes each MarketKind to its own distinct, purpose-built Polymarket-style card.
class _MarketTypeCardRouter extends StatelessWidget {
  const _MarketTypeCardRouter({
    required this.market,
    required this.activeBet,
    required this.onOpenArena,
    required this.onQuickPick,
    required this.onTapSafety,
  });

  final MemecoinMarket market;
  final ActiveBet? activeBet;
  final VoidCallback onOpenArena;
  final ValueChanged<PredictionDirection> onQuickPick;
  final VoidCallback onTapSafety;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final upPct = (market.upShare * 100).round().clamp(1, 99);
    final downPct = 100 - upPct;
    final upMult = market.multiplierFor(PredictionDirection.up);
    final downMult = market.multiplierFor(PredictionDirection.down);

    Widget body;
    String leftPillLabel;
    String rightPillLabel;
    switch (market.kind) {
      case MarketKind.upDown:
        body = _buildUpDownBento(context);
        leftPillLabel = '▲ Up ${upMult.toStringAsFixed(2)}x';
        rightPillLabel = '▼ Down ${downMult.toStringAsFixed(2)}x';
        break;
      case MarketKind.battle:
        body = _buildBattleBento(context, upPct, downPct);
        leftPillLabel = '${market.sideALabel} ${upMult.toStringAsFixed(2)}x';
        rightPillLabel = '${market.sideBLabel} ${downMult.toStringAsFixed(2)}x';
        break;
      case MarketKind.buySell:
        body = _buildFlowBento(context);
        leftPillLabel = 'Buys ${upMult.toStringAsFixed(2)}x';
        rightPillLabel = 'Sells ${downMult.toStringAsFixed(2)}x';
        break;
      case MarketKind.target:
        body = _buildTargetBento(context);
        leftPillLabel = 'Yes $upPct%';
        rightPillLabel = 'No $downPct%';
        break;
      case MarketKind.survival:
        body = _buildSurvivalBento(context);
        leftPillLabel = 'Yes $upPct%';
        rightPillLabel = 'No $downPct%';
        break;
      case MarketKind.volume:
        body = _buildVolumeBento(context);
        leftPillLabel = 'Yes $upPct%';
        rightPillLabel = 'No $downPct%';
        break;
    }

    return Semantics(
      button: true,
      label:
          '${market.displayTitle}, ${market.kind.categoryLabel}, ${formatCountdown(market.secondsRemaining)} remaining',
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: activeBet != null ? c.signalGreen : c.border.withValues(alpha: 0.85),
            width: activeBet != null ? 1.4 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpenArena,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildBentoHeader(context),
                const SizedBox(height: 12),
                Expanded(child: body),
                const SizedBox(height: 12),
                _buildSegmentedPillControl(
                  context,
                  leftLabel: leftPillLabel,
                  rightLabel: rightPillLabel,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBentoHeader(BuildContext context) {
    final c = context.tp;
    final oppSymbol = market.opponentSymbol ?? market.sideBLabel;
    final headerTitle = market.kind == MarketKind.upDown
        ? market.symbol
        : market.kind == MarketKind.battle
            ? '${market.sideALabel} vs ${market.sideBLabel}'
            : market.displayTitle;

    return Row(
      children: [
        if (market.kind == MarketKind.battle)
          SizedBox(
            width: 44,
            height: 28,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  child: TokenAvatar(
                    symbol: market.symbol,
                    imageUrl: market.imageUrl,
                    size: 28,
                    circular: true,
                  ),
                ),
                Positioned(
                  left: 16,
                  top: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: c.card, width: 1.5),
                    ),
                    child: TokenAvatar(
                      symbol: oppSymbol,
                      imageUrl: market.opponentImageUrl,
                      size: 26,
                      circular: true,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          TokenAvatar(
            symbol: market.symbol,
            imageUrl: market.imageUrl,
            size: 28,
            circular: true,
          ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                headerTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                  letterSpacing: -0.2,
                  height: 1.15,
                ),
              ),
              Text(
                '${market.kind.categoryLabel} · ${market.timeframe.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: c.textTertiary,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          onTap: onTapSafety,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: c.subtle,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: c.signalGreen),
                ),
                const SizedBox(width: 5),
                Text(
                  formatCountdown(market.secondsRemaining),
                  style: TailPulseTheme.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 1. UP / DOWN BENTO (Apple Stocks style): Giant price + delta left, clean floating sparkline right.
  Widget _buildUpDownBento(BuildContext context) {
    final c = context.tp;
    final pctDelta = market.deltaPct;
    final isPositive = pctDelta >= 0;
    final deltaStr = '${isPositive ? '+' : ''}${pctDelta.toStringAsFixed(2)}%';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          flex: 6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                formatPriceUsd(market.currentPriceUsd),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TailPulseTheme.mono(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isPositive ? c.signalGreenTint : c.subtle,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      deltaStr,
                      maxLines: 1,
                      style: TailPulseTheme.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isPositive ? c.signalGreen : c.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${market.totalPoolSol.toStringAsFixed(0)} SOL',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TailPulseTheme.mono(fontSize: 10.5, color: c.textTertiary),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 4,
          child: SizedBox(
            height: 46,
            child: CustomPaint(
              painter: _MiniSparklinePainter(
                points: market.priceHistory.map((s) => s.priceUsd).toList(growable: false),
                entryPrice: market.startPriceUsd,
                lineColor: isPositive ? c.signalGreen : c.textPrimary,
                baselineColor: c.border,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 2. BATTLES BENTO: Giant % split + sleek rounded tug-of-war pill.
  Widget _buildBattleBento(BuildContext context, int upPct, int downPct) {
    final c = context.tp;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                '$upPct%',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TailPulseTheme.mono(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: c.signalGreen,
                  letterSpacing: -0.6,
                ),
              ),
            ),
            Text(
              'vs',
              style: TextStyle(fontSize: 11.5, color: c.textTertiary),
            ),
            Expanded(
              child: Text(
                '$downPct%',
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TailPulseTheme.mono(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                  letterSpacing: -0.6,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                Expanded(flex: upPct.clamp(8, 92), child: Container(color: c.signalGreen)),
                Container(width: 3, color: c.card),
                Expanded(flex: downPct.clamp(8, 92), child: Container(color: c.border)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 3. FLOW BENTO: Giant dominant % + real 15m buys/sells + rounded flow meter.
  Widget _buildFlowBento(BuildContext context) {
    final c = context.tp;
    final totalSwaps = market.buys15m + market.sells15m;
    final buyPct = totalSwaps > 0
        ? ((market.buys15m / totalSwaps) * 100).round().clamp(5, 95)
        : (market.upShare * 100).round().clamp(10, 90);
    final sellPct = 100 - buyPct;
    final detailText = totalSwaps > 0
        ? '${market.buys15m} buys · ${market.sells15m} sells'
        : 'Buy flow · $sellPct% sells';
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '$buyPct%',
              style: TailPulseTheme.mono(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: c.signalGreen,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                detailText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                Expanded(flex: buyPct, child: Container(color: c.signalGreen)),
                Container(width: 3, color: c.card),
                Expanded(flex: sellPct, child: Container(color: c.border)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 4. TARGETS BENTO: Giant current price + real target caption + smooth progress track.
  Widget _buildTargetBento(BuildContext context) {
    final c = context.tp;
    final targetVal = market.targetPriceUsd > 0
        ? market.targetPriceUsd
        : (market.currentPriceUsd * 1.04);
    final progress = (market.currentPriceUsd / targetVal).clamp(0.15, 0.99);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                formatPriceUsd(market.currentPriceUsd),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TailPulseTheme.mono(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                  letterSpacing: -0.6,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Goal ${formatPriceUsd(targetVal)}',
              maxLines: 1,
              style: TailPulseTheme.mono(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: c.signalGreen,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            minHeight: 6,
            value: progress,
            backgroundColor: c.subtle,
            valueColor: AlwaysStoppedAnimation<Color>(c.signalGreen),
          ),
        ),
      ],
    );
  }

  /// 5. LONG TAIL BENTO: Real CoinGecko trending rank + DEX liquidity metadata.
  Widget _buildSurvivalBento(BuildContext context) {
    final c = context.tp;
    final rankLabel = market.trendingRank > 0 ? '#${market.trendingRank}' : '#6';
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              rankLabel,
              style: TailPulseTheme.mono(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: c.signalGreen,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                'Top 12 Trending',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${market.dexName} · ${formatCompactUsd(market.liquidityUsd)} liq',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TailPulseTheme.mono(fontSize: 11, color: c.textTertiary),
        ),
      ],
    );
  }

  /// 6. VOLUME BENTO: Real CoinGecko 1h volume vs target milestone + smooth pill track.
  Widget _buildVolumeBento(BuildContext context) {
    final c = context.tp;
    final vol1h = market.volume1hUsd > 0 ? market.volume1hUsd : 4180000.0;
    final volTarget = market.volumeTargetUsd > 0 ? market.volumeTargetUsd : 5000000.0;
    final progress = (vol1h / volTarget).clamp(0.08, 0.99);
    final pct = (progress * 100).round();
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              formatCompactUsd(vol1h),
              style: TailPulseTheme.mono(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '/ ${formatCompactUsd(volTarget)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TailPulseTheme.mono(fontSize: 12, color: c.textTertiary),
              ),
            ),
            Text(
              '$pct%',
              style: TailPulseTheme.mono(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: c.signalGreen,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            minHeight: 6,
            value: progress,
            backgroundColor: c.subtle,
            valueColor: AlwaysStoppedAnimation<Color>(c.signalGreen),
          ),
        ),
      ],
    );
  }

  /// Apple-style rounded capsule segmented control at the bottom of every Bento tile.
  Widget _buildSegmentedPillControl(
    BuildContext context, {
    required String leftLabel,
    required String rightLabel,
  }) {
    final c = context.tp;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreenText = isDark ? Colors.black : Colors.white;
    final pickedDown = activeBet?.direction == PredictionDirection.down;
    final upLocked = market.isSideLocked(PredictionDirection.up);
    final downLocked = market.isSideLocked(PredictionDirection.down);

    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: upLocked ? c.subtle : c.signalGreen,
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: upLocked ? null : () => onQuickPick(PredictionDirection.up),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: upLocked
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_outline_rounded, size: 12, color: c.textTertiary),
                              const SizedBox(width: 4),
                              Text(
                                'Locked',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TailPulseTheme.mono(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.textTertiary,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            leftLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TailPulseTheme.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: onGreenText,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Material(
              color: downLocked
                  ? c.subtle
                  : (pickedDown ? c.textPrimary : c.card),
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: downLocked ? null : () => onQuickPick(PredictionDirection.down),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: downLocked
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_outline_rounded, size: 12, color: c.textTertiary),
                              const SizedBox(width: 4),
                              Text(
                                'Locked',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TailPulseTheme.mono(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.textTertiary,
                                ),
                              ),
                            ],
                          )
                        : Text(
                            rightLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TailPulseTheme.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: pickedDown ? c.card : c.textPrimary,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Crisp custom-painted mini sparkline for UP/DOWN Terminal Tickets.
class _MiniSparklinePainter extends CustomPainter {
  const _MiniSparklinePainter({
    required this.points,
    required this.entryPrice,
    required this.lineColor,
    required this.baselineColor,
  });

  final List<double> points;
  final double entryPrice;
  final Color lineColor;
  final Color baselineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;

    double minV = entryPrice;
    double maxV = entryPrice;
    for (final p in points) {
      if (p < minV) minV = p;
      if (p > maxV) maxV = p;
    }
    final range = (maxV - minV).abs() < 1e-12 ? 1.0 : (maxV - minV);
    const padY = 5.0;
    final usableH = (size.height - padY * 2).clamp(1.0, double.infinity);

    double yFor(double v) => padY + (1.0 - ((v - minV) / range)) * usableH;

    // Dashed entry baseline
    final baseY = yFor(entryPrice);
    final dashPaint = Paint()
      ..color = baselineColor
      ..strokeWidth = 1;
    const dashW = 4.0;
    const gapW = 3.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, baseY),
        Offset((x + dashW).clamp(0, size.width), baseY),
        dashPaint,
      );
      x += dashW + gapW;
    }

    // Price path
    final path = Path();
    final stepX = (size.width - 6) / (points.length - 1);
    Offset lastPt = Offset.zero;
    for (int i = 0; i < points.length; i++) {
      final pt = Offset(i * stepX, yFor(points[i]));
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
      lastPt = pt;
    }

    // Subtle gradient fill under line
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
      ..strokeWidth = 1.75
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // Live endpoint dot
    canvas.drawCircle(lastPt, 3.0, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _MiniSparklinePainter old) {
    return old.points != points ||
        old.entryPrice != entryPrice ||
        old.lineColor != lineColor;
  }
}

/// CoinGecko-style Top 100 Solana Memes Race Leaderboard for the Long Tail tab.
/// Supports separate 24h / 7d / 30d markets + Top 10 Defenders ("Stays Top 10?")
/// & #11–#100 Challengers ("Breaks into Top 10?").
class _LongTailTrendingLeaderboard extends StatefulWidget {
  const _LongTailTrendingLeaderboard({
    required this.markets,
    required this.store,
    required this.isDesktop,
    required this.onOpenMarket,
    required this.onQuickPick,
  });

  final List<MemecoinMarket> markets;
  final TailPulseStore store;
  final bool isDesktop;
  final ValueChanged<String> onOpenMarket;
  final void Function(MemecoinMarket market, PredictionDirection dir) onQuickPick;

  @override
  State<_LongTailTrendingLeaderboard> createState() =>
      _LongTailTrendingLeaderboardState();
}

class _LongTailTrendingLeaderboardState
    extends State<_LongTailTrendingLeaderboard> {
  MarketTimeframe _selectedTimeframe = MarketTimeframe.oneDay;
  String _groupFilter = 'All'; // 'All', 'Defenders', 'Challengers'
  String _rankSearch = '';
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreenText = isDark ? Colors.black : Colors.white;

    // Filter to the selected separate-market timeframe (fallback to all survival if none match).
    List<MemecoinMarket> tfMarkets = widget.markets
        .where((m) => m.timeframe == _selectedTimeframe)
        .toList();
    if (tfMarkets.isEmpty) {
      tfMarkets = List<MemecoinMarket>.from(widget.markets);
    }

    // Apply Defenders (#1-10) / Challengers (#11-100) + inline rank/ticker search.
    final q = _rankSearch.trim().toLowerCase().replaceAll('#', '');
    final visible = tfMarkets.where((m) {
      final rank = m.trendingRank > 0 ? m.trendingRank : 999;
      if (_groupFilter == 'Defenders' && rank > 10) return false;
      if (_groupFilter == 'Challengers' && rank <= 10) return false;
      if (q.isNotEmpty) {
        final matchRank = rank.toString() == q;
        final matchSym = m.symbol.toLowerCase().contains(q) ||
            m.name.toLowerCase().contains(q);
        return matchRank || matchSym;
      }
      return true;
    }).toList();

    final displayList = (_showAll || q.isNotEmpty || visible.length <= 25)
        ? visible
        : visible.take(25).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Header + Separate-Market Timeframe Switcher (24h | 7d | 30d)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(
            spacing: 14,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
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
                        'Solana Top 10 Race · #1–#100',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Defenders (#1–#10) stay Top 10 · Challengers (#11–#100) break into Top 10',
                    style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                  ),
                ],
              ),
              // Separate-Market Timeframe Switcher
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _tfPill(context, MarketTimeframe.oneDay, '1 Day (24h)'),
                    _tfPill(context, MarketTimeframe.oneWeek, '1 Week (7d)'),
                    _tfPill(context, MarketTimeframe.oneMonth, '1 Month (30d)'),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 2. Group Filter Pills (All | Top 10 Defenders | Challengers #11-100) + Quick Rank/Coin Search
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _groupChip(context, 'All', 'All (#1–#${tfMarkets.length})'),
                  _groupChip(context, 'Defenders', 'Top 10 Defenders'),
                  _groupChip(context, 'Challengers', 'Challengers (#11–#100)'),
                ],
              ),
              SizedBox(
                width: widget.isDesktop ? 260 : double.infinity,
                height: 36,
                child: TextField(
                  onChanged: (v) => setState(() => _rankSearch = v),
                  style: TextStyle(fontSize: 12.5, color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Jump to rank (#85) or coin...',
                    hintStyle: TextStyle(fontSize: 12, color: c.textTertiary),
                    prefixIcon: Icon(Icons.search, size: 16, color: c.textTertiary),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                    filled: true,
                    fillColor: c.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: c.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: c.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: c.signalGreen),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 3. CoinGecko-style Ranked Leaderboard Table (#1–#100)
        Container(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: c.border.withValues(alpha: 0.85)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.isDesktop)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    color: c.subtle.withValues(alpha: 0.55),
                    border: Border(bottom: BorderSide(color: c.border)),
                  ),
                  child: Row(
                    children: [
                      SizedBox(width: 52, child: Text('#', style: _colStyle(c))),
                      Expanded(flex: 3, child: Text('COIN', style: _colStyle(c))),
                      Expanded(
                        flex: 2,
                        child: Text('PRICE', textAlign: TextAlign.right, style: _colStyle(c)),
                      ),
                      Expanded(
                        child: Text('24H %', textAlign: TextAlign.right, style: _colStyle(c)),
                      ),
                      Expanded(
                        child: Text('LIQUIDITY', textAlign: TextAlign.right, style: _colStyle(c)),
                      ),
                      Expanded(
                        child: Text('CLOSES', textAlign: TextAlign.right, style: _colStyle(c)),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 196,
                        child: Text(
                          'TOP 10 (${_selectedTimeframe.label.toUpperCase()})',
                          textAlign: TextAlign.right,
                          style: _colStyle(c),
                        ),
                      ),
                    ],
                  ),
                ),
              if (displayList.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Center(
                    child: Text(
                      'No Solana memecoins match "$_rankSearch".',
                      style: TextStyle(fontSize: 13, color: c.textSecondary),
                    ),
                  ),
                )
              else
                for (int i = 0; i < displayList.length; i++) ...[
                  if (i > 0 &&
                      displayList[i - 1].trendingRank <= 10 &&
                      displayList[i].trendingRank > 10)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                      color: c.subtle.withValues(alpha: 0.7),
                      child: Row(
                        children: [
                          Text(
                            'CHALLENGERS · #11–#100 (BREAKS INTO TOP 10)',
                            style: TailPulseTheme.mono(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: c.signalGreen,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  _buildTrendingRow(
                    context,
                    rank: displayList[i].trendingRank > 0
                        ? displayList[i].trendingRank
                        : i + 1,
                    market: displayList[i],
                    onGreenText: onGreenText,
                  ),
                  if (i < displayList.length - 1)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: c.border.withValues(alpha: 0.6),
                    ),
                ],
            ],
          ),
        ),

        if (!_showAll && visible.length > 25 && q.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Center(
              child: OutlinedButton(
                onPressed: () => setState(() => _showAll = true),
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.textPrimary,
                  side: BorderSide(color: c.border),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  'Show all ${visible.length} ranked tokens (#1–#${visible.length})',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _tfPill(BuildContext context, MarketTimeframe tf, String label) {
    final c = context.tp;
    final selected = _selectedTimeframe == tf;
    return GestureDetector(
      onTap: () => setState(() {
        _selectedTimeframe = tf;
        _showAll = false;
      }),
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

  Widget _groupChip(BuildContext context, String value, String label) {
    final c = context.tp;
    final selected = _groupFilter == value;
    return InkWell(
      onTap: () => setState(() {
        _groupFilter = value;
        _showAll = false;
      }),
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c.signalGreenTint : c.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? c.signalGreen.withValues(alpha: 0.6) : c.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? c.signalGreen : c.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildTrendingRow(
    BuildContext context, {
    required int rank,
    required MemecoinMarket market,
    required Color onGreenText,
  }) {
    final c = context.tp;
    final activeBet = widget.store.activeBetForMarket(market.id);
    final upPct = (market.upShare * 100).round();
    final downPct = 100 - upPct;
    final yesMult = market.multiplierFor(PredictionDirection.up);
    final positive24h = market.change24hPct >= 0;
    final changeStr =
        '${positive24h ? '+' : ''}${market.change24hPct.toStringAsFixed(1)}%';
    final isTop10 = rank <= 10;
    final roleHint = isTop10
        ? 'Stays Top 10'
        : 'Breaks Top 10 · ${yesMult.toStringAsFixed(1)}x';

    return InkWell(
      onTap: () => widget.onOpenMarket(market.id),
      child: Container(
        color: activeBet != null ? c.signalGreenTint.withValues(alpha: 0.25) : null,
        padding: EdgeInsets.symmetric(
          horizontal: widget.isDesktop ? 18 : 14,
          vertical: 12,
        ),
        child: widget.isDesktop
            ? Row(
                children: [
                  SizedBox(
                    width: 52,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isTop10 ? c.signalGreen : c.subtle,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '#$rank',
                          style: TailPulseTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isTop10 ? onGreenText : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Row(
                      children: [
                        TokenAvatar(
                          symbol: market.symbol,
                          imageUrl: market.imageUrl,
                          size: 32,
                          circular: true,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                market.symbol,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary,
                                ),
                              ),
                              Text(
                                '${market.name} · $roleHint',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: c.textTertiary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      formatPriceUsd(market.currentPriceUsd),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TailPulseTheme.mono(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      changeStr,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      style: TailPulseTheme.mono(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: positive24h ? c.signalGreen : c.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      formatCompactUsd(market.liquidityUsd),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      style: TailPulseTheme.mono(
                        fontSize: 12.5,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      formatCountdown(market.secondsRemaining),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      style: TailPulseTheme.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 196,
                    child: _buildRowVoteCapsule(
                      context,
                      market: market,
                      upPct: upPct,
                      downPct: downPct,
                      onGreenText: onGreenText,
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(
                      '#$rank',
                      style: TailPulseTheme.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isTop10 ? c.signalGreen : c.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  TokenAvatar(
                    symbol: market.symbol,
                    imageUrl: market.imageUrl,
                    size: 30,
                    circular: true,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          market.symbol,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        Text(
                          '${formatPriceUsd(market.currentPriceUsd)} · $roleHint',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(
                            fontSize: 10.5,
                            color: positive24h ? c.signalGreen : c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 138,
                    child: _buildRowVoteCapsule(
                      context,
                      market: market,
                      upPct: upPct,
                      downPct: downPct,
                      onGreenText: onGreenText,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildRowVoteCapsule(
    BuildContext context, {
    required MemecoinMarket market,
    required int upPct,
    required int downPct,
    required Color onGreenText,
  }) {
    final c = context.tp;
    final upLocked = market.isSideLocked(PredictionDirection.up);
    final downLocked = market.isSideLocked(PredictionDirection.down);
    final yesMult = market.multiplierFor(PredictionDirection.up);
    final noMult = market.multiplierFor(PredictionDirection.down);

    return Container(
      height: 34,
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: upLocked ? c.subtle : c.signalGreen,
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: upLocked ? null : () => widget.onQuickPick(market, PredictionDirection.up),
                child: Center(
                  child: upLocked
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock_outline_rounded, size: 11, color: c.textTertiary),
                            const SizedBox(width: 3),
                            Text(
                              'Locked',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TailPulseTheme.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: c.textTertiary,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          'Yes ${yesMult.toStringAsFixed(2)}x',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: onGreenText,
                          ),
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 3),
          Expanded(
            child: Material(
              color: downLocked ? c.subtle : c.card,
              borderRadius: BorderRadius.circular(999),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: downLocked ? null : () => widget.onQuickPick(market, PredictionDirection.down),
                child: Center(
                  child: downLocked
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.lock_outline_rounded, size: 11, color: c.textTertiary),
                            const SizedBox(width: 3),
                            Text(
                              'Locked',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TailPulseTheme.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: c.textTertiary,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          'No ${noMult.toStringAsFixed(2)}x',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _colStyle(TailPulseColors c) {
    return TailPulseTheme.mono(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      color: c.textTertiary,
      letterSpacing: 0.5,
    );
  }
}
