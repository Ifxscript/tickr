import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/copy_predictor_modal.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/shared_components.dart';
import 'trader_profile_screen.dart';

enum _LeaderboardSort { netSol, winRate, copiers }

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({
    super.key,
    required this.store,
    this.onOpenTrader,
  });

  final TailPulseStore store;
  final ValueChanged<LeaderboardEntry>? onOpenTrader;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  _LeaderboardSort _sort = _LeaderboardSort.netSol;

  void _openTrader(LeaderboardEntry entry) {
    if (entry.isCurrentUser) return;
    if (widget.onOpenTrader != null) {
      widget.onOpenTrader!(entry);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TraderProfileScreen(
            store: widget.store,
            predictor: entry,
          ),
        ),
      );
    }
  }

  Future<void> _handleCopyTap(LeaderboardEntry entry) async {
    if (!widget.store.isSignedIn) {
      final signedIn = await showSignInModal(
        context,
        store: widget.store,
        actionContext: 'Sign in to copy ${entry.handle}',
      );
      if (!signedIn || !mounted) return;
    }
    if (!mounted) return;
    await showCopyPredictorModal(
      context,
      store: widget.store,
      predictor: entry,
    );
  }

  List<double> _sparklineFor(LeaderboardEntry e) {
    final rng = Random(e.handle.hashCode);
    final pts = <double>[0.0];
    double acc = 0;
    const steps = 9;
    final avgStep = e.netProfitSol / steps;
    for (int i = 1; i <= steps; i++) {
      if (i == steps) {
        acc = e.netProfitSol;
      } else {
        acc += avgStep + (rng.nextDouble() - 0.38) * avgStep.abs() * 1.25;
      }
      pts.add(acc);
    }
    return pts;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreenText = isDark ? Colors.black : Colors.white;

    final entries = List<LeaderboardEntry>.from(widget.store.leaderboard);
    switch (_sort) {
      case _LeaderboardSort.netSol:
        entries.sort((a, b) => b.netProfitSol.compareTo(a.netProfitSol));
        break;
      case _LeaderboardSort.winRate:
        entries.sort((a, b) => b.winRatePct.compareTo(a.winRatePct));
        break;
      case _LeaderboardSort.copiers:
        entries.sort((a, b) => b.copierCount.compareTo(a.copierCount));
        break;
    }

    final podium = entries.take(3).toList();
    final rest = entries.skip(3).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        final horizontalPad = isDesktop ? 24.0 : 14.0;

        return CustomScrollView(
          slivers: [
            // 1. Compact Header + Sort Segmented Capsule + Subtle Compete / Airdrop Action
            SliverPadding(
              padding: EdgeInsets.fromLTRB(horizontalPad, 20, horizontalPad, 16),
              sliver: SliverToBoxAdapter(
                child: Wrap(
                  spacing: 14,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Leaderboard',
                          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Top Solana predictors · tap any trader to inspect stats & auto-copy',
                          style: TextStyle(fontSize: 13, color: c.textSecondary),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Apple capsule sort control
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
                              _SortPill(
                                label: 'Net SOL',
                                selected: _sort == _LeaderboardSort.netSol,
                                onTap: () => setState(() => _sort = _LeaderboardSort.netSol),
                              ),
                              _SortPill(
                                label: 'Win Rate',
                                selected: _sort == _LeaderboardSort.winRate,
                                onTap: () => setState(() => _sort = _LeaderboardSort.winRate),
                              ),
                              _SortPill(
                                label: 'Copiers',
                                selected: _sort == _LeaderboardSort.copiers,
                                onTap: () => setState(() => _sort = _LeaderboardSort.copiers),
                              ),
                            ],
                          ),
                        ),
                        if (!widget.store.isSignedIn)
                          FilledButton(
                            onPressed: () => showSignInModal(
                              context,
                              store: widget.store,
                              actionContext: 'Sign in to compete & auto-copy predictors',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: c.signalGreen,
                              foregroundColor: onGreenText,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            child: const Text(
                              'Join & Claim SOL',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                            ),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: widget.store.isAirdropping
                                ? null
                                : () async {
                                    final msg = await widget.store
                                        .requestDevnetAirdrop(amountSol: 2.0);
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(msg),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  },
                            icon: Icon(LucideIcons.droplet, size: 14, color: c.signalGreen),
                            label: Text(
                              widget.store.isAirdropping ? 'Requesting...' : 'Request Faucet SOL',
                              style: TailPulseTheme.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: c.border),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // 2. Top 3 Podium Bento Cards (matching our Option 2 Modular Bento language)
            if (entries.isEmpty)
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPad, vertical: 24),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.border.withValues(alpha: 0.85)),
                    ),
                    child: Column(
                      children: [
                        Icon(LucideIcons.trophy, size: 28, color: c.textTertiary),
                        const SizedBox(height: 10),
                        Text(
                          'No predictors on the board yet',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Sign in with Privy or Phantom and place your first call to claim #1.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                sliver: SliverToBoxAdapter(
                  child: isDesktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (int i = 0; i < podium.length; i++) ...[
                              Expanded(
                                child: _PodiumBentoCard(
                                  rank: i + 1,
                                  entry: podium[i],
                                  curve: _sparklineFor(podium[i]),
                                  copying: widget.store.isCopying(podium[i].handle),
                                  onGreenText: onGreenText,
                                  onOpenProfile: () => _openTrader(podium[i]),
                                  onCopy: () => _handleCopyTap(podium[i]),
                                ),
                              ),
                              if (i < podium.length - 1) const SizedBox(width: 14),
                            ],
                            for (int pad = podium.length; pad < 3; pad++) ...[
                              const SizedBox(width: 14),
                              const Expanded(child: SizedBox.shrink()),
                            ],
                          ],
                        )
                      : Column(
                          children: [
                            for (int i = 0; i < podium.length; i++) ...[
                              _PodiumBentoCard(
                                rank: i + 1,
                                entry: podium[i],
                                curve: _sparklineFor(podium[i]),
                                copying: widget.store.isCopying(podium[i].handle),
                                onGreenText: onGreenText,
                                onOpenProfile: () => _openTrader(podium[i]),
                                onCopy: () => _handleCopyTap(podium[i]),
                              ),
                              if (i < podium.length - 1) const SizedBox(height: 12),
                            ],
                          ],
                        ),
                ),
              ),

            // 3. Full Rankings Table (#4+)
            if (rest.isNotEmpty)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(horizontalPad, 20, horizontalPad, 12),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.border.withValues(alpha: 0.85)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Table Header Row (Desktop)
                        if (isDesktop)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            decoration: BoxDecoration(
                              color: c.subtle.withValues(alpha: 0.55),
                              border: Border(bottom: BorderSide(color: c.border)),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 48,
                                  child: Text('RANK', style: _colHeaderStyle(c)),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text('PREDICTOR', style: _colHeaderStyle(c)),
                                ),
                                SizedBox(
                                  width: 96,
                                  child: Text('CURVE', style: _colHeaderStyle(c)),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    'WIN RATE',
                                    textAlign: TextAlign.right,
                                    style: _colHeaderStyle(c),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'CALLS',
                                    textAlign: TextAlign.right,
                                    style: _colHeaderStyle(c),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'COPIERS',
                                    textAlign: TextAlign.right,
                                    style: _colHeaderStyle(c),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    'NET P&L',
                                    textAlign: TextAlign.right,
                                    style: _colHeaderStyle(c),
                                  ),
                                ),
                                const SizedBox(width: 18),
                                SizedBox(
                                  width: 96,
                                  child: Text(
                                    'ACTION',
                                    textAlign: TextAlign.right,
                                    style: _colHeaderStyle(c),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        // Rows
                        for (int i = 0; i < rest.length; i++) ...[
                          _RankingTableRow(
                            rank: i + 4,
                            entry: rest[i],
                            curve: _sparklineFor(rest[i]),
                            isDesktop: isDesktop,
                            copying: widget.store.isCopying(rest[i].handle),
                            onGreenText: onGreenText,
                            onOpenProfile: () => _openTrader(rest[i]),
                            onCopy: () => _handleCopyTap(rest[i]),
                          ),
                          if (i < rest.length - 1)
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: c.border.withValues(alpha: 0.65),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

            const SliverToBoxAdapter(child: CoinGeckoAttributionFooter()),
          ],
        );
      },
    );
  }

  TextStyle _colHeaderStyle(TailPulseColors c) {
    return TailPulseTheme.mono(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      color: c.textTertiary,
      letterSpacing: 0.5,
    );
  }
}

class _PodiumBentoCard extends StatelessWidget {
  const _PodiumBentoCard({
    required this.rank,
    required this.entry,
    required this.curve,
    required this.copying,
    required this.onGreenText,
    required this.onOpenProfile,
    required this.onCopy,
  });

  final int rank;
  final LeaderboardEntry entry;
  final List<double> curve;
  final bool copying;
  final Color onGreenText;
  final VoidCallback onOpenProfile;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final isFirst = rank == 1;
    final positive = entry.netProfitSol >= 0;

    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: (isFirst || copying || entry.isCurrentUser)
              ? c.signalGreen.withValues(alpha: isFirst ? 0.75 : 0.9)
              : c.border.withValues(alpha: 0.85),
          width: isFirst ? 1.3 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: entry.isCurrentUser ? null : onOpenProfile,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: Rank Pill + Identicon + Handle + Verified
              Row(
                children: [
                  SolanaIdenticon(
                    seed: entry.handle,
                    size: 36,
                    borderRadius: 10,
                    padding: 4,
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
                                entry.handle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            if (entry.isBot)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: c.subtle,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: c.border),
                                ),
                                child: Text(
                                  'MM BOT',
                                  style: TailPulseTheme.mono(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: c.textSecondary,
                                  ),
                                ),
                              )
                            else
                              Icon(LucideIcons.badgeCheck, size: 14, color: c.signalGreen),
                          ],
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${entry.streak}W streak · ${entry.copierCount} copiers',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(fontSize: 11, color: c.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (!entry.isCurrentUser) ...[
                    Tooltip(
                      message: copying ? 'Copying · tap to manage' : 'Auto-copy ${entry.handle}',
                      child: InkWell(
                        onTap: onCopy,
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: copying ? c.signalGreen : c.subtle,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: copying ? c.signalGreen : c.border,
                            ),
                          ),
                          child: Icon(
                            copying ? LucideIcons.check : LucideIcons.copy,
                            size: 14,
                            color: copying ? onGreenText : c.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isFirst ? c.signalGreen : c.subtle,
                      borderRadius: BorderRadius.circular(999),
                      border: isFirst ? null : Border.all(color: c.border),
                    ),
                    child: Text(
                      '#$rank',
                      style: TailPulseTheme.mono(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: isFirst ? onGreenText : c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Hero Metric + Mini Equity Sparkline
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${positive ? '+' : ''}${entry.netProfitSol.toStringAsFixed(1)} SOL',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: positive ? c.signalGreen : c.textPrimary,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entry.winRatePct.toStringAsFixed(0)}% win · ${entry.roundsPlayed} calls',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(fontSize: 11.5, color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: SizedBox(
                      height: 40,
                      child: CustomPaint(
                        painter: _EquitySparklinePainter(
                          points: curve,
                          color: positive ? c.signalGreen : c.textSecondary,
                        ),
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
}

class _RankingTableRow extends StatelessWidget {
  const _RankingTableRow({
    required this.rank,
    required this.entry,
    required this.curve,
    required this.isDesktop,
    required this.copying,
    required this.onGreenText,
    required this.onOpenProfile,
    required this.onCopy,
  });

  final int rank;
  final LeaderboardEntry entry;
  final List<double> curve;
  final bool isDesktop;
  final bool copying;
  final Color onGreenText;
  final VoidCallback onOpenProfile;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final positive = entry.netProfitSol >= 0;

    return InkWell(
      onTap: entry.isCurrentUser ? null : onOpenProfile,
      child: Container(
        color: entry.isCurrentUser ? c.signalGreenTint.withValues(alpha: 0.3) : null,
        padding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 18 : 14,
          vertical: 13,
        ),
        child: isDesktop
            ? Row(
                children: [
                  SizedBox(
                    width: 48,
                    child: Text(
                      '#$rank',
                      style: TailPulseTheme.mono(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Row(
                      children: [
                        SolanaIdenticon(
                          seed: entry.handle,
                          size: 32,
                          borderRadius: 9,
                          padding: 4,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            entry.handle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                        if (entry.isCurrentUser) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.signalGreenTint,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'YOU',
                              style: TailPulseTheme.mono(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: c.signalGreen,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 96,
                    height: 26,
                    child: CustomPaint(
                      painter: _EquitySparklinePainter(
                        points: curve,
                        color: positive ? c.signalGreen : c.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      '${entry.winRatePct.toStringAsFixed(0)}%',
                      textAlign: TextAlign.right,
                      style: TailPulseTheme.mono(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${entry.roundsPlayed}',
                      textAlign: TextAlign.right,
                      style: TailPulseTheme.mono(
                        fontSize: 13.5,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${entry.copierCount}',
                      textAlign: TextAlign.right,
                      style: TailPulseTheme.mono(
                        fontSize: 13.5,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${positive ? '+' : ''}${entry.netProfitSol.toStringAsFixed(1)} SOL',
                      textAlign: TextAlign.right,
                      style: TailPulseTheme.mono(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: positive ? c.signalGreen : c.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 18),
                  SizedBox(
                    width: 96,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: entry.isCurrentUser
                          ? const SizedBox.shrink()
                          : _CopyPillButton(
                              copying: copying,
                              onGreenText: onGreenText,
                              onTap: onCopy,
                            ),
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '#$rank',
                      style: TailPulseTheme.mono(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SolanaIdenticon(
                    seed: entry.handle,
                    size: 32,
                    borderRadius: 9,
                    padding: 4,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.handle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${entry.winRatePct.toStringAsFixed(0)}% win · ${entry.copierCount} copiers',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TailPulseTheme.mono(fontSize: 11, color: c.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${positive ? '+' : ''}${entry.netProfitSol.toStringAsFixed(1)} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: positive ? c.signalGreen : c.textSecondary,
                        ),
                      ),
                      if (!entry.isCurrentUser) ...[
                        const SizedBox(height: 4),
                        _CopyPillButton(
                          copying: copying,
                          onGreenText: onGreenText,
                          onTap: onCopy,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _CopyPillButton extends StatelessWidget {
  const _CopyPillButton({
    required this.copying,
    required this.onGreenText,
    required this.onTap,
  });

  final bool copying;
  final Color onGreenText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return Material(
      color: copying ? c.signalGreenTint : c.signalGreen,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            copying ? 'Copying ✓' : 'Copy',
            style: TailPulseTheme.mono(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: copying ? c.signalGreen : onGreenText,
            ),
          ),
        ),
      ),
    );
  }
}

class _SortPill extends StatelessWidget {
  const _SortPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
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
}

class _EquitySparklinePainter extends CustomPainter {
  const _EquitySparklinePainter({
    required this.points,
    required this.color,
  });

  final List<double> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;

    double minV = points.first;
    double maxV = points.first;
    for (final p in points) {
      if (p < minV) minV = p;
      if (p > maxV) maxV = p;
    }
    final range = (maxV - minV).abs() < 1e-6 ? 1.0 : (maxV - minV);
    const padY = 4.0;
    final usableH = (size.height - padY * 2).clamp(1.0, double.infinity);

    final path = Path();
    final stepX = (size.width - 4) / (points.length - 1);
    Offset lastPt = Offset.zero;

    for (int i = 0; i < points.length; i++) {
      final y = padY + (1.0 - ((points[i] - minV) / range)) * usableH;
      final pt = Offset(i * stepX, y);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
      lastPt = pt;
    }

    final fillPath = Path.from(path)
      ..lineTo(lastPt.dx, size.height)
      ..lineTo(0, size.height)
      ..close();
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.18),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 1.75
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    canvas.drawCircle(lastPt, 2.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _EquitySparklinePainter old) {
    return old.points != points || old.color != color;
  }
}
