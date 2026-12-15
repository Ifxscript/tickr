import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import 'onboarding_sheets.dart';
import 'shared_components.dart';

/// Permissionless Whale / LP House Liquidity Vault Sheet (tLP).
/// Lets any user deposit real Solana Devnet SOL into the tickr. House Vault to back
/// fixed-odds Singles & Combos and earn 80% of the ~4.5% house edge in real SOL.
Future<void> showHouseVaultSheet(
  BuildContext context, {
  required TailPulseStore store,
}) {
  final isDesktop = MediaQuery.sizeOf(context).width >= 680;
  if (isDesktop) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: _HouseVaultSheet(store: store, isDialog: true),
      ),
    );
  }
  return withMobileSheetChrome<void>(
    context,
    () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _HouseVaultSheet(store: store, isDialog: false),
    ),
  );
}

class _HouseVaultSheet extends StatefulWidget {
  const _HouseVaultSheet({required this.store, required this.isDialog});
  final TailPulseStore store;
  final bool isDialog;

  @override
  State<_HouseVaultSheet> createState() => _HouseVaultSheetState();
}

class _HouseVaultSheetState extends State<_HouseVaultSheet> {
  Map<String, dynamic>? _stats;
  bool _loading = true;
  bool _submitting = false;
  int _tab = 0; // 0 = Deposit, 1 = Withdraw
  double _depositAmt = 0.5;
  double _withdrawFrac = 1.0;
  String? _error;

  static const _depositOptions = [0.25, 0.5, 1.0, 2.0];
  static const _withdrawOptions = [0.25, 0.5, 1.0];

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final s = await widget.store.fetchHouseVaultStats();
    if (!mounted) return;
    setState(() {
      _stats = s;
      _loading = false;
    });
  }

  Future<void> _handleSubmit() async {
    if (!widget.store.isSignedIn) {
      final ok = await showSignInModal(
        context,
        store: widget.store,
        actionContext: 'Sign in to fund the tickr. House Vault',
      );
      if (!ok || !mounted) return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final err = _tab == 0
        ? await widget.store.depositToHouseVault(_depositAmt)
        : await widget.store.withdrawFromHouseVault(_withdrawFrac);

    if (!mounted) return;
    if (err != null) {
      setState(() {
        _submitting = false;
        _error = err;
      });
    } else {
      await _loadStats();
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tab == 0
                ? 'Deposited ${_depositAmt.toStringAsFixed(2)} SOL into House Vault & minted tLP!'
                : 'Withdrew SOL from House Vault back to your wallet!',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final tvl = (_stats?['vaultTvlSol'] as num?)?.toDouble() ?? 0.0;
    final sharePrice = (_stats?['solPerShare'] as num?)?.toDouble() ?? 1.0;
    final lpCount = (_stats?['lpCount'] as num?)?.toInt() ?? 0;
    final userShares = (_stats?['userShares'] as num?)?.toDouble() ?? 0.0;
    final userDeposited = (_stats?['userDepositedSol'] as num?)?.toDouble() ?? 0.0;
    final userVal = (_stats?['userValueSol'] as num?)?.toDouble() ?? 0.0;
    final userPnl = (_stats?['userPnlSol'] as num?)?.toDouble() ?? 0.0;
    final userPnlPct = (_stats?['userPnlPct'] as num?)?.toDouble() ??
        (userDeposited > 0.0001 ? (userPnl / userDeposited) * 100.0 : 0.0);
    final userPoolSharePct = (_stats?['userPoolSharePct'] as num?)?.toDouble() ?? 0.0;
    final hasPosition = userShares > 0.0001 || userDeposited > 0.0001;
    final pnlColor = userPnl > 0.00005
        ? c.signalGreen
        : (userPnl < -0.00005 ? c.signalRed : c.textSecondary);
    final pnlBg = userPnl > 0.00005
        ? c.signalGreenTint
        : (userPnl < -0.00005 ? c.signalRedTint : c.subtle);
    final cooldown = (_stats?['cooldownSecondsRemaining'] as num?)?.toInt() ?? 0;
    final vaultAddr = (_stats?['vaultAddress'] as String?) ?? '';
    final shortVault = vaultAddr.length >= 10
        ? '${vaultAddr.substring(0, 4)}...${vaultAddr.substring(vaultAddr.length - 4)}'
        : vaultAddr;

    final card = Container(
      constraints: BoxConstraints(maxWidth: widget.isDialog ? 480 : 460),
      margin: EdgeInsets.zero,
      padding: EdgeInsets.fromLTRB(
        widget.isDialog ? 24 : 20,
        widget.isDialog ? 22 : 16,
        widget.isDialog ? 24 : 20,
        widget.isDialog ? 24 : 20,
      ),
      decoration: BoxDecoration(
        color: widget.isDialog ? c.card : c.chrome,
        borderRadius: widget.isDialog
            ? BorderRadius.circular(20)
            : const BorderRadius.vertical(top: Radius.circular(24)),
        border: widget.isDialog ? Border.all(color: c.border) : null,
        boxShadow: widget.isDialog
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ]
            : null,
      ),
      child: SingleChildScrollView(
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: c.subtle,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.border),
                        ),
                        child: Icon(
                          Icons.account_balance_outlined,
                          size: 18,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'House Liquidity Vault',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            GestureDetector(
                              onTap: () {
                                if (vaultAddr.isNotEmpty) {
                                  Clipboard.setData(ClipboardData(text: vaultAddr));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Vault address copied'),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Vault $shortVault',
                                    style: TailPulseTheme.mono(
                                      fontSize: 11.5,
                                      color: c.textTertiary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.copy_rounded, size: 11, color: c.textTertiary),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: c.subtle,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.border),
                          ),
                          child: Icon(Icons.close_rounded, size: 16, color: c.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Hero TVL
                  Text(
                    '${tvl.toStringAsFixed(2)} SOL',
                    style: TailPulseTheme.mono(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                      letterSpacing: -0.9,
                    ),
                  ),
                  Text(
                    'Live onchain House TVL · LPs earn 80% of house edge',
                    style: TextStyle(fontSize: 12, color: c.textSecondary),
                  ),
                  const SizedBox(height: 14),

                  // Hairline 3-column Vault overview strip
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: Border.symmetric(
                        horizontal: BorderSide(color: c.border.withValues(alpha: 0.6)),
                      ),
                    ),
                    child: Row(
                      children: [
                        _metric(c, 'SHARE PRICE', '${sharePrice.toStringAsFixed(3)} SOL'),
                        _vDiv(c),
                        _metric(c, 'ACTIVE LPS', '$lpCount'),
                        _vDiv(c),
                        _metric(
                          c,
                          'YOUR SHARE',
                          hasPosition ? '${userPoolSharePct.toStringAsFixed(1)}%' : '0.0%',
                          green: hasPosition,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Dedicated Your Vault Performance Card (Invested / Value / Profit or Loss)
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: widget.isDialog ? c.subtle : c.card,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'YOUR VAULT POSITION',
                              style: TailPulseTheme.mono(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: c.textTertiary,
                                letterSpacing: 0.6,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: pnlBg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                !hasPosition
                                    ? 'NOT INVESTED'
                                    : (userPnl > 0.00005
                                        ? 'PROFIT ${userPnlPct >= 0 ? '+' : ''}${userPnlPct.toStringAsFixed(1)}%'
                                        : (userPnl < -0.00005
                                            ? 'LOSS ${userPnlPct.toStringAsFixed(1)}%'
                                            : 'EVEN 0.0%')),
                                style: TailPulseTheme.mono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: pnlColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'INVESTED',
                                    style: TailPulseTheme.mono(fontSize: 9.5, color: c.textTertiary),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${userDeposited.toStringAsFixed(3)} SOL',
                                    style: TailPulseTheme.mono(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Text(
                                    'CURRENT VALUE',
                                    style: TailPulseTheme.mono(fontSize: 9.5, color: c.textTertiary),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${userVal.toStringAsFixed(3)} SOL',
                                    style: TailPulseTheme.mono(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    userPnl < -0.00005 ? 'LOSS' : 'PROFIT / P&L',
                                    style: TailPulseTheme.mono(fontSize: 9.5, color: c.textTertiary),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${userPnl >= 0 ? '+' : ''}${userPnl.toStringAsFixed(3)} SOL',
                                    style: TailPulseTheme.mono(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w900,
                                      color: pnlColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (hasPosition) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Holding ${userShares.toStringAsFixed(3)} tLP shares · Auto-compounds as rounds settle',
                            style: TailPulseTheme.mono(fontSize: 10.5, color: c.textTertiary),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Deposit | Withdraw capsule toggle
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: c.subtle,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _tab = 0;
                              _error = null;
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                color: _tab == 0 ? c.card : Colors.transparent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Center(
                                child: Text(
                                  'Deposit SOL',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: _tab == 0 ? FontWeight.w700 : FontWeight.w500,
                                    color: _tab == 0 ? c.textPrimary : c.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _tab = 1;
                              _error = null;
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                color: _tab == 1 ? c.card : Colors.transparent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Center(
                                child: Text(
                                  'Withdraw',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: _tab == 1 ? FontWeight.w700 : FontWeight.w500,
                                    color: _tab == 1 ? c.textPrimary : c.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (_tab == 0)
                    Row(
                      children: _depositOptions.map((amt) {
                        final sel = (_depositAmt - amt).abs() < 1e-6;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: amt == _depositOptions.last ? 0 : 6),
                            child: InkWell(
                              onTap: () => setState(() => _depositAmt = amt),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                decoration: BoxDecoration(
                                  color: sel ? c.signalGreenTint : c.canvas,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: sel ? c.signalGreen : c.border,
                                    width: sel ? 1.5 : 1,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    '$amt SOL',
                                    style: TailPulseTheme.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    )
                  else
                    Row(
                      children: _withdrawOptions.map((frac) {
                        final sel = (_withdrawFrac - frac).abs() < 1e-6;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: frac == _withdrawOptions.last ? 0 : 6),
                            child: InkWell(
                              onTap: () => setState(() => _withdrawFrac = frac),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                decoration: BoxDecoration(
                                  color: sel ? c.signalGreenTint : c.canvas,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: sel ? c.signalGreen : c.border,
                                    width: sel ? 1.5 : 1,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    '${(frac * 100).round()}%',
                                    style: TailPulseTheme.mono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                  if (_tab == 1 && cooldown > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Anti-frontrun cooldown: ${cooldown}s remaining (24h on Mainnet).',
                      style: TextStyle(fontSize: 11.5, color: c.textTertiary),
                    ),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444)),
                    ),
                  ],
                  const SizedBox(height: 14),

                  SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: _submitting ? null : _handleSubmit,
                      style: FilledButton.styleFrom(
                        backgroundColor: c.signalGreen,
                        foregroundColor: c.onSignalGreen,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      child: _submitting
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: c.onSignalGreen,
                              ),
                            )
                          : Text(
                              _tab == 0
                                  ? 'Deposit ${_depositAmt.toStringAsFixed(2)} SOL · Mint tLP'
                                  : 'Withdraw ${(userVal * _withdrawFrac).toStringAsFixed(3)} SOL',
                              style: TailPulseTheme.mono(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: c.onSignalGreen,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
      ),
    );

    return widget.isDialog ? card : SafeArea(top: false, child: card);
  }

  Widget _metric(TailPulseColors c, String label, String value, {bool green = false}) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TailPulseTheme.mono(fontSize: 9.5, color: c.textTertiary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TailPulseTheme.mono(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: green ? c.signalGreen : c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _vDiv(TailPulseColors c) {
    return Container(
      width: 1,
      height: 24,
      color: c.border.withValues(alpha: 0.6),
    );
  }
}
