import 'package:flutter/material.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/house_vault_sheet.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/shared_components.dart';

/// Complete, deeply detailed full-page "How It Works" guide for tickr.
/// Showcases 13 real full-mobile screenshots covering every single screen,
/// market format, pricing safeguard, settlement rule, Combo flow, Leaderboard, and House Vault (tLP).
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
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 40),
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
                constraints: const BoxConstraints(maxWidth: 780),
                child: Text(
                  'tickr. is a fixed-odds Solana memecoin prediction arena powered by live CoinGecko Onchain API data. Instead of illiquid peer-to-peer orderbooks where bets on long-tail tokens go unfilled, every Single and Multi-Leg Combo locks real odds immediately against our onchain Solana House Liquidity Vault (tLP).',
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
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 14,
                  children: [
                    _factPill(c, 'NETWORK', 'Solana Devnet (Real Onchain Transfers)'),
                    _factPill(c, 'DATA ORACLE', 'CoinGecko Solana Onchain API + Final-Window TWAP'),
                    _factPill(c, 'PRICING MODEL', 'Fixed-Odds vs. House Vault (Up to 50x Combos)'),
                    _factPill(c, 'WALLETS', 'Privy Google/Email Embedded + Phantom / Solflare'),
                    _factPill(c, 'LIQUIDITY', 'Permissionless tLP Vault · 80% Edge to LPs'),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ── 01. SIGN IN & WALLETS ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '01',
                tag: 'ONBOARDING & WALLETS',
                title: 'Sign in with Google, Email, or Phantom — instant real Solana Devnet wallet',
                summary:
                    'Getting started takes under 10 seconds with zero seed-phrase friction. Choose Google OAuth or Email OTP via Privy to automatically generate a real non-custodial Solana Devnet wallet, or connect an existing Phantom / Solflare browser wallet.',
                details: const [
                  _DetailPoint(
                    'Privacy-First Anonymous Handles',
                    'Email and Google sign-ins never copy your real Gmail name — tickr. assigns a random trading handle (like sol_hawk_714) that you can edit anytime in your Profile.',
                  ),
                  _DetailPoint(
                    'Free Solana Devnet Faucet',
                    'Tap Request Faucet SOL inside your account menu or Profile to fund your wallet with test Devnet SOL. Every bet, early close, LP deposit, and payout executes a real verifiable Solana Devnet transaction.',
                  ),
                  _DetailPoint(
                    'Persistent Sessions & Deep Links',
                    'If you open a specific coin page and are prompted to sign in, tickr. saves your route across the Google OAuth redirect and returns you straight to that market.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/01_signin.jpg',
                screenshotCaption: 'Slide-up Sign-In sheet with Google, Email OTP, and Solana Wallet options',
              ),
              const SizedBox(height: 20),

              // ── 02. HOME FEED ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '02',
                tag: 'HOME DISCOVERY HUB',
                title: 'Home combines featured markets, Hot Combos, and Live Singles in one feed',
                summary:
                    'The Home tab gives you an instant pulse on Solana memecoins. Swipe through featured spotlights at the top, load a curated multi-leg Hot Combo in one tap, or jump straight into deduplicated Live Singles below.',
                details: const [
                  _DetailPoint(
                    'Swipeable Spotlight Carousel (Mobile) & 2-Column Hero (Desktop)',
                    'On mobile, swipe through live featured market cards and combo presets. On desktop, the 2-column hero pairs a full live spotlight chart with a House Vault banner, Build a Combo shortcut, and top-5 Hot Markets by 24h volume.',
                  ),
                  _DetailPoint(
                    '1-Tap Hot Combos',
                    'Pre-built multi-leg parlays (like Solana Alpha Trio and Top 10 Moonshot) pull strictly from open 1h/24h+ markets with zero locked legs — tap Load Slip to review and stake immediately.',
                  ),
                  _DetailPoint(
                    'Universal Category Strip & Search',
                    'Search any Solana memecoin by ticker, name, or mint address, or filter across All, Live, Up/Down, Battles, Flow, Targets, Top 10, Volume, and Verified.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/02_home.jpg',
                screenshotCaption: 'Home tab combining Hero Carousel, Hot Combos strip, and Live Singles',
              ),
              const SizedBox(height: 20),

              // ── 03. UP / DOWN MARKETS ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '03',
                tag: 'FAST SINGLES · 5M & 15M',
                title: 'Up / Down: fast 5-minute and 15-minute directional price rounds',
                summary:
                    'Predict whether a Solana memecoin’s final TWAP settlement price closes above (Up) or below (Down) its round entry price. Every card displays live CoinGecko spot price, % delta from entry, a live tick sparkline, and real-time fixed multipliers.',
                details: const [
                  _DetailPoint(
                    'Signal Green vs. Signal Red Visual Clarity',
                    'Uptrends and Up buttons glow Signal Green; downtrends and Down buttons turn crisp Signal Red so you can read momentum across dozens of coins in a glance.',
                  ),
                  _DetailPoint(
                    'Digital-Option Dynamic Odds',
                    'Odds start near 1.91x / 1.91x and shift every second using realized tick volatility from price history, remaining time, 15m DEX buy/sell flow, and 24h trend. Heavy late-round leaders auto-lock (<= 1.08x) to prevent last-second sniping.',
                  ),
                  _DetailPoint(
                    'Zero Duplicate Clutter',
                    'Every tab deduplicates by token symbol so each memecoin appears once cleanly in the grid — open a coin’s Arena to switch between its other active timeframes.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/03_updown.jpg',
                screenshotCaption: 'Up/Down Singles tab showing live 5m & 15m WIF, BONK, and POPCAT rounds',
              ),
              const SizedBox(height: 20),

              // ── 04. TRADING ARENA & TWAP ORACLE ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '04',
                tag: 'ARENA · TWAP ORACLE · EARLY CLOSE',
                title: 'Inside the Arena: live TWAP chart, Review & Sign, and Live Cash Out',
                summary:
                    'Tapping any market opens its dedicated Trading Arena. On mobile, the search bar, category strip, and bottom nav tuck away automatically so the live chart, token fundamentals, and pinned trade panel get maximum screen space.',
                details: const [
                  _DetailPoint(
                    'Select-Then-Confirm Order Flow (No Accidental Buys)',
                    'Pick your side (Up/Down), tap a SOL stake (0.1 / 0.5 / 1.0 SOL) to preview your exact locked payout, then tap Review & Sign to confirm before signing your Devnet transaction.',
                  ),
                  _DetailPoint(
                    'Final-Window TWAP Band (Anti-Manipulation Oracle)',
                    'The shaded TWAP BAND at the right edge of the chart averages multiple live Solana DEX price samples in the closing 30s–60s of each round — neutralizing single-block manipulation wicks.',
                  ),
                  _DetailPoint(
                    'Live Cash Out (Mark-to-Market)',
                    'Exit open Single positions anytime before the final TWAP window at live market value — priced dynamically from your real-time win probability minus a 6.5% House Vault spread. Lock in early profit when your pick is ahead, or salvage partial SOL if it turns against you (suspended if a position falls deeply out of the money).',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/13_arena.jpg',
                screenshotCaption: 'WIF Up or Down 5m Arena with Entry Price, TWAP Band, and Review & Sign panel',
              ),
              const SizedBox(height: 20),

              // ── 05. HEAD-TO-HEAD BATTLES ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '05',
                tag: 'TOKEN VS. TOKEN',
                title: 'Battles: head-to-head percentage gain matchups between rival memecoins',
                summary:
                    'Pit two Solana memecoins directly against each other (such as WIF vs BONK or JUP vs RAY). Whichever token posts the higher percentage gain over the round window wins — even if the broader market is red.',
                details: const [
                  _DetailPoint(
                    'Dual-Pool TWAP % Delta Settlement',
                    'Both tokens record their CoinGecko entry price at round open and settle via final-window TWAP percentage change, eliminating single-tick anomalies on either pool.',
                  ),
                  _DetailPoint(
                    'Relative Momentum Pricing',
                    'Battle odds dynamically weigh live round % lead, tick-history velocity, 15m DEX buy/sell imbalance, and 24h momentum across both coins.',
                  ),
                  _DetailPoint(
                    '15m Singles & 1h Combo Matchups',
                    'Trade fast 15m Battles as Singles, or stack 1h Battle matchups inside your Multi-Leg Combo Slip.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/04_battles.jpg',
                screenshotCaption: 'Head-to-Head Battles tab (WIF vs BONK 15m and JUP vs RAY 1h)',
              ),
              const SizedBox(height: 20),

              // ── 06. DEX SWAP FLOW ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '06',
                tag: 'ONCHAIN ORDER FLOW',
                title: 'Flow: predict whether onchain DEX Buys outnumber Sells',
                summary:
                    'Instead of predicting price, Flow markets let you trade raw Solana DEX activity straight from CoinGecko Onchain transaction feeds — predicting whether a token logs more buy swaps or sell swaps before the window closes.',
                details: const [
                  _DetailPoint(
                    'Live Onchain Swap Counters',
                    'Every Flow card streams real buy and sell counts (e.g. BONK 37 buys vs. 18 sells, AGENC 103 buys vs. 58 sells) alongside a live green/red split bar.',
                  ),
                  _DetailPoint(
                    'Bayesian Beta-Binomial Odds Pricing',
                    'Our OddsEngine shrinks early small-sample leads toward 50/50 so 3 buys vs. 1 sell doesn’t create wild odds, while high-volume leads near expiry tighten sharply to protect the Vault.',
                  ),
                  _DetailPoint(
                    '15m Singles & 1h Combo Flow Markets',
                    'Play rapid 15m Flow rounds as Singles or include 1h Flow markets as legs in your Combo Slip.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/05_flow.jpg',
                screenshotCaption: 'DEX Swap Flow tab tracking live onchain Buys vs. Sells across Solana pools',
              ),
              const SizedBox(height: 20),

              // ── 07. PRICE BREAKOUT TARGETS ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '07',
                tag: '1H BREAKOUT TARGETS',
                title: 'Targets: will a token break its 1-hour price goal?',
                summary:
                    'Targets challenge you to call whether a token touches or breaks a specific upside price level within 1 hour (such as SOL hitting \$60 or BROK breaking \$0.001238), settled from CoinGecko OHLCV 1m candle highs.',
                details: const [
                  _DetailPoint(
                    'Live Progress Bar Toward Goal',
                    'Each Target card displays the current spot price, exact Goal price, and a live horizontal progress bar showing how close the token is to breaking out.',
                  ),
                  _DetailPoint(
                    'Barrier-Touch Volatility Pricing',
                    'Odds factor the exact log-distance to the target, realized tick volatility scaled by remaining time, live buy-flow drift, and 24h momentum.',
                  ),
                  _DetailPoint(
                    'Automatic Target-Hit Locking',
                    'Once a token has already crossed its target price (or if a side drops to <= 1.08x), the obvious side immediately switches to Locked so nobody can snipe an already-decided breakout.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/06_targets.jpg',
                screenshotCaption: '1h Price Breakout Targets showing live goal progress and automatic side locks',
              ),
              const SizedBox(height: 20),

              // ── 08. COINGECKO TOP 10 RACE ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '08',
                tag: 'COINGECKO #1–#100 RANKINGS',
                title: 'Top 10 Race: Defenders stay Top 10 vs. Challengers break into Top 10',
                summary:
                    'Powered by CoinGecko’s Top 100 Solana memecoins, the Top 10 tab lets you bet across 24h, 7d, and 30d horizons on whether Top 10 Defenders (#1–#10) hold their crown or Challengers (#11–#100) surge into the Top 10.',
                details: const [
                  _DetailPoint(
                    'Live #10 / #11 Market Cap Cutoff Math',
                    'Instead of static guesses, OddsEngine measures every coin’s exact log-normal Market Cap gap against the live CoinGecko #10 and #11 cutoffs, divided by timeframe-scaled volatility.',
                  ),
                  _DetailPoint(
                    'Heavy-Favorite Auto-Locks Protect the Vault',
                    'Entrenched 24h Top 10 giants (like #1 TRUMP, #2 PENGU, #3 BONK, #4 WIF, #7 FARTCOIN) automatically lock Yes — blocking free farming while keeping high-payout upset No odds open.',
                  ),
                  _DetailPoint(
                    'Clean Single-Row Controls',
                    'Switch cleanly between 24h | 7d | 30d timeframes and All | Top 10 | #11+ filters with every token deduplicated once from #1 to #100.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/07_top10.jpg',
                screenshotCaption: 'Top 10 Race showing #1–#7 entrenched Defenders locked on Yes with upset No open',
              ),
              const SizedBox(height: 20),

              // ── 09. 1H VOLUME SURGES ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '09',
                tag: 'ONCHAIN VOLUME SURGES',
                title: 'Volume: bet on 1-hour DEX trading volume milestones',
                summary:
                    'Memecoin breakouts start with volume. Volume markets let you predict whether a token’s 1-hour onchain DEX trading volume crosses a live threshold (e.g. FARTCOIN > \$50K, BROK > \$100K) before the hourly clock expires.',
                details: const [
                  _DetailPoint(
                    'Live Hourly Volume Run-Rate Tracking',
                    'Each card tracks live 1h DEX volume against the target (e.g. \$62K / \$100K · 62%) straight from CoinGecko Onchain volume_usd.h1.',
                  ),
                  _DetailPoint(
                    'Velocity-Adjusted Odds',
                    'Odds blend current hourly pace, 24h baseline hourly run-rate, live 15m swap velocity, and remaining time — and lock Yes the instant the target is already surpassed.',
                  ),
                  _DetailPoint(
                    'Combo-Ready 1h Horizon',
                    'Because all Volume markets run on 1h windows, every Volume Surge market can also be stacked directly inside your Multi-Leg Combo Slip.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/08_volume.jpg',
                screenshotCaption: '1h Volume Surges tab tracking live DEX trading volume progress toward targets',
              ),
              const SizedBox(height: 20),

              // ── 10. VERIFIED LIQUIDITY GUARDRAILS ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '10',
                tag: 'ANTI-MANIPULATION GUARDRAILS',
                title: 'Verified Pools: deep CoinGecko liquidity & Sybil-proof liability caps',
                summary:
                    'Long-tail memecoins can be volatile, so tickr. builds liquidity defense directly into the engine. The Verified tab highlights high-liquidity Solana pools while every market enforces wallet-agnostic safety caps.',
                details: const [
                  _DetailPoint(
                    'Liquidity-Scaled Global Liability Caps',
                    'Every round enforces a global net liability cap scaled directly to CoinGecko’s live DEX pool liquidity (0.35 SOL for < \$100K pools up to 10.0 SOL for >= \$2M pools) — defeating both whales and multi-wallet Sybil attacks.',
                  ),
                  _DetailPoint(
                    'Dynamic Exposure Shading',
                    'As real SOL stakes pile onto one side across any number of wallets, OddsEngine automatically shortens the crowded side’s odds and lengthens the underdog side.',
                  ),
                  _DetailPoint(
                    'Liquidity-Adjusted House Margin',
                    'Thinner pools carry a tighter overround and late-round snipe protection in the final 25% of every round, keeping the House Vault solvent across all market conditions.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/09_verified.jpg',
                screenshotCaption: 'Verified deep-liquidity Solana markets with CoinGecko safety guardrails',
              ),
              const SizedBox(height: 20),

              // ── 11. MULTI-LEG COMBO BUILDER ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '11',
                tag: 'SPORTSBOOK PARLAY BUILDER · UP TO 50X',
                title: 'Combo: stack 2–6 legs across 1h & 24h+ markets in one ticket',
                summary:
                    'The Combo tab is a dedicated multi-leg accumulator builder. Every market in Combo is strictly 1h, 24h, 7d, or 30d (fast 5m/15m rounds stay in Singles) so your legs never expire while you assemble your parlay.',
                details: const [
                  _DetailPoint(
                    'Tap Odds to Add · Tap Any Coin Row for All Props (+N ›)',
                    'Tapping an odds button only toggles that pick into your Combo Slip — it never jumps away to a single-bet page. Tapping a coin row opens its dedicated Combo Markets view listing every 1h, 24h, 7d, and 30d prop for that coin.',
                  ),
                  _DetailPoint(
                    'One Stake, Multiplied Payouts (Up to 50x)',
                    'Once you pick 2–6 legs across any coins, open your floating Combo Slip (or desktop right-hand slip), choose your SOL stake, and sign one single Devnet transaction.',
                  ),
                  _DetailPoint(
                    'Live Leg-by-Leg Tracking in Bets',
                    'Watch each leg settle automatically (✓ Won / ✕ Lost / • Open) inside the Bets tab. When every leg hits, the House Vault transfers your full multiplied SOL payout automatically.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/10_combo.jpg',
                screenshotCaption: 'Combo tab listing 1h & 24h+ markets with +N prop drill-downs & locked heavy favorites',
              ),
              const SizedBox(height: 20),

              // ── 12. LEADERBOARD & AUTO-COPY ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                reverseOnDesktop: true,
                step: '12',
                tag: 'ONCHAIN RANKINGS & AUTO-COPY',
                title: 'Leaderboard: real onchain predictors & 1-tap Auto-Copy trading',
                summary:
                    'Every single profile on the Rank tab is a real onchain account — zero fake bots or hardcoded users. Sort predictors by Net SOL P&L, Win Rate, or Copiers, inspect their live stats, and mirror their calls automatically.',
                details: const [
                  _DetailPoint(
                    'Full Trader Inspection',
                    'Tap any leaderboard card to open that trader’s profile and inspect their live Solana balance, cumulative P&L curve, win rate, streak, and real open & closed positions.',
                  ),
                  _DetailPoint(
                    'Compact 1-Tap Copy Icon',
                    'Tap the Copy icon at the top-right of any trader card to configure Auto-Copy: set your fixed SOL stake per copied call and your max daily spend limit.',
                  ),
                  _DetailPoint(
                    'Aligned 5% Profit Share (0% on Losses)',
                    'You only share 5% of net profits when a copied call wins — and pay 0% on any losing call. Stop or adjust Auto-Copy anytime in one tap.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/11_leaderboard.jpg',
                screenshotCaption: 'Onchain Leaderboard with Net SOL / Win Rate / Copiers sorting & top-right Copy button',
              ),
              const SizedBox(height: 20),

              // ── 13. HOUSE LIQUIDITY VAULT (tLP) ──
              _ScreenshotSection(
                isDesktop: isDesktop,
                step: '13',
                tag: 'PERMISSIONLESS HOUSE VAULT · tLP',
                title: 'House Liquidity Vault: deposit SOL, mint tLP, and earn 80% of house edge',
                summary:
                    'On tickr., winners are paid instantly from the shared onchain House Liquidity Vault (81ux...4VxF) rather than waiting for thin counterparty pools. Anyone can become a Vault LP and earn yield from every settled Single and Combo.',
                details: const [
                  _DetailPoint(
                    'Deposit SOL & Mint tLP Shares',
                    'Open the House Vault from the desktop header or account menu, choose a SOL deposit amount (0.25 / 0.5 / 1 / 2 SOL), and mint proportional tLP vault shares onchain.',
                  ),
                  _DetailPoint(
                    '80% of House Edge Accrues to tLP Share Price',
                    'Every fixed-odds round bakes a silent house margin into locked odds. As rounds settle, net vault profits raise the SOL-per-tLP share price automatically — track your live LP Value and P&L anytime.',
                  ),
                  _DetailPoint(
                    'Anti-Frontrun Withdrawal Cooldown',
                    'Withdraw 25%, 50%, or 100% of your tLP back to SOL straight to your wallet after the anti-frontrun cooldown (60s on Devnet, 24h on Mainnet) so nobody can deposit/withdraw around an imminent settlement.',
                  ),
                ],
                screenshotAsset: 'assets/screenshots/12_vault.jpg',
                screenshotCaption: 'House Liquidity Vault modal showing live onchain SOL TVL, Share Price, and Deposit/Withdraw',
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
                          'Ready to trade on tickr.?',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Claim free Solana Devnet SOL, place a Single or 50x Combo, or back the House Vault.',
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
            Flexible(
              child: Text(
                tag,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TailPulseTheme.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: c.textTertiary,
                  letterSpacing: 0.5,
                ),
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
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: Text(
            screenshotCaption,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: c.textTertiary,
            ),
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
