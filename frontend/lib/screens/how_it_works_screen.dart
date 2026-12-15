import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/shared_components.dart';

/// Dedicated full-page "How It Works" guide for tickr.
/// Includes crisp, theme-aware in-app visual previews of every core flow:
/// Sign-In, Singles, Multi-Leg Combos, CoinGecko TWAP & Dynamic Odds, House Vault (tLP), and Auto-Copy.
class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({
    super.key,
    required this.store,
    required this.onBackToMarkets,
    required this.onOpenCombo,
  });

  final TailPulseStore store;
  final VoidCallback onBackToMarkets;
  final VoidCallback onOpenCombo;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 860;
    final hPad = isDesktop ? 28.0 : 16.0;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Back row
              Align(
                alignment: Alignment.centerLeft,
                child: InkWell(
                  onTap: onBackToMarkets,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.arrow_back_rounded, size: 17, color: c.textSecondary),
                        const SizedBox(width: 6),
                        Text(
                          'Back to Markets',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Hero Header
              Text(
                'How tickr. works',
                style: TextStyle(
                  fontSize: isDesktop ? 36 : 28,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                  letterSpacing: -0.9,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 660),
                child: Text(
                  'Fixed-odds Solana memecoin predictions powered by live CoinGecko onchain data. Every winning ticket is paid automatically from the onchain House Vault.',
                  style: TextStyle(
                    fontSize: isDesktop ? 15.5 : 14,
                    color: c.textSecondary,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 28),

              // Step 1: Sign In & Free Devnet SOL
              _GuideSection(
                isDesktop: isDesktop,
                step: '01',
                title: 'Sign in & claim free Devnet SOL',
                body:
                    'Log in with Google or Email (Privy creates a real non-custodial Solana embedded wallet for you in seconds) or connect Phantom / Solflare. Tap Request Faucet SOL anytime to top up your Devnet balance and start placing onchain bets.',
                bullets: const [
                  'Real Solana Devnet wallets & verifiable transactions',
                  'Random anonymous trading handle — edit anytime in Profile',
                  'Zero gas headaches — instant 1-tap confirmation modal',
                ],
                visual: _buildSignInMockup(c),
              ),
              const SizedBox(height: 20),

              // Step 2: Singles Across 6 Market Types
              _GuideSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '02',
                title: 'Trade Singles across 6 live market types',
                body:
                    'Go beyond simple price bets. Pick Up/Down (5m & 15m), Head-to-Head Battles (e.g. WIF vs BONK), DEX Swap Flow (Buys vs Sells), 1h Price Breakout Targets, 1h Volume Surges, or the CoinGecko Top 10 Race (24h, 7d, 30d).',
                bullets: const [
                  'Signal Green = Up / Yes / Buys · Signal Red = Down / No / Sells',
                  'Select your stake (0.1 / 0.5 / 1.0 SOL) then Review & Sign',
                  'Close active Single positions early before the TWAP lock window',
                ],
                visual: _buildSingleCardMockup(c),
              ),
              const SizedBox(height: 20),

              // Step 3: Multi-Leg Combos up to 50x
              _GuideSection(
                isDesktop: isDesktop,
                step: '03',
                title: 'Stack Multi-Leg Combos up to 50x',
                body:
                    'Open the Combo tab to build parlays across 1h, 24h, 7d, and 30d markets. Tap any odds button to add a leg straight to your Combo Slip, or tap a coin row to explore all timeframes and prop markets for that token.',
                bullets: const [
                  'Combine 2 to 6 legs — odds multiply automatically up to 50x',
                  'Strictly 1h+ markets so legs never expire while you build',
                  'One single onchain stake settles automatically once all legs finish',
                ],
                visual: _buildComboSlipMockup(c),
              ),
              const SizedBox(height: 20),

              // Step 4: Dynamic Odds & CoinGecko TWAP Settlement
              _GuideSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '04',
                title: 'Live dynamic odds & anti-manipulation TWAP',
                body:
                    'Odds update every second using live CoinGecko market cap cutoffs, realized tick volatility, 15m DEX buy/sell flow, and pool exposure. Obvious heavy favorites (<= 1.08x) auto-lock to keep markets fair.',
                bullets: const [
                  'Final-window TWAP averages live DEX ticks to defeat last-second wicks',
                  'Per-round liability caps scale directly to CoinGecko pool liquidity',
                  'Every settled round includes verifiable onchain transaction proof',
                ],
                visual: _buildTwapChartMockup(c),
              ),
              const SizedBox(height: 20),

              // Step 5: House Liquidity Vault (tLP)
              _GuideSection(
                isDesktop: isDesktop,
                step: '05',
                title: 'Back the House Vault & earn SOL yield',
                body:
                    'Instead of waiting for thin user-vs-user pools, winners are paid instantly from the tickr. House Liquidity Vault. Anyone can deposit SOL into the Vault to mint tLP shares and earn 80% of the house edge.',
                bullets: const [
                  'Fixed odds locked at bet confirmation — zero slippage',
                  'Share price grows automatically as rounds settle',
                  'Transparent onchain Vault address with anti-frontrun cooldown',
                ],
                visual: _buildVaultMockup(c),
              ),
              const SizedBox(height: 20),

              // Step 6: Leaderboard & Auto-Copy
              _GuideSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '06',
                title: 'Climb the Leaderboard & Auto-Copy top traders',
                body:
                    'Every trader on the Rank tab is a real onchain account tracked by Net SOL P&L, Win Rate, and Streaks. Tap the Copy icon on any top predictor to mirror their calls automatically.',
                bullets: const [
                  'Set your own fixed SOL per copied call & max daily cap',
                  '5% performance share on winning copies — 0% fee on losses',
                  'Inspect any trader’s full open & closed history before copying',
                ],
                visual: _buildLeaderboardMockup(c),
              ),
              const SizedBox(height: 28),

              // Bottom CTA Banner
              Container(
                padding: EdgeInsets.all(isDesktop ? 28 : 20),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 14,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ready to make your first call?',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Claim free Solana Devnet SOL and place a Single or Combo in under 15 seconds.',
                          style: TextStyle(fontSize: 13, color: c.textSecondary),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton(
                          onPressed: onOpenCombo,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.border),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Explore Combos',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ),
                        FilledButton(
                          onPressed: () async {
                            if (!store.isSignedIn) {
                              await showSignInModal(context, store: store);
                            } else {
                              onBackToMarkets();
                            }
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: c.signalGreen,
                            foregroundColor: c.onSignalGreen,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            store.isSignedIn ? 'Open Live Markets →' : 'Sign Up & Claim SOL →',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: c.onSignalGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const CoinGeckoAttributionFooter(),
            ],
          ),
        ),
      ),
    );
  }

  // ── Visual Preview Cards (Crisp Retina UI Mockups) ──

  Widget _buildSignInMockup(TailPulseColors c) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.chrome,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const TickrLogo(size: 20),
              const SizedBox(width: 8),
              Text(
                'Sign in to start trading',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: c.textPrimary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                'Continue with Google',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c.canvas,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: c.subtle,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                'Continue with Email / Phantom',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Devnet Balance',
                style: TailPulseTheme.mono(fontSize: 11, color: c.textTertiary),
              ),
              Text(
                '2.00 SOL · Faucet Ready',
                style: TailPulseTheme.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: c.signalGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSingleCardMockup(TailPulseColors c) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.chrome,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'WIF · Up/Down 5m',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  Text(
                    'Raydium · \$3.16M Liq',
                    style: TextStyle(fontSize: 11, color: c.textTertiary),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '● 03:42',
                  style: TailPulseTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.signalGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '\$0.11280',
                style: TailPulseTheme.mono(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: c.signalGreenTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '+1.42%',
                  style: TailPulseTheme.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: c.signalGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 36,
                  decoration: BoxDecoration(
                    color: c.signalGreen,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Center(
                    child: Text(
                      '▲ Up 1.76x',
                      style: TailPulseTheme.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: c.onSignalGreen,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 36,
                  decoration: BoxDecoration(
                    color: c.signalRed,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Center(
                    child: Text(
                      '▼ Down 2.09x',
                      style: TailPulseTheme.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: c.onSignalRed,
                      ),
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

  Widget _buildComboSlipMockup(TailPulseColors c) {
    Widget legRow(String title, String odds, bool isUp) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(
              Icons.check_circle_rounded,
              size: 14,
              color: isUp ? c.signalGreen : c.signalRed,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ),
            Text(
              odds,
              style: TailPulseTheme.mono(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: isUp ? c.signalGreen : c.signalRed,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.chrome,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.layers, size: 15, color: c.signalGreen),
                  const SizedBox(width: 6),
                  Text(
                    '3-Leg Combo Slip',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                ],
              ),
              Text(
                '14.20x',
                style: TailPulseTheme.mono(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: c.signalGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: c.subtle,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                legRow('WIF Up (1h)', '1.88x', true),
                legRow('BONK Vol > \$5M (1h)', '2.15x', true),
                legRow('BOME Breaks Top 10 (7d)', '3.51x', true),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Stake 0.50 SOL',
                style: TailPulseTheme.mono(fontSize: 11.5, color: c.textTertiary),
              ),
              Text(
                'To win 7.10 SOL',
                style: TailPulseTheme.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: c.signalGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTwapChartMockup(TailPulseColors c) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.chrome,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'CoinGecko Onchain TWAP',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: c.signalGreenTint,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'TWAP BAND',
                  style: TailPulseTheme.mono(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: c.signalGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 68,
            child: CustomPaint(
              painter: _MockTwapPainter(
                lineColor: c.signalGreen,
                bandColor: c.signalGreen.withValues(alpha: 0.14),
                gridColor: c.border,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Realized Vol + DEX Flow',
                style: TailPulseTheme.mono(fontSize: 10.5, color: c.textTertiary),
              ),
              Text(
                'Heavy Favorites Auto-Lock',
                style: TailPulseTheme.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: c.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVaultMockup(TailPulseColors c) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.chrome,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_outlined, size: 17, color: c.textPrimary),
              const SizedBox(width: 8),
              Text(
                'House Liquidity Vault (tLP)',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _miniStat(c, 'SHARE PRICE', '1.042 SOL', false),
              ),
              Expanded(
                child: _miniStat(c, 'LP EDGE SHARE', '80%', true),
              ),
              Expanded(
                child: _miniStat(c, 'SETTLEMENT', 'Instant', false),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 36,
            decoration: BoxDecoration(
              color: c.signalGreen,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                'Deposit SOL · Mint tLP',
                style: TailPulseTheme.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: c.onSignalGreen,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderboardMockup(TailPulseColors c) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.chrome,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.signalGreen,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '#1',
                  style: TailPulseTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: c.onSignalGreen,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'sol_hawk_714',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      '68% win · 5W streak · 14 copiers',
                      style: TextStyle(fontSize: 11, color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: c.subtle,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.copy_all_rounded, size: 13, color: c.signalGreen),
                    const SizedBox(width: 4),
                    Text(
                      'Copy',
                      style: TailPulseTheme.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '+18.45 SOL',
                style: TailPulseTheme.mono(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: c.signalGreen,
                ),
              ),
              Text(
                '5% profit share · 0% on losses',
                style: TailPulseTheme.mono(fontSize: 10.5, color: c.textTertiary),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(TailPulseColors c, String label, String val, bool green) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TailPulseTheme.mono(fontSize: 9, color: c.textTertiary),
        ),
        const SizedBox(height: 2),
        Text(
          val,
          style: TailPulseTheme.mono(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: green ? c.signalGreen : c.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _GuideSection extends StatelessWidget {
  const _GuideSection({
    required this.isDesktop,
    required this.step,
    required this.title,
    required this.body,
    required this.bullets,
    required this.visual,
    this.reverseOnDesktop = false,
  });

  final bool isDesktop;
  final String step;
  final String title;
  final String body;
  final List<String> bullets;
  final Widget visual;
  final bool reverseOnDesktop;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;

    final copyCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'STEP $step',
          style: TailPulseTheme.mono(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: c.signalGreen,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: TextStyle(
            fontSize: isDesktop ? 21 : 18,
            fontWeight: FontWeight.w800,
            color: c.textPrimary,
            letterSpacing: -0.4,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          style: TextStyle(
            fontSize: 13.5,
            color: c.textSecondary,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        for (final b in bullets)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.signalGreen,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    b,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: c.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return Container(
      padding: EdgeInsets.all(isDesktop ? 24 : 18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: isDesktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: reverseOnDesktop
                  ? [
                      Expanded(flex: 5, child: visual),
                      const SizedBox(width: 28),
                      Expanded(flex: 6, child: copyCol),
                    ]
                  : [
                      Expanded(flex: 6, child: copyCol),
                      const SizedBox(width: 28),
                      Expanded(flex: 5, child: visual),
                    ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                copyCol,
                const SizedBox(height: 16),
                visual,
              ],
            ),
    );
  }
}

class _MockTwapPainter extends CustomPainter {
  _MockTwapPainter({
    required this.lineColor,
    required this.bandColor,
    required this.gridColor,
  });

  final Color lineColor;
  final Color bandColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final bandX = size.width * 0.72;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(bandX, 0, size.width - bandX, size.height),
        const Radius.circular(8),
      ),
      Paint()..color = bandColor,
    );

    final dashY = size.height * 0.62;
    final dashPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, dashY), Offset(x + 4, dashY), dashPaint);
    }

    const ys = [0.68, 0.62, 0.70, 0.55, 0.58, 0.44, 0.48, 0.32, 0.36, 0.24, 0.28];
    final path = Path();
    Offset last = Offset.zero;
    for (int i = 0; i < ys.length; i++) {
      final x = (i / (ys.length - 1)) * (size.width - 6);
      final y = size.height * ys[i];
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      last = Offset(x, y);
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(last, 4, Paint()..color = lineColor);
  }

  @override
  bool shouldRepaint(covariant _MockTwapPainter oldDelegate) => false;
}
