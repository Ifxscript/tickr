import 'package:flutter/material.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/house_vault_sheet.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/shared_components.dart';

/// Dedicated full-page "How It Works" documentation & visual walkthrough for tickr.
/// Uses real full-mobile screenshots of the live app paired with a complete, accurate
/// breakdown of tickr.'s Fixed-Odds House Vault, CoinGecko Onchain TWAP Oracle,
/// Multi-Leg Combos, Quantitative Odds Engine, tLP Vault, and Auto-Copy Leaderboard.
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
    final isDesktop = width >= 880;
    final hPad = isDesktop ? 28.0 : 16.0;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Back link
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

              // Editorial Hero
              Text(
                'How tickr. works',
                style: TextStyle(
                  fontSize: isDesktop ? 38 : 28,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                  letterSpacing: -1.0,
                  height: 1.08,
                ),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: Text(
                  'tickr. is a fixed-odds Solana memecoin prediction arena powered by live CoinGecko Onchain data. Instead of thin user-vs-user orderbooks where bets sit unfilled, every Single and Multi-Leg Combo locks real odds immediately against our onchain Solana House Liquidity Vault.',
                  style: TextStyle(
                    fontSize: isDesktop ? 15.5 : 14,
                    color: c.textSecondary,
                    height: 1.55,
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Architecture Quick-Facts Strip
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 12,
                  children: [
                    _factPill(c, 'SETTLEMENT', 'Onchain Solana Devnet + CoinGecko TWAP'),
                    _factPill(c, 'MODEL', 'Fixed-Odds vs. House Vault (up to 50x Combos)'),
                    _factPill(c, 'WALLETS', 'Privy Google/Email Embedded + Phantom / Solflare'),
                    _factPill(c, 'LP YIELD', 'Permissionless tLP Vault (80% of house edge)'),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 01. Sign In & Real Devnet SOL Wallet
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '01',
                tag: 'ONBOARDING & WALLETS',
                title: 'Sign in with Google, Email, or Phantom — get a real Solana wallet',
                summary:
                    'You never need to leave your browser or manually manage seed phrases to start trading. Signing in with Google or Email via Privy provisions a real non-custodial Solana Devnet wallet tied to your account, or you can connect Phantom / Solflare directly.',
                details: const [
                  _DetailPoint(
                    'Anonymous Trading Handle',
                    'New email/Google accounts receive a random trading handle (never exposing your Gmail name) that you can customize anytime from Profile.',
                  ),
                  _DetailPoint(
                    'Free Devnet SOL Faucet',
                    'Tap Request Faucet SOL from your account menu or Profile to claim test SOL on Solana Devnet. All bets and payouts execute real verifiable onchain transfers.',
                  ),
                  _DetailPoint(
                    'Session & Route Persistence',
                    'Your login session and active market route persist across refreshes and Google OAuth redirects so you return right to the market you were trading.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/01_signin.png',
                screenshotCaption: 'Mobile Sign-In sheet (Google, Email OTP, or Solana Wallet)',
              ),
              const SizedBox(height: 20),

              // 02. Live Markets & 6 Prediction Types
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '02',
                tag: '6 LIVE MARKET TYPES',
                title: 'Browse deduplicated Solana memecoins across 6 market formats',
                summary:
                    'Every market on tickr. is seeded and continuously priced from CoinGecko’s Solana Onchain API (live DEX pools across Raydium, Orca, Meteora, and PumpSwap). Every tab is strictly deduplicated so each token appears once cleanly.',
                details: const [
                  _DetailPoint(
                    'Up / Down (5m & 15m Singles)',
                    'Predict whether a memecoin closes above or below its round entry price. Green = Up / Yes / Buys; Red = Down / No / Sells.',
                  ),
                  _DetailPoint(
                    'Battles, Flow, Targets & Volume',
                    'Go beyond price direction: Head-to-Head % gain Battles (e.g. WIF vs BONK), 15m DEX Swap Flow (more Buys than Sells), 1h Price Breakout Targets, and 1h Volume Surges.',
                  ),
                  _DetailPoint(
                    'Instant Search & Filtering',
                    'Filter by All, Live, Up/Down, Battles, Flow, Targets, Top 10, Volume, or Verified liquidity pools — or search any Solana ticker or mint address.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/00_home.png',
                screenshotCaption: 'Live Singles feed with real-time price sparklines & fixed odds',
              ),
              const SizedBox(height: 20),

              // 03. Inside the Arena: TWAP Oracle, Review & Sign, Early Close
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '03',
                tag: 'ARENA & ANTI-MANIPULATION TWAP',
                title: 'Review & Sign every order — settled by Final-Window TWAP',
                summary:
                    'Tapping any market opens its full Trading Arena with live entry vs. spot price, real-time CoinGecko liquidity & token fundamentals, and a focused trade panel pinned at the bottom.',
                details: const [
                  _DetailPoint(
                    'Select-Then-Confirm Order Flow',
                    'Choose your direction (Up/Down), pick your SOL stake (0.1 / 0.5 / 1.0 SOL) to preview exact locked payout, then tap Review & Sign to confirm before any SOL leaves your wallet.',
                  ),
                  _DetailPoint(
                    'Final-Window TWAP Settlement',
                    'In the closing window of every round (highlighted as TWAP BAND on the chart), tickr. averages multiple live Solana DEX ticks instead of a single spot print — defeating last-second manipulation wicks.',
                  ),
                  _DetailPoint(
                    'Early Close Before TWAP Lock',
                    'Changed your mind mid-round? Active Single positions can be closed early before the TWAP lock window, returning 98% of your SOL stake directly from the House Vault.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/02_arena.png',
                screenshotCaption: 'Live WIF Up or Down 5m Arena with TWAP band & Review & Sign panel',
              ),
              const SizedBox(height: 20),

              // 04. Multi-Leg Combos up to 50x
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '04',
                tag: 'PARLAYS UP TO 50X',
                title: 'Stack 2 to 6 legs in the dedicated Combo Builder',
                summary:
                    'The Combo tab works like a real sportsbook parlay builder. Every Combo leg is strictly 1h or 24h+ (5m/15m rounds are Singles-only) so your legs never expire while you build your ticket.',
                details: const [
                  _DetailPoint(
                    'Tap Odds to Add · Tap Coin for All Props',
                    'Tapping any odds button toggles that leg straight into your floating Combo Slip. Tapping a coin row opens its dedicated Combo Markets view showing all 1h, 24h, 7d, and 30d props for that token.',
                  ),
                  _DetailPoint(
                    'Multiplicative Locked Payouts (Up to 50x)',
                    'Each leg’s odds lock at submission and multiply together (capped at 50x). You sign one single Devnet SOL transaction for the entire ticket.',
                  ),
                  _DetailPoint(
                    'Automatic Per-Leg Settlement',
                    'Track every leg live (✓ Won / ✕ Lost / • Open) inside the Bets tab. When all legs win, the House Vault automatically transfers your full SOL payout onchain.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/03_combo.jpg',
                screenshotCaption: 'Multi-leg Combo tab with live 50.00x floating slip builder',
              ),
              const SizedBox(height: 20),

              // 05. CoinGecko Top 10 Race & Quantitative Odds Engine
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '05',
                tag: 'COINGECKO TOP 10 & VAULT-SAFE ODDS',
                title: 'Quantitative dynamic odds built to protect both traders & the Vault',
                summary:
                    'The Top 10 tab tracks the top 100 Solana memecoins on CoinGecko across 24h, 7d, and 30d windows: Top 10 Defenders ("Stays Top 10?") vs. #11–#100 Challengers ("Breaks into Top 10?").',
                details: const [
                  _DetailPoint(
                    'Live #10 / #11 Market Cap Cutoff Math',
                    'Odds aren’t static guesses. Our OddsEngine computes the exact log-normal gap to the live CoinGecko #10 and #11 Market Cap cutoffs, scaled by realized tick volatility, 24h momentum, and 15m DEX buy/sell flow.',
                  ),
                  _DetailPoint(
                    'Heavy-Favorite Auto-Locks (<= 1.08x)',
                    'Entrenched Top 10 leaders on 24h (and distant challengers on No) automatically lock their obvious side so nobody can farm free vault payouts — keeping only real upset odds open.',
                  ),
                  _DetailPoint(
                    'Anti-Whale & Anti-Sybil Liability Caps',
                    'Every round enforces a wallet-agnostic net liability cap scaled directly to CoinGecko pool liquidity (0.35 SOL for < \$100K pools up to 10 SOL for >= \$2M pools) plus dynamic exposure shading.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/04_top10.jpg',
                screenshotCaption: 'CoinGecko Top 10 Race with ranked Defenders, Challengers & Locked sides',
              ),
              const SizedBox(height: 20),

              // 06. House Vault (tLP) & Onchain Leaderboard Auto-Copy
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '06',
                tag: 'HOUSE VAULT (tLP) & AUTO-COPY',
                title: 'Earn yield as a Vault LP or Auto-Copy top onchain traders',
                summary:
                    'Every user on the Leaderboard is a real onchain account — zero fake bots or seeded profiles. You can either copy the best predictors or become the house yourself by funding the shared SOL Liquidity Vault.',
                details: const [
                  _DetailPoint(
                    'Permissionless House Vault (tLP)',
                    'Open the Vault modal anytime from the header or menu to deposit SOL and mint tLP shares. LPs back fixed-odds Singles & Combos and earn 80% of the house edge as rounds settle (with an anti-frontrun withdrawal cooldown).',
                  ),
                  _DetailPoint(
                    'Transparent Onchain Rankings',
                    'Sort real traders by Net SOL P&L, Win Rate, or Copiers, and tap any trader card to inspect their live balance, equity curve, open positions, and closed history.',
                  ),
                  _DetailPoint(
                    '1-Tap Auto-Copy (5% Profit Share / 0% on Losses)',
                    'Tap the Copy icon on any trader card, set your SOL per call and daily cap, and mirror their future predictions automatically — paying 5% only on winning copies.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/05_leaderboard.png',
                screenshotCaption: 'Real onchain Leaderboard cards with Net SOL P&L & Auto-Copy',
              ),
              const SizedBox(height: 28),

              // Bottom Action Card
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
                          'Ready to try tickr. on Solana Devnet?',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Claim free test SOL, place a Single or 50x Combo, or back the House Vault.',
                          style: TextStyle(fontSize: 13, color: c.textSecondary),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton(
                          onPressed: () => showHouseVaultSheet(context, store: store),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.border),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Open House Vault',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: onOpenCombo,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.border),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Build a Combo',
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

  Widget _factPill(TailPulseColors c, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TailPulseTheme.mono(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: c.signalGreen,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: c.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _DetailPoint {
  const _DetailPoint(this.heading, this.description);
  final String heading;
  final String description;
}

class _ScreenshotSection extends StatelessWidget {
  const _ScreenshotSection({
    required this.isDesktop,
    required this.step,
    required this.tag,
    required this.title,
    required this.summary,
    required this.details,
    required this.screenshotAsset,
    required this.screenshotCaption,
    this.reverseOnDesktop = false,
  });

  final bool isDesktop;
  final String step;
  final String tag;
  final String title;
  final String summary;
  final List<_DetailPoint> details;
  final String screenshotAsset;
  final String screenshotCaption;
  final bool reverseOnDesktop;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;

    final copyCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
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
            const SizedBox(width: 10),
            Text(
              tag,
              style: TailPulseTheme.mono(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: c.textTertiary,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: isDesktop ? 22 : 19,
            fontWeight: FontWeight.w800,
            color: c.textPrimary,
            letterSpacing: -0.4,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          summary,
          style: TextStyle(
            fontSize: 13.5,
            color: c.textSecondary,
            height: 1.55,
          ),
        ),
        const SizedBox(height: 16),
        for (final pt in details)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.signalGreen,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pt.heading,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pt.description,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textSecondary,
                          height: 1.45,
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

    final phoneFrame = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: BoxConstraints(
            maxWidth: isDesktop ? 270 : 300,
          ),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: c.chrome,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: c.border.withValues(alpha: 0.7), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.asset(
              screenshotAsset,
              fit: BoxFit.fitWidth,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          screenshotCaption,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            color: c.textTertiary,
          ),
        ),
      ],
    );

    return Container(
      padding: EdgeInsets.all(isDesktop ? 28 : 18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: isDesktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: reverseOnDesktop
                  ? [
                      Expanded(flex: 4, child: Center(child: phoneFrame)),
                      const SizedBox(width: 32),
                      Expanded(flex: 6, child: copyCol),
                    ]
                  : [
                      Expanded(flex: 6, child: copyCol),
                      const SizedBox(width: 32),
                      Expanded(flex: 4, child: Center(child: phoneFrame)),
                    ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                copyCol,
                const SizedBox(height: 18),
                Center(child: phoneFrame),
              ],
            ),
    );
  }
}
