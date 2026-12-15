import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../services/solana_web_bridge.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import '../widgets/combo_slip_sheet.dart';
import '../widgets/house_vault_sheet.dart';
import '../widgets/onboarding_sheets.dart';
import '../widgets/settlement_proof_sheet.dart';
import '../widgets/shared_components.dart';
import 'arena_screen.dart';
import 'bets_history_screen.dart';
import 'combo_screen.dart';
import 'how_it_works_screen.dart';
import 'leaderboard_screen.dart';
import 'markets_screen.dart';
import 'profile_screen.dart';
import 'trader_profile_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.store,
    this.routePath,
    this.onRouteChanged,
    this.onNavigateBack,
  });

  final TailPulseStore store;
  final String? routePath;
  final ValueChanged<String>? onRouteChanged;
  final VoidCallback? onNavigateBack;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  String _searchQuery = '';
  String _selectedCategory = 'All';
  String? _activeMarketId;
  LeaderboardEntry? _activeTrader;
  bool _showMobileNav = true;
  bool _resultModalOpen = false;

  static const _categories = [
    'All',
    'Live',
    'Up/Down',
    'Battles',
    'Flow',
    'Targets',
    'Top 10',
    'Volume',
    'Verified',
  ];

  @override
  void initState() {
    super.initState();
    _restoreInitialRoute();
    widget.store.addListener(_checkGlobalSettlementModals);
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.routePath != null && widget.routePath != oldWidget.routePath) {
      if (widget.routePath != _currentRoutePath()) {
        _applyHashState(widget.routePath!);
      }
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_checkGlobalSettlementModals);
    super.dispose();
  }

  void _restoreInitialRoute() {
    final saved = SolanaWebBridge.getStorage('tickr_return_route')?.trim() ?? '';
    if (saved.isNotEmpty) {
      SolanaWebBridge.removeStorage('tickr_return_route');
      _applyHashState(saved);
      final normalized = _currentRoutePath();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onRouteChanged?.call(normalized);
      });
      return;
    }
    if (widget.routePath != null && widget.routePath!.isNotEmpty) {
      _applyHashState(widget.routePath!);
      return;
    }
    final raw = SolanaWebBridge.getRouteHash().trim();
    if (raw.isNotEmpty) {
      _applyHashState(raw);
    }
  }

  void _goBackInApp() {
    if (widget.onNavigateBack != null) {
      widget.onNavigateBack!();
      return;
    }
    setState(() {
      _activeMarketId = null;
      _activeTrader = null;
      if (_selectedIndex == 6 || _selectedIndex == 5) {
        _selectedIndex = 0;
      }
      _showMobileNav = true;
    });
    _syncRouteHash();
  }

  void _checkGlobalSettlementModals() {
    if (_resultModalOpen || !mounted) return;
    final settledSingle = widget.store.pendingSingleResultModal;
    if (settledSingle != null) {
      _resultModalOpen = true;
      widget.store.clearPendingSingleResultModal();
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          _resultModalOpen = false;
          return;
        }
        await showSingleResultModal(
          context,
          bet: settledSingle,
          onPlayAgain: () => _openMarketArena(settledSingle.marketId),
        );
        _resultModalOpen = false;
      });
      return;
    }

    final settledCombo = widget.store.pendingComboResultModal;
    if (settledCombo != null) {
      _resultModalOpen = true;
      widget.store.clearPendingComboResultModal();
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          _resultModalOpen = false;
          return;
        }
        await showComboResultModal(context, combo: settledCombo);
        _resultModalOpen = false;
      });
    }
  }

  void _applyHashState(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '#' || trimmed == '#/' || trimmed == '/') {
      _selectedIndex = 0;
      _selectedCategory = 'All';
      _activeMarketId = null;
      _activeTrader = null;
      _showMobileNav = true;
      return;
    }
    final clean = trimmed.startsWith('#/')
        ? trimmed.substring(2)
        : (trimmed.startsWith('#')
            ? trimmed.substring(1)
            : (trimmed.startsWith('/') ? trimmed.substring(1) : trimmed));
    final parts = clean.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) {
      _selectedIndex = 0;
      _selectedCategory = 'All';
      _activeMarketId = null;
      _activeTrader = null;
      _showMobileNav = true;
      return;
    }

    _activeMarketId = null;
    _activeTrader = null;
    _showMobileNav = true;

    switch (parts[0]) {
      case 'home':
        _selectedIndex = 0;
        _selectedCategory = 'All';
        break;
      case 'singles':
        _selectedIndex = 1;
        _selectedCategory = 'All';
        if (parts.length > 1) {
          final cat = Uri.decodeComponent(parts[1]);
          if (_categories.contains(cat)) _selectedCategory = cat;
        }
        break;
      case 'combo':
        _selectedIndex = 2;
        _selectedCategory = 'All';
        if (parts.length > 1) {
          final cat = Uri.decodeComponent(parts[1]);
          if (_categories.contains(cat)) _selectedCategory = cat;
        }
        break;
      case 'bets':
        _selectedIndex = 3;
        break;
      case 'rank':
        _selectedIndex = 4;
        break;
      case 'profile':
        _selectedIndex = 5;
        break;
      case 'how-it-works':
        _selectedIndex = 6;
        break;
      case 'market':
        if (parts.length > 1) {
          _selectedIndex = 1;
          _activeMarketId = Uri.decodeComponent(parts[1]);
        }
        break;
      case 'trader':
        if (parts.length > 1) {
          final handle = Uri.decodeComponent(parts[1]);
          _selectedIndex = 4;
          for (final entry in widget.store.leaderboard) {
            if (entry.handle == handle) {
              _activeTrader = entry;
              break;
            }
          }
        }
        break;
    }
  }

  String _currentRoutePath() {
    if (_activeMarketId != null) {
      return '/market/${Uri.encodeComponent(_activeMarketId!)}';
    }
    if (_activeTrader != null) {
      return '/trader/${Uri.encodeComponent(_activeTrader!.handle)}';
    }
    switch (_selectedIndex) {
      case 0:
        return '/home';
      case 1:
        return _selectedCategory == 'All'
            ? '/singles'
            : '/singles/${Uri.encodeComponent(_selectedCategory)}';
      case 2:
        return _selectedCategory == 'All'
            ? '/combo'
            : '/combo/${Uri.encodeComponent(_selectedCategory)}';
      case 3:
        return '/bets';
      case 4:
        return '/rank';
      case 5:
        return '/profile';
      case 6:
        return '/how-it-works';
      default:
        return '/home';
    }
  }

  void _syncRouteHash() {
    final path = _currentRoutePath();
    if (widget.onRouteChanged != null) {
      widget.onRouteChanged!(path);
    } else {
      SolanaWebBridge.setRouteHash('#$path');
    }
  }

  void _selectTab(int index) {
    setState(() {
      _selectedIndex = index;
      _activeMarketId = null;
      _activeTrader = null;
      _showMobileNav = true;
      if (index == 0) {
        _selectedCategory = 'All';
        _searchQuery = '';
      }
    });
    _syncRouteHash();
  }

  bool _handleBodyScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0.0;
      if (notification.metrics.pixels <= 16) {
        if (!_showMobileNav) {
          setState(() => _showMobileNav = true);
        }
      } else if (delta > 6 && _showMobileNav) {
        setState(() => _showMobileNav = false);
      } else if (delta < -4 && !_showMobileNav) {
        setState(() => _showMobileNav = true);
      }
    }
    return false;
  }

  void _openMarketArena(String marketId) {
    setState(() {
      _activeMarketId = marketId;
      _activeTrader = null;
    });
    _syncRouteHash();
  }

  void _openTraderProfile(LeaderboardEntry trader) {
    setState(() {
      _activeTrader = trader;
      _activeMarketId = null;
    });
    _syncRouteHash();
  }

  void _onSearchChanged(String value) {
    setState(() {
      _searchQuery = value;
      if (value.isNotEmpty) {
        _selectedIndex = 0;
        _activeMarketId = null;
        _activeTrader = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;

    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final pages = [
          // 0: Dedicated Home combining Hero Slideshow + Hot Combos + Live Singles
          MarketsScreen(
            store: widget.store,
            searchQuery: _searchQuery,
            selectedFilter: _selectedCategory,
            isHomeMode: true,
            onResetFilters: () => setState(() {
              _searchQuery = '';
              _selectedCategory = 'All';
            }),
            onOpenMarket: _openMarketArena,
            onOpenComboTab: () => _selectTab(2),
            onOpenSinglesTab: () => _selectTab(1),
          ),
          // 1: Dedicated Singles Grid
          MarketsScreen(
            store: widget.store,
            searchQuery: _searchQuery,
            selectedFilter: _selectedCategory,
            isHomeMode: false,
            onResetFilters: () => setState(() {
              _searchQuery = '';
              _selectedCategory = 'All';
            }),
            onOpenMarket: _openMarketArena,
          ),
          // 2: Dedicated Combo Builder
          ComboScreen(
            store: widget.store,
            searchQuery: _searchQuery,
            selectedCategory: _selectedCategory,
          ),
          // 3: Bets & History
          BetsHistoryScreen(
            store: widget.store,
            onOpenMarket: _openMarketArena,
          ),
          // 4: Rank / Leaderboard
          LeaderboardScreen(
            store: widget.store,
            onOpenTrader: _openTraderProfile,
          ),
          // 5: My Profile
          ProfileScreen(store: widget.store),
          // 6: How It Works (dedicated full guide page)
          HowItWorksScreen(
            store: widget.store,
            onBackToMarkets: _goBackInApp,
            onOpenCombo: () => _selectTab(2),
          ),
        ];

        final bool onCategoryTab =
            (_selectedIndex == 0 || _selectedIndex == 1 || _selectedIndex == 2) &&
                _activeMarketId == null &&
                _activeTrader == null;

        final Widget activeBody;
        if (_activeMarketId != null) {
          activeBody = ArenaScreen(
            key: ValueKey(_activeMarketId),
            store: widget.store,
            marketId: _activeMarketId!,
            embedded: true,
            onBack: _goBackInApp,
            onSelectMarket: _openMarketArena,
          );
        } else if (_activeTrader != null) {
          activeBody = TraderProfileScreen(
            key: ValueKey(_activeTrader!.handle),
            store: widget.store,
            predictor: _activeTrader!,
            embedded: true,
            onBack: _goBackInApp,
          );
        } else {
          activeBody = pages[_selectedIndex];
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 980;
            final isMobile = constraints.maxWidth < 820;
            final hideMobileArenaChrome =
                isMobile && (_activeMarketId != null || _selectedIndex == 6);

            return Scaffold(
              body: SafeArea(
                top: false,
                child: Column(
                  children: [
                    // Tier 1: Polymarket-style Main Header Bar (matches bottom nav chrome).
                    Container(
                      color: c.chrome,
                      padding: EdgeInsets.fromLTRB(
                        isDesktop ? 24 : 14,
                        MediaQuery.paddingOf(context).top + 10,
                        isDesktop ? 24 : 14,
                        10,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1320),
                          child: Row(
                            children: [
                              // Brand Logo + Wordmark.
                              InkWell(
                                onTap: () => _selectTab(0),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const TickrLogo(size: 26),
                                      const SizedBox(width: 8),
                                      Text.rich(
                                        TextSpan(
                                          style: TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w700,
                                            color: c.textPrimary,
                                            letterSpacing: -0.5,
                                          ),
                                          children: [
                                            const TextSpan(text: 'tickr'),
                                            TextSpan(
                                              text: '.',
                                              style: TextStyle(color: c.signalGreen),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: c.signalGreenTint,
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          'DEVNET',
                                          style: TailPulseTheme.mono(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: c.signalGreen,
                                            letterSpacing: 0.4,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // Desktop Top Nav links (like "Predict | Perps").
                              if (!isMobile) ...[
                                Container(
                                  height: 18,
                                  width: 1,
                                  margin: const EdgeInsets.symmetric(horizontal: 10),
                                  color: c.border,
                                ),
                                _HeaderNavLink(
                                  label: 'Home',
                                  selected: _selectedIndex == 0 &&
                                      _activeMarketId == null &&
                                      _activeTrader == null,
                                  onTap: () => _selectTab(0),
                                ),
                                const SizedBox(width: 10),
                                _HeaderNavLink(
                                  label: 'Singles',
                                  selected: (_selectedIndex == 1 && _activeTrader == null) ||
                                      _activeMarketId != null,
                                  onTap: () => _selectTab(1),
                                ),
                                const SizedBox(width: 10),
                                _HeaderNavLink(
                                  label: widget.store.comboSlip.isNotEmpty
                                      ? 'Combo (${widget.store.comboSlip.length})'
                                      : 'Combo',
                                  selected: _selectedIndex == 2 &&
                                      _activeMarketId == null &&
                                      _activeTrader == null,
                                  onTap: () => _selectTab(2),
                                ),
                                const SizedBox(width: 10),
                                _HeaderNavLink(
                                  label: widget.store.activeBets.isNotEmpty
                                      ? 'Bets (${widget.store.activeBets.length})'
                                      : 'Bets',
                                  selected: _selectedIndex == 3 &&
                                      _activeMarketId == null &&
                                      _activeTrader == null,
                                  onTap: () => _selectTab(3),
                                ),
                                const SizedBox(width: 10),
                                _HeaderNavLink(
                                  label: 'Rank',
                                  selected: (_selectedIndex == 4 && _activeMarketId == null) ||
                                      _activeTrader != null,
                                  onTap: () => _selectTab(4),
                                ),
                              ],

                              // Center Search Bar (Desktop / Tablet).
                              if (isDesktop) ...[
                                const SizedBox(width: 24),
                                Expanded(
                                  child: Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 420),
                                      child: _HeaderSearchField(
                                        onChanged: _onSearchChanged,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 20),
                              ] else
                                const Spacer(),

                              // Right Actions: Vault (LP) + ⓘ How it works (desktop only) + Auth / Avatar.
                              if (isDesktop) ...[
                                InkWell(
                                  onTap: () => showHouseVaultSheet(
                                    context,
                                    store: widget.store,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                  child: Container(
                                    height: 34,
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    decoration: BoxDecoration(
                                      color: c.subtle,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: c.border),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.account_balance_outlined,
                                          size: 15,
                                          color: c.textPrimary,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Vault',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: c.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                TextButton.icon(
                                  onPressed: () => _selectTab(6),
                                  icon: Icon(
                                    Icons.info_outline,
                                    size: 16,
                                    color: _selectedIndex == 6 ? c.signalGreen : c.textSecondary,
                                  ),
                                  label: Text(
                                    'How it works',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: _selectedIndex == 6 ? FontWeight.w700 : FontWeight.w600,
                                      color: _selectedIndex == 6 ? c.signalGreen : c.textPrimary,
                                    ),
                                  ),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],

                              if (widget.store.isSignedIn) ...[
                                if (!isMobile) ...[
                                  BalancePill(
                                    balanceSol: widget.store.balanceSol,
                                    isDevnet: widget.store.isDevnetLinked,
                                    onTap: () => _selectTab(5),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                PopupMenuButton<String>(
                                  tooltip: '${widget.store.handle} · Account menu',
                                  position: PopupMenuPosition.under,
                                  offset: const Offset(0, 8),
                                  elevation: 12,
                                  color: c.card,
                                  surfaceTintColor: Colors.transparent,
                                  padding: EdgeInsets.zero,
                                  menuPadding: const EdgeInsets.symmetric(vertical: 6),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: BorderSide(color: c.border),
                                  ),
                                  onSelected: (action) {
                                    switch (action) {
                                      case 'profile':
                                        _selectTab(5);
                                        break;
                                      case 'vault':
                                        showHouseVaultSheet(
                                          context,
                                          store: widget.store,
                                        );
                                        break;
                                      case 'faucet':
                                        widget.store.requestDevnetAirdrop(amountSol: 2.0);
                                        break;
                                      case 'how':
                                        _selectTab(6);
                                        break;
                                      case 'signout':
                                        widget.store.signOut();
                                        if (_selectedIndex == 5) {
                                          setState(() => _selectedIndex = 0);
                                        }
                                        break;
                                    }
                                  },
                                  itemBuilder: (ctx) {
                                    final isDark =
                                        Theme.of(ctx).brightness == Brightness.dark;
                                    final signOutRed = isDark
                                        ? const Color(0xFFEF4444)
                                        : const Color(0xFFDC2626);
                                    return [
                                      PopupMenuItem<String>(
                                        enabled: false,
                                        height: 52,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              widget.store.handle,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: c.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${widget.store.balanceSol.toStringAsFixed(2)} SOL · ${widget.store.shortWalletAddress}',
                                              style: TailPulseTheme.mono(
                                                fontSize: 11,
                                                color: c.signalGreen,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'profile',
                                        height: 42,
                                        child: Row(
                                          children: [
                                            Icon(LucideIcons.user,
                                                size: 16, color: c.textSecondary),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Profile',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                                color: c.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'vault',
                                        height: 42,
                                        child: Row(
                                          children: [
                                            Icon(Icons.account_balance_outlined,
                                                size: 16, color: c.textPrimary),
                                            const SizedBox(width: 10),
                                            Text(
                                              'House Vault (LP)',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                                color: c.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'faucet',
                                        height: 42,
                                        child: Row(
                                          children: [
                                            Icon(LucideIcons.zap,
                                                size: 16, color: c.signalGreen),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Request Faucet SOL',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                                color: c.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'how',
                                        height: 42,
                                        child: Row(
                                          children: [
                                            Icon(LucideIcons.info,
                                                size: 16, color: c.textSecondary),
                                            const SizedBox(width: 10),
                                            Text(
                                              'How it works',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                                color: c.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'signout',
                                        height: 42,
                                        child: Row(
                                          children: [
                                            Icon(LucideIcons.logOut,
                                                size: 16, color: signOutRed),
                                            const SizedBox(width: 10),
                                            Text(
                                              'Sign out',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: signOutRed,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ];
                                  },
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      border: _selectedIndex == 3
                                          ? Border.all(
                                              color: c.signalGreen,
                                              width: 1.5,
                                            )
                                          : null,
                                    ),
                                    child: SolanaIdenticon(
                                      seed: widget.store.connectedWallet ?? 'tailpulse',
                                      size: 38,
                                      borderRadius: 10,
                                      padding: 5,
                                    ),
                                  ),
                                ),
                              ] else ...[
                                if (isDesktop) ...[
                                  OutlinedButton(
                                    onPressed: () => showSignInModal(
                                      context,
                                      store: widget.store,
                                      actionContext: 'Log in to tickr',
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: c.textPrimary,
                                      side: BorderSide(color: c.border),
                                      minimumSize: const Size(44, 38),
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: const Text(
                                      'Log in',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                FilledButton(
                                  onPressed: () => showSignInModal(
                                    context,
                                    store: widget.store,
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: c.signalGreen,
                                    foregroundColor: c.onSignalGreen,
                                    minimumSize: const Size(44, 38),
                                    padding: const EdgeInsets.symmetric(horizontal: 15),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  child: const Text(
                                    'Sign up',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                // Clean two-bar menu button when logged out.
                                const SizedBox(width: 4),
                                PopupMenuButton<String>(
                                  tooltip: 'Menu',
                                  position: PopupMenuPosition.under,
                                  offset: const Offset(0, 8),
                                  elevation: 12,
                                  color: c.card,
                                  surfaceTintColor: Colors.transparent,
                                  menuPadding: const EdgeInsets.symmetric(vertical: 6),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: BorderSide(color: c.border),
                                  ),
                                  icon: Icon(
                                    Icons.drag_handle_rounded,
                                    color: c.textSecondary,
                                    size: 22,
                                  ),
                                  onSelected: (action) {
                                    if (action == 'how') {
                                      _selectTab(6);
                                    } else if (action == 'signup') {
                                      showSignInModal(context, store: widget.store);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'how',
                                      height: 42,
                                      child: Row(
                                        children: [
                                          Icon(LucideIcons.info,
                                              size: 16, color: c.textSecondary),
                                          const SizedBox(width: 10),
                                          Text(
                                            'How it works',
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'signup',
                                      height: 42,
                                      child: Row(
                                        children: [
                                          Icon(LucideIcons.wallet,
                                              size: 16, color: c.signalGreen),
                                          const SizedBox(width: 10),
                                          Text(
                                            'Sign in · Devnet SOL',
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Mobile/Narrow Search Bar (hidden inside Arena on mobile; auto-hides on scroll down).
                    if (!isDesktop && !hideMobileArenaChrome)
                      ClipRect(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          height: (!isMobile || _showMobileNav) ? 48 : 0,
                          child: OverflowBox(
                            alignment: Alignment.bottomCenter,
                            minHeight: 48,
                            maxHeight: 48,
                            child: Container(
                              color: c.chrome,
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                              child: _HeaderSearchField(onChanged: _onSearchChanged),
                            ),
                          ),
                        ),
                      ),

                    // Tier 2: Horizontal Category Strip (hidden inside Arena on mobile; auto-hides on scroll down).
                    if (!hideMobileArenaChrome)
                      ClipRect(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        height: (!isMobile || _showMobileNav) ? 41 : 0,
                        child: OverflowBox(
                          alignment: Alignment.bottomCenter,
                          minHeight: 41,
                          maxHeight: 41,
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              color: c.chrome,
                              border: Border(bottom: BorderSide(color: c.border)),
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: isDesktop ? 24 : 14,
                            ),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 1320),
                                child: SizedBox(
                                  height: 40,
                                  child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _categories.length,
                              separatorBuilder: (_, index) {
                                if (index == 1) {
                                  return Container(
                                    width: 1,
                                    height: 14,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 13,
                                    ),
                                    color: c.border,
                                  );
                                }
                                return const SizedBox(width: 18);
                              },
                              itemBuilder: (context, index) {
                                final label = _categories[index];
                                final selected =
                                    onCategoryTab && _selectedCategory == label;
                                final isLive = label == 'Live';
                                return InkWell(
                                  onTap: () {
                                    setState(() {
                                      _selectedCategory = label;
                                      if (_selectedIndex == 2) {
                                        // Stay in Combo when filtering inside Combo tab.
                                      } else if (label != 'All') {
                                        // Switch from Home (or Bets/Rank/Profile) to Singles when picking a category.
                                        _selectedIndex = 1;
                                      } else if (_selectedIndex > 2) {
                                        _selectedIndex = 0;
                                      }
                                      _activeMarketId = null;
                                      _activeTrader = null;
                                    });
                                    _syncRouteHash();
                                  },
                                  borderRadius: BorderRadius.circular(6),
                                  child: Container(
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.symmetric(horizontal: 2),
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: selected
                                              ? c.textPrimary
                                              : Colors.transparent,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isLive) ...[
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
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: selected
                                                ? c.textPrimary
                                                : c.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Main Content Body.
                    Expanded(
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _handleBodyScroll,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1320),
                            child: activeBody,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              floatingActionButton: (widget.store.comboSlip.isEmpty ||
                      (isDesktop && _selectedIndex == 2 && _activeMarketId == null))
                  ? null
                  : FloatingActionButton.extended(
                      onPressed: () => showComboSlipSheet(context, store: widget.store),
                      backgroundColor: c.signalGreen,
                      foregroundColor: c.onSignalGreen,
                      elevation: 4,
                      icon: Icon(LucideIcons.layers, size: 16, color: c.onSignalGreen),
                      label: Text(
                        'Combo (${widget.store.comboSlip.length}) · ${widget.store.comboSlipTotalOdds.toStringAsFixed(2)}x',
                        style: TailPulseTheme.mono(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: c.onSignalGreen,
                        ),
                      ),
                    ),
              bottomNavigationBar: (isMobile && !hideMobileArenaChrome)
                  ? _CompactAutoHideMobileNav(
                      visible: _showMobileNav,
                      selectedIndex: _selectedIndex > 4 ? 0 : _selectedIndex,
                      comboCount: widget.store.comboSlip.length,
                      activeBetCount: widget.store.activeBets.length,
                      onSelect: _selectTab,
                    )
                  : null,
            );
          },
        );
      },
    );
  }
}

class _CompactAutoHideMobileNav extends StatelessWidget {
  const _CompactAutoHideMobileNav({
    required this.visible,
    required this.selectedIndex,
    required this.comboCount,
    required this.activeBetCount,
    required this.onSelect,
  });

  final bool visible;
  final int selectedIndex;
  final int comboCount;
  final int activeBetCount;
  final ValueChanged<int> onSelect;

  static const double _barHeight = 54.0;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final fullHeight = _barHeight + bottomInset;

    return ClipRect(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        height: visible ? fullHeight : 0,
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: fullHeight,
          maxHeight: fullHeight,
          child: Container(
            padding: EdgeInsets.only(bottom: bottomInset),
            decoration: BoxDecoration(
              color: c.chrome,
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: SizedBox(
              height: _barHeight,
              child: Row(
                children: [
                  _item(
                    c,
                    index: 0,
                    icon: LucideIcons.house,
                    selectedIcon: LucideIcons.house,
                    label: 'Home',
                  ),
                  _item(
                    c,
                    index: 1,
                    icon: Icons.show_chart_outlined,
                    selectedIcon: Icons.show_chart,
                    label: 'Singles',
                  ),
                  _item(
                    c,
                    index: 2,
                    icon: LucideIcons.layers,
                    selectedIcon: LucideIcons.layers,
                    label: 'Combo',
                    badgeCount: comboCount,
                  ),
                  _item(
                    c,
                    index: 3,
                    icon: Icons.receipt_long_outlined,
                    selectedIcon: Icons.receipt_long,
                    label: 'Bets',
                    badgeCount: activeBetCount,
                  ),
                  _item(
                    c,
                    index: 4,
                    icon: Icons.leaderboard_outlined,
                    selectedIcon: Icons.leaderboard,
                    label: 'Rank',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(
    TailPulseColors c, {
    required int index,
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    int badgeCount = 0,
  }) {
    final selected = selectedIndex == index;
    final iconWidget = Icon(
      selected ? selectedIcon : icon,
      size: 19,
      color: selected ? c.textPrimary : c.textTertiary,
    );

    return Expanded(
      child: InkWell(
        onTap: () => onSelect(index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                color: selected ? c.subtle : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: badgeCount > 0
                  ? Badge(
                      backgroundColor: c.signalGreen,
                      textColor: c.onSignalGreen,
                      label: Text('$badgeCount'),
                      child: iconWidget,
                    )
                  : iconWidget,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? c.textPrimary : c.textTertiary,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderNavLink extends StatelessWidget {
  const _HeaderNavLink({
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? c.textPrimary : c.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _HeaderSearchField extends StatelessWidget {
  const _HeaderSearchField({required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return SizedBox(
      height: 40,
      child: TextField(
        onChanged: onChanged,
        style: TextStyle(fontSize: 14, color: c.textPrimary),
        decoration: InputDecoration(
          hintText: 'Search Solana memecoins...',
          hintStyle: TextStyle(fontSize: 14, color: c.textTertiary),
          prefixIcon: Icon(Icons.search, color: c.textSecondary, size: 18),
          suffixIcon: Padding(
            padding: const EdgeInsets.all(8),
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.subtle,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: c.border),
              ),
              child: Text(
                '/',
                style: TailPulseTheme.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: c.textSecondary,
                ),
              ),
            ),
          ),
          filled: true,
          fillColor: c.subtle,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: c.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: c.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: c.textPrimary),
          ),
        ),
      ),
    );
  }
}
