import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import 'combo_slip_sheet.dart';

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
  });

  final TailPulseStore store;
  final List<MemecoinMarket> featuredMarkets;
  final List<FeaturedComboPreset> featuredCombos;
  final bool isDesktop;
  final Widget Function(MemecoinMarket market) singleCardBuilder;
  final VoidCallback onOpenComboTab;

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

  double get _viewportFraction => widget.isDesktop ? 0.56 : 0.90;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: _viewportFraction);
    _autoTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_pageController.hasClients) return;
      final len = _buildSlides().length;
      if (len > 1) {
        final next = (_index + 1) % len;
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

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final slides = _buildSlides();
    if (slides.isEmpty) return const SizedBox.shrink();
    final activeIdx = _index % slides.length;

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
        // Clean centered pill-dot indicator (matching reference layout)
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
