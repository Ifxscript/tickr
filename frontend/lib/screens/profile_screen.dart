import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../services/solana_web_bridge.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/send_sol_sheet.dart';
import '../widgets/shared_components.dart';

/// Signature tickr. Profile:
/// - Bare-canvas compact header (squircle Identicon + handle + inline copyable address + Faucet pill)
/// - Monospace trading ticker strip (Win % · Calls · Streak · Copying)
/// - Hero SOL balance + dashed-breakeven terminal equity chart (24h | 7d | 30d | All)
/// - Apple capsule segmented tabs (Positions | Copying | Activity) matching our Bento cards
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.store});

  final TailPulseStore store;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _mainTab = 0; // 0 = Positions, 1 = Copying, 2 = Activity
  bool _showClosedPositions = false;
  String _chartRange = '24h';

  static const _ranges = ['24h', '7d', '30d', 'All'];

  @override
  void initState() {
    super.initState();
    widget.store.syncUserActivityFromBackend();
  }

  Future<void> _copyText(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied to clipboard'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _requestFaucet() async {
    final msg = await widget.store.requestDevnetAirdrop(amountSol: 2.0);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openEditHandleDialog() async {
    final controller = TextEditingController(text: widget.store.handle);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = ctx.tp;
        return AlertDialog(
          backgroundColor: c.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: c.border),
          ),
          title: const Text('Edit Trader Handle'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 24,
            decoration: InputDecoration(
              hintText: 'sol_hawk_714',
              filled: true,
              fillColor: c.canvas,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.border),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text('Cancel', style: TextStyle(color: c.textSecondary)),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: c.signalGreen,
                foregroundColor: c.onSignalGreen,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (updated != null && updated.isNotEmpty) {
      widget.store.updateHandle(updated);
    }
  }

  String _formatJoined(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final store = widget.store;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreenText = isDark ? Colors.black : Colors.white;

    if (!store.isSignedIn) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: TickrLogo(size: 46)),
                const SizedBox(height: 16),
                Text(
                  'Sign in to view your Profile',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Track your P&L, positions, auto-copy bots, and live onchain receipts.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 46,
                  child: FilledButton(
                    onPressed: () => showSignInModal(context, store: store),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.signalGreen,
                      foregroundColor: onGreenText,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: const Text(
                      'Sign In',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final positivePnl = store.userNetSol >= 0;
    final settledSingles = store.settledSingles;
    final openCombos = store.combos.where((c) => c.status == 'OPEN').toList();
    final closedCombos = store.combos.where((c) => c.status != 'OPEN').toList();
    final totalOpen = store.activeBets.length + openCombos.length;
    final totalClosed = settledSingles.length + closedCombos.length;
    final totalPositions = totalOpen + totalClosed;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 820;
        final pad = isDesktop ? 24.0 : 16.0;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, 18, pad, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Bare tickr. Identity Row (squircle avatar + handle + copyable addr + Faucet CTA)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SolanaIdenticon(
                              seed: store.connectedWallet ?? store.handle,
                              size: 48,
                              borderRadius: 14,
                              padding: 6,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          store.handle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                            color: c.textPrimary,
                                            letterSpacing: -0.4,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      InkWell(
                                        onTap: _openEditHandleDialog,
                                        borderRadius: BorderRadius.circular(6),
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: Icon(
                                            LucideIcons.pencil,
                                            size: 13,
                                            color: c.textTertiary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  InkWell(
                                    onTap: () => _copyText(
                                      store.connectedWallet ?? '',
                                      'Wallet address',
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Row(
                                      children: [
                                        Text(
                                          store.shortWalletAddress,
                                          style: TailPulseTheme.mono(
                                            fontSize: 12,
                                            color: c.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Icon(
                                          LucideIcons.copy,
                                          size: 11,
                                          color: c.textTertiary,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            '· ${_formatJoined(store.joinedAt)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: c.textTertiary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                SizedBox(
                                  height: 36,
                                  child: FilledButton.icon(
                                    onPressed: () => showSendSolModal(
                                      context,
                                      store: store,
                                    ),
                                    icon: Icon(LucideIcons.send, size: 13.5, color: c.textPrimary),
                                    label: Text(
                                      'Send SOL',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: c.card,
                                      foregroundColor: c.textPrimary,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  height: 36,
                                  child: FilledButton.icon(
                                    onPressed: store.isAirdropping ? null : _requestFaucet,
                                    icon: Icon(Icons.bolt_rounded, size: 15, color: onGreenText),
                                    label: Text(
                                      store.isAirdropping
                                          ? 'Requesting...'
                                          : (MediaQuery.sizeOf(context).width < 520
                                              ? 'Faucet'
                                              : 'Request Faucet SOL'),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: c.signalGreen,
                                      foregroundColor: onGreenText,
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // 2. Signature tickr. Monospace Ticker Stats Strip (bare, hairline-divided)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            border: Border.symmetric(
                              horizontal: BorderSide(
                                color: c.border.withValues(alpha: 0.55),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              _tickerMetric(
                                c,
                                'WIN RATE',
                                '${store.userWinRatePct.toStringAsFixed(0)}%',
                              ),
                              _vSep(c),
                              _tickerMetric(c, 'CALLS', '${store.userRoundsPlayed}'),
                              _vSep(c),
                              _tickerMetric(
                                c,
                                'STREAK',
                                '${store.bestStreak}W',
                                highlight: store.bestStreak >= 2,
                              ),
                              _vSep(c),
                              _tickerMetric(
                                c,
                                'COPYING',
                                '${store.copySubscriptions.length}',
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        // 3. Hero Balance + Range Capsule + Terminal Equity Chart
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${store.balanceSol.toStringAsFixed(2)} SOL',
                                  style: TailPulseTheme.mono(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                    color: c.textPrimary,
                                    letterSpacing: -0.9,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: positivePnl ? c.signalGreenTint : c.subtle,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${positivePnl ? '+' : ''}${store.userNetSol.toStringAsFixed(2)} SOL',
                                        style: TailPulseTheme.mono(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: positivePnl
                                              ? c.signalGreen
                                              : c.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '$_chartRange net P&L',
                                      style: TextStyle(fontSize: 12, color: c.textTertiary),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.all(2.5),
                              decoration: BoxDecoration(
                                color: c.subtle,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: c.border.withValues(alpha: 0.7)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: _ranges.map((r) {
                                  final selected = _chartRange == r;
                                  return GestureDetector(
                                    onTap: () => setState(() => _chartRange = r),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected ? c.card : Colors.transparent,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        r,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight:
                                              selected ? FontWeight.w700 : FontWeight.w500,
                                          color: selected ? c.textPrimary : c.textTertiary,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 12),

                        // Terminal Equity Chart with dashed 0.00 breakeven reference line
                        SizedBox(
                          height: 100,
                          child: CustomPaint(
                            painter: _TickrEquityChartPainter(
                              points: store.pnlCurve,
                              lineColor: positivePnl ? c.signalGreen : c.textSecondary,
                              baselineColor: c.border,
                            ),
                            size: Size.infinite,
                          ),
                        ),

                        const SizedBox(height: 18),

                        // 4. tickr. Capsule Segmented Navigation (matches our Bento cards!)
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
                                child: _capsuleTab(
                                  c,
                                  label: 'Positions ($totalPositions)',
                                  selected: _mainTab == 0,
                                  onTap: () => setState(() => _mainTab = 0),
                                ),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: _capsuleTab(
                                  c,
                                  label: 'Copying (${store.copySubscriptions.length})',
                                  selected: _mainTab == 1,
                                  onTap: () => setState(() => _mainTab = 1),
                                ),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: _capsuleTab(
                                  c,
                                  label: 'Activity (${store.onchainTxs.length})',
                                  selected: _mainTab == 2,
                                  onTap: () => setState(() => _mainTab = 2),
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (_mainTab == 0) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _subFilterChip(
                                c,
                                label: 'Open ($totalOpen)',
                                selected: !_showClosedPositions,
                                onTap: () =>
                                    setState(() => _showClosedPositions = false),
                              ),
                              const SizedBox(width: 8),
                              _subFilterChip(
                                c,
                                label: 'Closed ($totalClosed)',
                                selected: _showClosedPositions,
                                onTap: () =>
                                    setState(() => _showClosedPositions = true),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 5. Bare Hairline-Separated Lists (Singles + Combos)
                if (_mainTab == 0 && !_showClosedPositions)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: totalOpen == 0
                        ? _emptySliver(
                            c,
                            'No open positions yet. Pick any live Solana market to place a call.',
                          )
                        : SliverList.separated(
                            itemCount: totalOpen,
                            separatorBuilder: (_, __) => Divider(
                              height: 1,
                              thickness: 1,
                              color: c.border.withValues(alpha: 0.45),
                            ),
                            itemBuilder: (context, index) {
                              if (index < openCombos.length) {
                                final combo = openCombos[index];
                                final legSummary = combo.legs
                                    .map((l) => '${l.symbol} ${l.sideLabel}')
                                    .join(' · ');
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${combo.legs.length}-Leg Combo · ${combo.totalOdds.toStringAsFixed(2)}x',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: c.textPrimary,
                                              ),
                                            ),
                                            Text(
                                              legSummary,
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
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '${combo.stakeSol.toStringAsFixed(2)} SOL',
                                            style: TailPulseTheme.mono(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            'Win ${combo.potentialPayoutSol.toStringAsFixed(2)}',
                                            style: TailPulseTheme.mono(
                                              fontSize: 11,
                                              color: c.signalGreen,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }
                              final b = store.activeBets[index - openCombos.length];
                              final isUp = b.direction == PredictionDirection.up;
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${b.symbol} #${b.roundId} · ${b.timeframe.label}',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            '${isUp ? "▲ UP" : "▼ DOWN"} · ${b.lockedOdds.toStringAsFixed(2)}x · Entry ${formatPriceUsd(b.entryPriceUsd)}',
                                            style: TailPulseTheme.mono(
                                              fontSize: 11.5,
                                              color: isUp ? c.signalGreen : c.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${b.stakeSol.toStringAsFixed(2)} SOL',
                                      style: TailPulseTheme.mono(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  )
                else if (_mainTab == 0 && _showClosedPositions)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: totalClosed == 0
                        ? _emptySliver(c, 'No settled predictions yet.')
                        : SliverList.separated(
                            itemCount: totalClosed,
                            separatorBuilder: (_, __) => Divider(
                              height: 1,
                              thickness: 1,
                              color: c.border.withValues(alpha: 0.45),
                            ),
                            itemBuilder: (context, index) {
                              if (index < closedCombos.length) {
                                final combo = closedCombos[index];
                                final won = combo.status == 'WON';
                                final accent = won ? c.signalGreen : c.signalRed;
                                final accentBg = won ? c.signalGreenTint : c.signalRedTint;
                                final legSummary = combo.legs
                                    .map((l) => '${l.symbol} ${l.status == 'WON' ? '✓' : (l.status == 'LOST' ? '✕' : '·')}')
                                    .join('  ');
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${combo.legs.length}-Leg Combo · ${combo.totalOdds.toStringAsFixed(2)}x',
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w700,
                                                color: c.textPrimary,
                                              ),
                                            ),
                                            Text(
                                              legSummary,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TailPulseTheme.mono(
                                                fontSize: 11.5,
                                                color: c.textTertiary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: accentBg,
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              won ? 'WON' : 'LOST',
                                              style: TailPulseTheme.mono(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w900,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            won
                                                ? '+${combo.potentialPayoutSol.toStringAsFixed(3)} SOL'
                                                : '-${combo.stakeSol.toStringAsFixed(2)} SOL',
                                            style: TailPulseTheme.mono(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: accent,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }
                              final b = settledSingles[index - closedCombos.length];
                              final isUp = b.direction == PredictionDirection.up;
                              final accent = b.won ? c.signalGreen : c.signalRed;
                              final accentBg = b.won ? c.signalGreenTint : c.signalRedTint;
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${b.symbol} · ${b.timeframeLabel}',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            '${isUp ? "▲ UP" : "▼ DOWN"} ${b.lockedOdds.toStringAsFixed(2)}x · Stake ${b.stakeSol.toStringAsFixed(2)} SOL',
                                            style: TailPulseTheme.mono(
                                              fontSize: 11.5,
                                              color: c.textTertiary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: accentBg,
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            b.won ? 'WON' : 'LOST',
                                            style: TailPulseTheme.mono(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w900,
                                              color: accent,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          b.won
                                              ? '+${b.payoutSol.toStringAsFixed(3)} SOL'
                                              : '-${b.stakeSol.toStringAsFixed(2)} SOL',
                                          style: TailPulseTheme.mono(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: accent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  )
                else if (_mainTab == 1)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: store.copySubscriptions.isEmpty
                        ? _emptySliver(
                            c,
                            'Not auto-copying anyone yet. Visit Rank to mirror top predictors.',
                          )
                        : SliverList.separated(
                            itemCount: store.copySubscriptions.length,
                            separatorBuilder: (_, __) => Divider(
                              height: 1,
                              thickness: 1,
                              color: c.border.withValues(alpha: 0.45),
                            ),
                            itemBuilder: (context, index) {
                              final sub = store.copySubscriptions[index];
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                child: Row(
                                  children: [
                                    SolanaIdenticon(
                                      seed: sub.predictorHandle,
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
                                            sub.predictorHandle,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            '${sub.remainingBudgetSol.toStringAsFixed(2)} SOL left · ${sub.stakePerRoundSol.toStringAsFixed(2)}/call · ${sub.copiedRounds} copied',
                                            style: TailPulseTheme.mono(
                                              fontSize: 11,
                                              color: c.textTertiary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => store.stopCopyingPredictor(
                                        sub.predictorHandle,
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: isDark
                                            ? const Color(0xFFEF4444)
                                            : const Color(0xFFDC2626),
                                      ),
                                      child: const Text(
                                        'Stop',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: store.onchainTxs.isEmpty
                        ? _emptySliver(
                            c,
                            'No onchain activity yet. Request Faucet SOL or place a prediction.',
                          )
                        : SliverList.separated(
                            itemCount: store.onchainTxs.length,
                            separatorBuilder: (_, __) => Divider(
                              height: 1,
                              thickness: 1,
                              color: c.border.withValues(alpha: 0.45),
                            ),
                            itemBuilder: (context, index) {
                              final tx = store.onchainTxs[index];
                              final positive = tx.amountSol >= 0;
                              final shortSig = tx.signature.length > 14
                                  ? '${tx.signature.substring(0, 6)}...${tx.signature.substring(tx.signature.length - 6)}'
                                  : tx.signature;
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                child: Row(
                                  children: [
                                    Icon(
                                      tx.type == OnchainTxType.airdrop
                                          ? Icons.bolt_rounded
                                          : tx.type == OnchainTxType.payout
                                              ? Icons.arrow_upward_rounded
                                              : Icons.swap_vert_rounded,
                                      size: 18,
                                      color: positive ? c.signalGreen : c.textSecondary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            tx.summary,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Wrap(
                                            spacing: 10,
                                            children: [
                                              InkWell(
                                                onTap: () =>
                                                    _copyText(tx.signature, 'Tx signature'),
                                                child: Text(
                                                  '$shortSig · Copy',
                                                  style: TailPulseTheme.mono(
                                                    fontSize: 11,
                                                    color: c.textTertiary,
                                                  ),
                                                ),
                                              ),
                                              InkWell(
                                                onTap: () => SolanaWebBridge.openExplorerTx(
                                                  tx.signature,
                                                ),
                                                child: Text(
                                                  'Explorer ↗',
                                                  style: TailPulseTheme.mono(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: c.signalGreen,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${positive ? "+" : ""}${tx.amountSol.toStringAsFixed(2)} SOL',
                                      style: TailPulseTheme.mono(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: positive ? c.signalGreen : c.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),

                const SliverToBoxAdapter(child: CoinGeckoAttributionFooter()),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tickerMetric(
    TailPulseColors c,
    String label,
    String value, {
    bool highlight = false,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TailPulseTheme.mono(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: c.textTertiary,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TailPulseTheme.mono(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: highlight ? c.signalGreen : c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _vSep(TailPulseColors c) {
    return Container(
      width: 1,
      height: 24,
      color: c.border.withValues(alpha: 0.55),
    );
  }

  Widget _capsuleTab(
    TailPulseColors c, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? c.card : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? c.textPrimary : c.textTertiary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _subFilterChip(
    TailPulseColors c, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? c.signalGreenTint : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? c.signalGreen.withValues(alpha: 0.5) : c.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? c.signalGreen : c.textSecondary,
          ),
        ),
      ),
    );
  }

  SliverToBoxAdapter _emptySliver(TailPulseColors c, String msg) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          msg,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: c.textTertiary),
        ),
      ),
    );
  }
}

/// tickr. signature terminal equity chart: dashed breakeven hairline + crisp Signal Green line & dot.
class _TickrEquityChartPainter extends CustomPainter {
  const _TickrEquityChartPainter({
    required this.points,
    required this.lineColor,
    required this.baselineColor,
  });

  final List<double> points;
  final Color lineColor;
  final Color baselineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final pts = points.length >= 2 ? points : [0.0, 0.0];
    double minV = 0.0;
    double maxV = 0.0;
    for (final p in pts) {
      if (p < minV) minV = p;
      if (p > maxV) maxV = p;
    }
    final flat = (maxV - minV).abs() < 1e-6;
    final range = flat ? 1.0 : (maxV - minV);
    const padY = 12.0;
    final usableH = (size.height - padY * 2).clamp(1.0, double.infinity);

    double yFor(double v) =>
        flat ? size.height * 0.55 : padY + (1.0 - ((v - minV) / range)) * usableH;

    // Dashed 0.00 SOL breakeven reference hairline
    final baseY = yFor(0.0);
    final dashPaint = Paint()
      ..color = baselineColor
      ..strokeWidth = 1;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, baseY),
        Offset((x + 4).clamp(0, size.width), baseY),
        dashPaint,
      );
      x += 8;
    }

    final path = Path();
    final stepX = (size.width - 8) / (pts.length - 1);
    Offset lastPt = Offset.zero;
    for (int i = 0; i < pts.length; i++) {
      final pt = Offset(i * stepX, yFor(pts[i]));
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
          lineColor.withValues(alpha: 0.16),
          lineColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    canvas.drawCircle(lastPt, 7.5, Paint()..color = lineColor.withValues(alpha: 0.2));
    canvas.drawCircle(lastPt, 3.5, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _TickrEquityChartPainter old) {
    return old.points != points || old.lineColor != lineColor;
  }
}
