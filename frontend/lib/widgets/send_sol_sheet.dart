import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../services/solana_web_bridge.dart';
import '../state/tailpulse_store.dart';
import '../theme/tailpulse_theme.dart';
import 'shared_components.dart';

/// Adaptive Send SOL modal: centered pop-up dialog on desktop (>= 680px),
/// solid bottom sheet on mobile (< 680px). Supports sending Devnet SOL to
/// any Solana wallet address or registered tickr. @username profile.
Future<void> showSendSolModal(
  BuildContext context, {
  required TailPulseStore store,
  String? initialRecipient,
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
        child: _SendSolContent(
          store: store,
          isDialog: true,
          initialRecipient: initialRecipient,
        ),
      ),
    );
  }
  return withMobileSheetChrome<void>(
    context,
    () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        top: false,
        child: _SendSolContent(
          store: store,
          isDialog: false,
          initialRecipient: initialRecipient,
        ),
      ),
    ),
  );
}

class _SendSolContent extends StatefulWidget {
  const _SendSolContent({
    required this.store,
    required this.isDialog,
    this.initialRecipient,
  });

  final TailPulseStore store;
  final bool isDialog;
  final String? initialRecipient;

  @override
  State<_SendSolContent> createState() => _SendSolContentState();
}

class _SendSolContentState extends State<_SendSolContent> {
  final TextEditingController _recipientCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController(text: '0.25');

  Timer? _debounce;
  List<Map<String, dynamic>> _suggestions = [];
  Map<String, dynamic>? _resolved;
  bool _resolving = false;
  bool _sending = false;
  String? _error;
  Map<String, dynamic>? _sentReceipt;

  static const _quickAmounts = [0.1, 0.25, 0.5, 1.0];

  @override
  void initState() {
    super.initState();
    if (widget.initialRecipient != null && widget.initialRecipient!.isNotEmpty) {
      _recipientCtrl.text = widget.initialRecipient!;
      _onRecipientChanged(widget.initialRecipient!);
    } else {
      _loadSuggestions('');
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _recipientCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions(String q) async {
    final list = await widget.store.searchUserProfiles(q);
    if (!mounted) return;
    setState(() => _suggestions = list);
  }

  void _onRecipientChanged(String val) {
    setState(() {
      _error = null;
      _resolved = null;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      final trimmed = val.trim();
      await _loadSuggestions(trimmed);
      if (trimmed.length >= 2) {
        if (mounted) setState(() => _resolving = true);
        final res = await widget.store.resolveRecipient(trimmed);
        if (!mounted) return;
        setState(() {
          _resolving = false;
          _resolved = res['ok'] == true ? res : null;
        });
      }
    });
  }

  void _pickProfile(Map<String, dynamic> profile) {
    final handle = (profile['handle'] as String?) ?? '';
    final wallet = (profile['walletAddress'] as String?) ?? '';
    _recipientCtrl.text = handle.isNotEmpty ? '@$handle' : wallet;
    setState(() {
      _error = null;
      _resolved = {
        'ok': true,
        'type': 'profile',
        'handle': handle,
        'walletAddress': wallet,
      };
    });
  }

  void _setAmount(double sol) {
    setState(() {
      _error = null;
      _amountCtrl.text = sol.toStringAsFixed(sol >= 1 ? 2 : 2);
    });
  }

  void _setMax() {
    final maxSendable = (widget.store.balanceSol - 0.005).clamp(0.0, 100000.0);
    setState(() {
      _error = null;
      _amountCtrl.text = maxSendable.toStringAsFixed(3);
    });
  }

  String _shortAddr(String addr) {
    if (addr.length < 10) return addr;
    return '${addr.substring(0, 4)}...${addr.substring(addr.length - 4)}';
  }

  Future<void> _submit() async {
    final recipient = _recipientCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    if (recipient.isEmpty) {
      setState(() => _error = 'Enter a @username or Solana wallet address.');
      return;
    }
    if (amount < 0.001) {
      setState(() => _error = 'Minimum transfer is 0.001 SOL.');
      return;
    }
    if (amount > widget.store.balanceSol) {
      setState(() => _error = 'Insufficient Devnet SOL balance.');
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    final result = await widget.store.sendSolToRecipient(
      recipient: recipient,
      amountSol: amount,
    );
    if (!mounted) return;

    if (result['ok'] == true) {
      setState(() {
        _sending = false;
        _sentReceipt = result;
      });
    } else {
      setState(() {
        _sending = false;
        _error = (result['error'] as String?) ?? 'Transfer failed.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onGreenText = isDark ? Colors.black : Colors.white;
    final bottomInset = widget.isDialog ? 0.0 : MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(maxWidth: widget.isDialog ? 450 : 480),
        padding: EdgeInsets.fromLTRB(
          widget.isDialog ? 24 : 20,
          widget.isDialog ? 20 : 16,
          widget.isDialog ? 24 : 20,
          widget.isDialog ? 24 : 22,
        ),
        decoration: BoxDecoration(
          color: c.chrome,
          borderRadius: widget.isDialog
              ? BorderRadius.circular(22)
              : const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: _sentReceipt != null
              ? _buildSuccess(c, onGreenText)
              : _buildForm(c, onGreenText),
        ),
      ),
    );
  }

  Widget _buildSuccess(TailPulseColors c, Color onGreenText) {
    final amt = (_sentReceipt?['amountSol'] as num?)?.toDouble() ?? 0.0;
    final toWallet = (_sentReceipt?['toWallet'] as String?) ?? '';
    final toHandle = _sentReceipt?['toHandle'] as String?;
    final txSig = (_sentReceipt?['txSignature'] as String?) ?? '';
    final label = (toHandle != null && toHandle.isNotEmpty)
        ? '@$toHandle (${_shortAddr(toWallet)})'
        : _shortAddr(toWallet);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: InkWell(
            onTap: () => Navigator.of(context).pop(),
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(LucideIcons.x, size: 18, color: c.textTertiary),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: c.signalGreenTint,
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.check, size: 28, color: c.signalGreen),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'SOL SENT',
          textAlign: TextAlign.center,
          style: TailPulseTheme.mono(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: c.signalGreen,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${amt.toStringAsFixed(3)} SOL',
          textAlign: TextAlign.center,
          style: TailPulseTheme.mono(
            fontSize: 30,
            fontWeight: FontWeight.w900,
            color: c.textPrimary,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'To $label',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: c.textSecondary, fontWeight: FontWeight.w600),
        ),
        if (txSig.isNotEmpty) ...[
          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              onPressed: () => SolanaWebBridge.openExplorerTx(txSig),
              icon: Icon(LucideIcons.externalLink, size: 14, color: c.signalGreen),
              label: Text(
                'View on Solana Explorer',
                style: TailPulseTheme.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: c.signalGreen,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        SizedBox(
          height: 46,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: c.signalGreen,
              foregroundColor: onGreenText,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }

  Widget _buildForm(TailPulseColors c, Color onGreenText) {
    final parsedAmt = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    final resolvedWallet = _resolved?['walletAddress'] as String?;
    final resolvedHandle = _resolved?['handle'] as String?;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(LucideIcons.send, size: 16, color: c.signalGreen),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Send SOL',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  Text(
                    'To any Solana wallet or tickr. @username',
                    style: TextStyle(fontSize: 12, color: c.textTertiary),
                  ),
                ],
              ),
            ),
            InkWell(
              onTap: _sending ? null : () => Navigator.of(context).pop(),
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(LucideIcons.x, size: 18, color: c.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Recipient Input
        Text(
          'RECIPIENT',
          style: TailPulseTheme.mono(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: c.textTertiary,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            controller: _recipientCtrl,
            enabled: !_sending,
            onChanged: _onRecipientChanged,
            style: TailPulseTheme.mono(fontSize: 13.5, color: c.textPrimary),
            decoration: InputDecoration(
              hintText: '@username or Solana address...',
              hintStyle: TextStyle(fontSize: 13.5, color: c.textTertiary),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              suffixIcon: _resolving
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (resolvedWallet != null
                      ? Icon(LucideIcons.check, size: 16, color: c.signalGreen)
                      : null),
            ),
          ),
        ),

        // Resolved confirmation pill
        if (resolvedWallet != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: c.signalGreenTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(LucideIcons.userCheck, size: 14, color: c.signalGreen),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    resolvedHandle != null && resolvedHandle.isNotEmpty
                        ? '@$resolvedHandle · ${_shortAddr(resolvedWallet)}'
                        : 'Solana Wallet · ${_shortAddr(resolvedWallet)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TailPulseTheme.mono(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: c.signalGreen,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Quick pick tickr. profiles
        if (_suggestions.isNotEmpty && resolvedWallet == null) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (ctx, i) {
                final u = _suggestions[i];
                final handle = (u['handle'] as String?) ?? '';
                if (handle.isEmpty) return const SizedBox.shrink();
                return GestureDetector(
                  onTap: _sending ? null : () => _pickProfile(u),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '@$handle',
                      style: TailPulseTheme.mono(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],

        const SizedBox(height: 16),

        // Amount Header + Available Balance
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'AMOUNT (SOL)',
              style: TailPulseTheme.mono(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: c.textTertiary,
                letterSpacing: 0.6,
              ),
            ),
            Text(
              'Available: ${widget.store.balanceSol.toStringAsFixed(3)} SOL',
              style: TailPulseTheme.mono(fontSize: 11.5, color: c.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            controller: _amountCtrl,
            enabled: !_sending,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => _error = null),
            style: TailPulseTheme.mono(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: '0.00',
              hintStyle: TailPulseTheme.mono(fontSize: 18, color: c.textTertiary),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              suffixIcon: TextButton(
                onPressed: _sending ? null : _setMax,
                child: Text(
                  'MAX',
                  style: TailPulseTheme.mono(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: c.signalGreen,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Quick Amount Pills
        Row(
          children: _quickAmounts.map((amt) {
            final selected = (parsedAmt - amt).abs() < 0.0001;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: GestureDetector(
                  onTap: _sending ? null : () => _setAmount(amt),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: selected ? c.signalGreenTint : c.card,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        '${amt >= 1 ? amt.toStringAsFixed(0) : amt} SOL',
                        style: TailPulseTheme.mono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: selected ? c.signalGreen : c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),

        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: c.signalRedTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              _error!,
              style: TextStyle(fontSize: 12.5, color: c.signalRed, fontWeight: FontWeight.w600),
            ),
          ),
        ],

        const SizedBox(height: 18),

        // Submit Button
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: _sending ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: c.signalGreen,
              foregroundColor: onGreenText,
              disabledBackgroundColor: c.card,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _sending
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: onGreenText),
                  )
                : Text(
                    parsedAmt > 0
                        ? 'Send ${parsedAmt.toStringAsFixed(parsedAmt >= 1 ? 2 : 3)} SOL'
                        : 'Send SOL',
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
          ),
        ),
      ],
    );
  }
}
