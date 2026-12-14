import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import 'combo_slip_sheet.dart';
import 'house_vault_sheet.dart';
import 'shared_components.dart';

class FeaturedComboPreset {
  const FeaturedComboPreset({
    required this.title,
    required this.subtitle,
    required this.tag,
    required this.legs,
  });

  final String title;
  final String subtitle;
  final String tag;
  final List<ComboSlipLeg> legs;

  double get totalOdds {
    double prod = 1.0;
    for (final l in legs) {
      prod *= l.lockedOdds;
    }
    return prod > 50.0 ? 50.0 : prod;
  }
}

/// Builds 3 live, strategically curated Featured Combos from currently open Solana markets.
List<FeaturedComboPreset> buildFeaturedCombos(List<MemecoinMarket> markets) {
  final open = markets.where((m) => m.secondsRemaining > 15).toList();
  if (open.length < 2) return const [];

  ComboSlipLeg legOf(MemecoinMarket m, PredictionDirection dir) {
    return ComboSlipLeg(
      marketId: m.id,
      symbol: m.symbol,
      title: m.displayTitle,
      timeframeLabel: m.timeframe.label,
      direction: dir,
      sideLabel: dir == PredictionDirection.up ? m.sideALabel : m.sideBLabel,
      lockedOdds: m.multiplierFor(dir),
    );
  }

  final upDowns = open.where((m) => m.kind == MarketKind.upDown).toList();
  final battles = open.where((m) => m.kind == MarketKind.battle).toList();
  final flows = open.where((m) => m.kind == MarketKind.buySell).toList();
  final targets = open.where((m) => m.kind == MarketKind.target).toList();
  final survivals = open.where((m) => m.kind == MarketKind.survival).toList();
  final volumes = open.where((m) => m.kind == MarketKind.volume).toList();

  final presets = <FeaturedComboPreset>[];

  // 1. Solana Meme Momentum Double (2-leg)
  final legs1 = <ComboSlipLeg>[];
  if (upDowns.isNotEmpty) legs1.add(legOf(upDowns[0], PredictionDirection.up));
  if (upDowns.length > 1) {
    legs1.add(legOf(upDowns[1], PredictionDirection.up));
  } else if (battles.isNotEmpty) {
    legs1.add(legOf(battles[0], PredictionDirection.up));
  }
  if (legs1.length >= 2) {
    presets.add(
      FeaturedComboPreset(
        title: 'Solana Meme Double',
        subtitle: '2-Leg Fixed-Odds Accumulator · Settled by CoinGecko TWAP',
        tag: 'HOT COMBO',
        legs: legs1,
      ),
    );
  }

  // 2. Pro Alpha Trio (3-leg mixing Battle + Flow + Volume/UpDown)
  final legs2 = <ComboSlipLeg>[];
  final used2 = <String>{};
  void tryAdd(List<MemecoinMarket> pool, PredictionDirection dir) {
    for (final m in pool) {
      if (!m.isSideLocked(dir) && used2.add(m.id)) {
        legs2.add(legOf(m, dir));
        return;
      }
    }
  }

  tryAdd(battles, PredictionDirection.up);
  tryAdd(flows, PredictionDirection.up);
  tryAdd(volumes.isNotEmpty ? volumes : upDowns, PredictionDirection.up);
  if (legs2.length >= 2) {
    presets.add(
      FeaturedComboPreset(
        title: 'Solana Alpha Trio',
        subtitle: '3-Leg Cross-Market Parlay · Locked House Vault Odds',
        tag: 'HIGH ODDS',
        legs: legs2,
      ),
    );
  }

  // 3. Top 10 Moonshot (Target + Top 10 Race Underdog)
  final legs3 = <ComboSlipLeg>[];
  final used3 = <String>{};
  void tryAdd3(List<MemecoinMarket> pool, PredictionDirection dir) {
    for (final m in pool) {
      if (!m.isSideLocked(dir) && used3.add(m.id)) {
        legs3.add(legOf(m, dir));
        return;
      }
    }
  }

  tryAdd3(targets, PredictionDirection.up);
  tryAdd3(survivals, PredictionDirection.up);
  if (legs3.length < 2) tryAdd3(open, PredictionDirection.down);
  if (legs3.length >= 2) {
    presets.add(
      FeaturedComboPreset(
        title: 'Top 10 Moonshot',
        subtitle: 'High-Multiplier Breakout & Top 10 Race Combo',
        tag: 'MOONSHOT',
        legs: legs3,
      ),
    );
  }

  return presets;
}

/// Auto-advancing Hero Carousel Slideshow combining Featured Combos AND Top Live Singles.
class HomeCombinedHeroCarousel extends StatefulWidget {
  const HomeCombinedHeroCarousel({
    super.key,
    required this.store,
    required this.featuredMarkets,
    required this.featuredCombos,
    required this.isDesktop,
    required this.singleCardBuilder,
    required this.onOpenComboTab,
    required this.onOpenMarket,
    this.onOpenSinglesTab,
  });

  final TailPulseStore store;
  final List<MemecoinMarket> featuredMarkets;
  final List<FeaturedComboPreset> featuredCombos;
  final bool isDesktop;
  final Widget Function(MemecoinMarket market) singleCardBuilder;
  final VoidCallback onOpenComboTab;
  final ValueChanged<String> onOpenMarket;
  final VoidCallback? onOpenSinglesTab;

  @override
  State<HomeCombinedHeroCarousel> createState() => _HomeCombinedHeroCarouselState();
}

class _HomeCombinedHeroCarouselState extends State<HomeCombinedHeroCarousel> {
  late PageController _pageController;
  int _index = 0;
  Timer? _autoTimer;

  List<Object> _buildSlides() {
    // Interleave Top Live Singles and Featured Combos for a rich swipeable carousel.
    final slides = <Object>[];
    final maxLen = widget.featuredMarkets.length > widget.featuredCombos.length
        ? widget.featuredMarkets.length
        : widget.featuredCombos.length;
    for (int i = 0; i < maxLen; i++) {
      if (i < widget.featuredMarkets.length) slides.add(widget.featuredMarkets[i]);
      if (i < widget.featuredCombos.length) slides.add(widget.featuredCombos[i]);
    }
    return slides.take(6).toList();
  }

  double get _viewportFraction => 0.90;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: _viewportFraction);
    _autoTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted) return;
      final len = _buildSlides().length;
      if (len <= 1) return;
      final next = (_index + 1) % len;
      if (widget.isDesktop) {
        setState(() => _index = next);
      } else if (_pageController.hasClients) {
        _pageController.animateToPage(
          next,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void didUpdateWidget(covariant HomeCombinedHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isDesktop != widget.isDesktop) {
      _pageController.dispose();
      _pageController = PageController(
        initialPage: _index,
        viewportFraction: _viewportFraction,
      );
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  String _slideTitle(Object slide) {
    if (slide is FeaturedComboPreset) return slide.title;
    final m = slide as MemecoinMarket;
    return m.kind == MarketKind.upDown ? '${m.symbol} ${m.timeframe.label}' : m.displayTitle;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final slides = _buildSlides();
    if (slides.isEmpty) return const SizedBox.shrink();
    final activeIdx = _index % slides.length;

    if (widget.isDesktop) {
      return _buildDesktopSplitHero(context, c, slides, activeIdx);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 218,
          child: PageView.builder(
            controller: _pageController,
            padEnds: false,
            itemCount: slides.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) {
              final slide = slides[i];
              return Padding(
                padding: EdgeInsets.only(right: i == slides.length - 1 ? 0 : 12),
                child: slide is FeaturedComboPreset
                    ? _buildComboHeroSlide(context, c, slide)
                    : widget.singleCardBuilder(slide as MemecoinMarket),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        // Clean centered pill-dot indicator (mobile)
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(slides.length, (i) {
              final active = i == activeIdx;
              return GestureDetector(
                onTap: () {
                  if (_pageController.hasClients) {
                    _pageController.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: active ? 22 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: active ? c.textPrimary : c.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  /// Polymarket-inspired 2-column Desktop Hero:
  /// Left (~68%): Featured Market/Combo Spotlight card with live chart + < Prev • • • Next > pager.
  /// Right (~32%): House Vault banner + Build a Combo banner + Hot Solana Markets top-5 + Explore all.
  Widget _buildDesktopSplitHero(
    BuildContext context,
    TailPulseColors c,
    List<Object> slides,
    int activeIdx,
  ) {
    final prevIdx = (activeIdx - 1 + slides.length) % slides.length;
    final nextIdx = (activeIdx + 1) % slides.length;
    final activeSlide = slides[activeIdx];

    // Deduplicated top-5 live Solana memecoins by 24h volume for the "Hot markets" sidebar.
    final seenSymbols = <String>{};
    final hotMarkets = <MemecoinMarket>[];
    final sortedByVol = List<MemecoinMarket>.from(widget.store.markets)
      ..sort((a, b) => b.volume24hUsd.compareTo(a.volume24hUsd));
    for (final m in sortedByVol) {
      if (m.kind == MarketKind.upDown || m.kind == MarketKind.battle || m.kind == MarketKind.target) {
        if (seenSymbols.add(m.symbol.toUpperCase())) {
          hotMarkets.add(m);
          if (hotMarkets.length >= 5) break;
        }
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // LEFT COLUMN (~68%): Spotlight Card + Pager
        Expanded(
          flex: 7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 348,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: KeyedSubtree(
                    key: ValueKey('desktop-hero-$activeIdx'),
                    child: activeSlide is FeaturedComboPreset
                        ? _buildDesktopComboSpotlight(context, c, activeSlide)
                        : _buildDesktopMarketSpotlight(
                            context,
                            c,
                            activeSlide as MemecoinMarket,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        onTap: () => setState(() => _index = prevIdx),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.chevron_left_rounded, size: 17, color: c.textTertiary),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  _slideTitle(slides[prevIdx]),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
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
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(slides.length, (i) {
                      final active = i == activeIdx;
                      return GestureDetector(
                        onTap: () => setState(() => _index = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: active ? 22 : 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: active ? c.textPrimary : c.border,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      );
                    }),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: InkWell(
                        onTap: () => setState(() => _index = nextIdx),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _slideTitle(slides[nextIdx]),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: c.textSecondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(Icons.chevron_right_rounded, size: 17, color: c.textTertiary),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 18),
        // RIGHT COLUMN (~32%): House Vault + Build a Combo + Hot Markets + Explore All
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. House Vault Banner
              Material(
                color: c.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: c.border.withValues(alpha: 0.9)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => showHouseVaultSheet(context, store: widget.store),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'House Vault (LP)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Back the vault · Earn onchain SOL yield',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.arrow_forward_ios_rounded, size: 13, color: c.textTertiary),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // 2. Build a Combo Banner
              Material(
                color: c.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: c.signalGreen.withValues(alpha: 0.45)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.onOpenComboTab,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(LucideIcons.layers, size: 14, color: c.signalGreen),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Build a combo',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: c.textPrimary,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Combine 2–6 picks for up to 50x payout',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.arrow_forward_ios_rounded, size: 13, color: c.signalGreen),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // 3. Hot Markets Header + 1-5 Live Ranked List
              InkWell(
                onTap: widget.onOpenSinglesTab,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Hot markets',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(Icons.chevron_right_rounded, size: 16, color: c.textTertiary),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              for (int i = 0; i < hotMarkets.length; i++)
                InkWell(
                  onTap: () => widget.onOpenMarket(hotMarkets[i].id),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6.5, horizontal: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 18,
                          child: Text(
                            '${i + 1}',
                            style: TailPulseTheme.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.textTertiary,
                            ),
                          ),
                        ),
                        TokenAvatar(
                          symbol: hotMarkets[i].symbol,
                          imageUrl: hotMarkets[i].imageUrl,
                          size: 18,
                          circular: true,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hotMarkets[i].symbol,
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
                          '${formatCompactUsd(hotMarkets[i].volume24hUsd)} vol',
                          style: TailPulseTheme.mono(
                            fontSize: 11.5,
                            color: c.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right_rounded, size: 14, color: c.textTertiary),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              // 4. Explore all button
              SizedBox(
                height: 38,
                child: OutlinedButton(
                  onPressed: widget.onOpenSinglesTab,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.textPrimary,
                    side: BorderSide(color: c.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  child: const Text(
                    'Explore all',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopMarketSpotlight(
    BuildContext context,
    TailPulseColors c,
    MemecoinMarket m,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreen = isDark ? Colors.black : Colors.white;
    final upPct = (m.upShare * 100).round();
    final downPct = 100 - upPct;
    final upMult = m.multiplierFor(PredictionDirection.up);
    final downMult = m.multiplierFor(PredictionDirection.down);
    final upLocked = m.isSideLocked(PredictionDirection.up);
    final downLocked = m.isSideLocked(PredictionDirection.down);
    final deltaPos = m.deltaPct >= 0;

    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.border.withValues(alpha: 0.9)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onOpenMarket(m.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top header row
              Row(
                children: [
                  TokenAvatar(
                    symbol: m.symbol,
                    imageUrl: m.imageUrl,
                    size: 40,
                    circular: false,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${m.kind.categoryLabel} · ${m.timeframe.label} · ${m.dexName} · Round #${m.roundId}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: c.subtle,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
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
                        const SizedBox(width: 6),
                        Text(
                          formatCountdown(m.secondsRemaining),
                          style: TailPulseTheme.mono(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // Middle split: Outcomes & Price on Left, Live Chart on Right
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Outcomes column
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                formatPriceUsd(m.currentPriceUsd),
                                style: TailPulseTheme.mono(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: c.textPrimary,
                                  letterSpacing: -0.6,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${deltaPos ? '+' : ''}${m.deltaPct.toStringAsFixed(2)}%',
                                style: TailPulseTheme.mono(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: deltaPos ? c.signalGreen : c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Outcome Row A
                          _desktopOutcomeRow(
                            c: c,
                            label: m.sideALabel,
                            pct: upPct,
                            odds: upMult,
                            isPrimary: true,
                            locked: upLocked,
                          ),
                          const SizedBox(height: 10),
                          // Outcome Row B
                          _desktopOutcomeRow(
                            c: c,
                            label: m.sideBLabel,
                            pct: downPct,
                            odds: downMult,
                            isPrimary: false,
                            locked: downLocked,
                          ),
                          const Spacer(),
                          Text(
                            'Entry ${formatPriceUsd(m.startPriceUsd)} · Settled by ${m.settlementSource}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: c.textTertiary, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 22),
                    // Live Price Chart column
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              _legendDot(c.signalGreen, '${m.sideALabel} $upPct%'),
                              const SizedBox(width: 14),
                              _legendDot(c.textTertiary, '${m.sideBLabel} $downPct%'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: CustomPaint(
                              painter: _HeroSpotlightChartPainter(
                                points: m.priceHistory.map((p) => p.priceUsd).toList(),
                                entryPrice: m.startPriceUsd,
                                lineColor: deltaPos ? c.signalGreen : c.textPrimary,
                                gridColor: c.border.withValues(alpha: 0.45),
                                labelColor: c.textTertiary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Bottom metadata & CTA bar
              Row(
                children: [
                  Text(
                    '${formatCompactUsd(m.volume24hUsd)} Vol · ${formatCompactUsd(m.liquidityUsd)} Liq',
                    style: TailPulseTheme.mono(fontSize: 11.5, color: c.textTertiary),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => widget.onOpenMarket(m.id),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.signalGreen,
                      foregroundColor: onGreen,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: Text(
                      'Trade ${m.symbol} →',
                      style: TailPulseTheme.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: onGreen,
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
  }

  Widget _buildDesktopComboSpotlight(
    BuildContext context,
    TailPulseColors c,
    FeaturedComboPreset preset,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreen = isDark ? Colors.black : Colors.white;

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border.withValues(alpha: 0.9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: Icon(LucideIcons.layers, size: 18, color: c.textPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      preset.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.border),
                ),
                child: Text(
                  '${preset.legs.length}-LEG COMBO',
                  style: TailPulseTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.signalGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'COMBINED MULTIPLIER',
                        style: TailPulseTheme.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: c.textTertiary,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${preset.totalOdds.toStringAsFixed(2)}x',
                        style: TailPulseTheme.mono(
                          fontSize: 42,
                          fontWeight: FontWeight.w800,
                          color: c.signalGreen,
                          letterSpacing: -1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '0.5 SOL stake wins ${(0.5 * preset.totalOdds).toStringAsFixed(2)} SOL · Paid automatically by the House Vault.',
                        style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 22),
                Expanded(
                  flex: 6,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: preset.legs.map((leg) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: c.subtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.border.withValues(alpha: 0.7)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${leg.symbol} · ${leg.sideLabel}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${leg.title} (${leg.timeframeLabel})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, color: c.textTertiary),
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
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'All legs settled by CoinGecko Onchain TWAP',
                style: TailPulseTheme.mono(fontSize: 11.5, color: c.textTertiary),
              ),
              const Spacer(),
              OutlinedButton(
                onPressed: widget.onOpenComboTab,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.textPrimary,
                  side: BorderSide(color: c.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                child: const Text('Customize', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  widget.store.loadPresetCombo(preset.legs);
                  showComboSlipSheet(context, store: widget.store);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: c.signalGreen,
                  foregroundColor: onGreen,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                child: Text(
                  'Load ${preset.totalOdds.toStringAsFixed(2)}x Slip →',
                  style: TailPulseTheme.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: onGreen,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _desktopOutcomeRow({
    required TailPulseColors c,
    required String label,
    required int pct,
    required double odds,
    required bool isPrimary,
    required bool locked,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.subtle,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: locked
              ? c.border.withValues(alpha: 0.6)
              : (isPrimary ? c.signalGreen.withValues(alpha: 0.45) : c.border),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: locked ? c.textTertiary : c.textPrimary,
              ),
            ),
          ),
          if (locked)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline_rounded, size: 13, color: c.textTertiary),
                const SizedBox(width: 4),
                Text(
                  'Locked',
                  style: TailPulseTheme.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.textTertiary,
                  ),
                ),
              ],
            )
          else ...[
            Text(
              '$pct%',
              style: TailPulseTheme.mono(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: c.textTertiary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${odds.toStringAsFixed(2)}x',
              style: TailPulseTheme.mono(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: isPrimary ? c.signalGreen : c.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TailPulseTheme.mono(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  /// Combo card matching tickr.'s exact Option 2 Modular Bento card format:
  /// 20px squircle, top identity row + pill, giant focal combined-odds metric,
  /// and rounded capsule segmented control with solid Signal Green primary pill.
  Widget _buildComboHeroSlide(
    BuildContext context,
    TailPulseColors c,
    FeaturedComboPreset preset,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreen = isDark ? Colors.black : Colors.white;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border.withValues(alpha: 0.9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Identity Row (matching our market cards)
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.subtle,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.border),
                ),
                child: Icon(LucideIcons.layers, size: 15, color: c.textPrimary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      'Combo · ${preset.legs.length} Legs',
                      style: TextStyle(fontSize: 11.5, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.border),
                ),
                child: Row(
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
                    const SizedBox(width: 5),
                    Text(
                      preset.tag,
                      style: TailPulseTheme.mono(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Middle Focal Metric + Leg Summary
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${preset.totalOdds.toStringAsFixed(2)}x',
                      style: TailPulseTheme.mono(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: c.signalGreen,
                        letterSpacing: -0.8,
                      ),
                    ),
                    Text(
                      'Locked combo odds',
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: preset.legs.take(3).map((leg) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1.5),
                        child: Text(
                          '${leg.symbol} ${leg.sideLabel} · ${leg.lockedOdds.toStringAsFixed(2)}x',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: c.textSecondary,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // Bottom Rounded Capsule Segmented Control (identical to our Option 2 cards)
          Container(
            height: 40,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: c.subtle,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: c.border.withValues(alpha: 0.75)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () {
                      widget.store.loadPresetCombo(preset.legs);
                      showComboSlipSheet(context, store: widget.store);
                    },
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.signalGreen,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Load Slip · ${preset.totalOdds.toStringAsFixed(2)}x',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TailPulseTheme.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: onGreen,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: InkWell(
                    onTap: widget.onOpenComboTab,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Customize',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact horizontal strip of curated Featured Combos displayed on the Homepage.
class FeaturedCombosStrip extends StatelessWidget {
  const FeaturedCombosStrip({
    super.key,
    required this.store,
    required this.presets,
    required this.onOpenComboTab,
  });

  final TailPulseStore store;
  final List<FeaturedComboPreset> presets;
  final VoidCallback onOpenComboTab;

  @override
  Widget build(BuildContext context) {
    if (presets.isEmpty) return const SizedBox.shrink();
    final c = context.tp;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Hot Combos',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
                letterSpacing: -0.3,
              ),
            ),
            InkWell(
              onTap: onOpenComboTab,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Build Combo',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: c.signalGreen,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(LucideIcons.arrowRight, size: 13, color: c.signalGreen),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 126,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: presets.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final p = presets[i];
              return InkWell(
                onTap: () {
                  store.loadPresetCombo(p.legs);
                  showComboSlipSheet(context, store: store);
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: 264,
                  padding: const EdgeInsets.all(14),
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
                          Expanded(
                            child: Text(
                              p.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.signalGreenTint,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${p.totalOdds.toStringAsFixed(2)}x',
                              style: TailPulseTheme.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: c.signalGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: Text(
                          p.legs
                              .map((l) => '${l.symbol} ${l.sideLabel} (${l.lockedOdds.toStringAsFixed(2)}x)')
                              .join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${p.legs.length} legs · Locked odds',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TailPulseTheme.mono(fontSize: 10.5, color: c.textTertiary),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Load Slip →',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: c.signalGreen,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _HeroSpotlightChartPainter extends CustomPainter {
  _HeroSpotlightChartPainter({
    required this.points,
    required this.entryPrice,
    required this.lineColor,
    required this.gridColor,
    required this.labelColor,
  });

  final List<double> points;
  final double entryPrice;
  final Color lineColor;
  final Color gridColor;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final data = points.length >= 2
        ? points
        : [entryPrice > 0 ? entryPrice : 1.0, entryPrice > 0 ? entryPrice : 1.0];

    double minVal = entryPrice > 0 ? entryPrice : data.first;
    double maxVal = minVal;
    for (final v in data) {
      if (v < minVal) minVal = v;
      if (v > maxVal) maxVal = v;
    }
    final range = (maxVal - minVal).abs();
    final pad = range == 0 ? math.max(minVal * 0.01, 1e-8) : range * 0.16;
    final lo = minVal - pad;
    final hi = maxVal + pad;

    const topPad = 8.0;
    const bottomPad = 10.0;
    final plotH = math.max(1.0, size.height - topPad - bottomPad);
    final plotW = size.width - 10.0;

    double yOf(double val) {
      final norm = ((val - lo) / (hi - lo)).clamp(0.0, 1.0);
      return topPad + (1.0 - norm) * plotH;
    }

    // Horizontal dotted reference grid lines (3 levels)
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (int i = 0; i < 3; i++) {
      final y = topPad + (plotH * i / 2);
      canvas.drawLine(Offset(0, y), Offset(plotW, y), gridPaint);
    }

    // Dashed entry baseline
    if (entryPrice > 0) {
      final ey = yOf(entryPrice);
      final dashPaint = Paint()
        ..color = labelColor.withValues(alpha: 0.45)
        ..strokeWidth = 1;
      for (double x = 0; x < plotW; x += 8) {
        canvas.drawLine(
          Offset(x, ey),
          Offset(math.min(x + 4, plotW), ey),
          dashPaint,
        );
      }
    }

    // Build line & fill paths
    final path = Path();
    final fillPath = Path();
    Offset lastPt = Offset(0, yOf(data.first));
    for (int i = 0; i < data.length; i++) {
      final x = (i / (data.length - 1)) * plotW;
      final y = yOf(data[i]);
      final pt = Offset(x, y);
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, topPad + plotH);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
      lastPt = pt;
    }
    fillPath.lineTo(lastPt.dx, topPad + plotH);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.20),
          lineColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, topPad, plotW, plotH));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, strokePaint);

    // Live pulsing halo + solid tip dot
    canvas.drawCircle(
      lastPt,
      7.5,
      Paint()..color = lineColor.withValues(alpha: 0.22),
    );
    canvas.drawCircle(lastPt, 3.6, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _HeroSpotlightChartPainter old) {
    return old.points != points ||
        old.entryPrice != entryPrice ||
        old.lineColor != lineColor;
  }
}
