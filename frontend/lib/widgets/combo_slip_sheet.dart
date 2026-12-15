import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../models/market_models.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import 'onboarding_sheets.dart';
import 'shared_components.dart';

Future<void> showComboSlipSheet(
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
        child: _ComboSlipSheet(store: store, isDialog: true),
      ),
    );
  }
  return withMobileSheetChrome<void>(
    context,
    () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ComboSlipSheet(store: store, isDialog: false),
    ),
  );
}

class _ComboSlipSheet extends StatefulWidget {
  const _ComboSlipSheet({required this.store, required this.isDialog});
  final TailPulseStore store;
  final bool isDialog;

  @override
  State<_ComboSlipSheet> createState() => _ComboSlipSheetState();
}

class _ComboSlipSheetState extends State<_ComboSlipSheet> {
  double _stake = 0.1;
  bool _submitting = false;
  String? _error;

  static const _stakes = [0.05, 0.1, 0.25, 0.5];

  Future<void> _submitCombo() async {
    if (!widget.store.isSignedIn) {
      final signedIn = await showSignInModal(
        context,
        store: widget.store,
        actionContext: 'Sign in to place a Combo bet on Solana Devnet',
      );
      if (!signedIn || !mounted) return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final err = await widget.store.placeComboBet(stakeSol: _stake);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _submitting = false;
        _error = err;
      });
    } else {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Combo signed & locked on Solana Devnet (${_stake.toStringAsFixed(2)} SOL)!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final legs = widget.store.comboSlip;
        final totalOdds = widget.store.comboSlipTotalOdds;
        final estPayout = _stake * totalOdds;
        final canSubmit = legs.length >= 2 && !_submitting;

        return SafeArea(
          top: false,
          bottom: !widget.isDialog,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            decoration: BoxDecoration(
              color: c.chrome,
              borderRadius: widget.isDialog
                  ? BorderRadius.circular(20)
                  : const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.layers, size: 17, color: c.signalGreen),
                    const SizedBox(width: 8),
                    Text(
                      'Combo Slip (${legs.length})',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    if (legs.isNotEmpty)
                      TextButton(
                        onPressed: _submitting ? null : widget.store.clearComboSlip,
                        child: Text(
                          'Clear',
                          style: TextStyle(fontSize: 12.5, color: c.textTertiary),
                        ),
                      ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(LucideIcons.x, size: 16, color: c.textTertiary),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                if (legs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Tap "+ Add to Combo" on any 2–6 markets to multiply your odds.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: c.textSecondary),
                    ),
                  )
                else ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: legs.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color: c.border.withValues(alpha: 0.6),
                      ),
                      itemBuilder: (_, i) {
                        final leg = legs[i];
                        final isUp = leg.direction == PredictionDirection.up;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${leg.symbol} · ${leg.timeframeLabel}',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Pick: ${leg.sideLabel}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isUp ? c.signalGreen : c.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${leg.lockedOdds.toStringAsFixed(2)}x',
                                style: TailPulseTheme.mono(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: c.signalGreen,
                                ),
                              ),
                              const SizedBox(width: 10),
                              InkWell(
                                onTap: () => widget.store.removeComboSlipLeg(leg.marketId),
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(LucideIcons.x, size: 14, color: c.textTertiary),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Stake Selector
                  Row(
                    children: _stakes.map((s) {
                      final sel = (_stake - s).abs() < 1e-6;
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: s == _stakes.last ? 0 : 6),
                          child: InkWell(
                            onTap: () => setState(() => _stake = s),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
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
                                  '$s SOL',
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
                  const SizedBox(height: 12),

                  // Summary Strip
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Combined Odds',
                        style: TextStyle(fontSize: 12.5, color: c.textTertiary),
                      ),
                      Text(
                        '${totalOdds.toStringAsFixed(2)}x',
                        style: TailPulseTheme.mono(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (widget.store.comboSlipHasCorrelatedLegs) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Same-coin legs are linked, so their odds are reduced.',
                      style: TextStyle(fontSize: 11.5, color: c.textTertiary),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Locked Payout',
                        style: TextStyle(fontSize: 12.5, color: c.textTertiary),
                      ),
                      Text(
                        '${estPayout.toStringAsFixed(3)} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: c.signalGreen,
                        ),
                      ),
                    ],
                  ),

                  if (legs.length < 2) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Add at least 1 more market to lock a Combo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: c.textTertiary),
                    ),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444)),
                    ),
                  ],
                  const SizedBox(height: 14),

                  SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: canSubmit ? _submitCombo : null,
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
                              'Confirm & Sign Combo · ${estPayout.toStringAsFixed(2)} SOL',
                              style: TailPulseTheme.mono(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: c.onSignalGreen,
                              ),
                            ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
