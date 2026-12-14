import 'dart:math';
import 'package:flutter/material.dart';
import '../models/market_models.dart';
import '../theme/tailpulse_theme.dart';

/// Signature Element: Live Price Chart with the horizontal Entry Price hairline
/// and shaded final-window TWAP Settlement Band on the right edge.
class LiveTwapChart extends StatelessWidget {
  const LiveTwapChart({
    super.key,
    required this.market,
    this.height = 220,
  });

  final MemecoinMarket market;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.tp;
    final isAboveEntry = market.currentPriceUsd >= market.startPriceUsd;

    return Semantics(
      label:
          '${market.symbol} live chart. Entry price ${formatPriceUsd(market.startPriceUsd)}. Current price ${formatPriceUsd(market.currentPriceUsd)}, ${isAboveEntry ? "above" : "below"} entry. ${market.isInTwapWindow ? "Currently inside final TWAP settlement window." : ""}',
      child: Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Entry ${formatPriceUsd(market.startPriceUsd)}',
                  style: TailPulseTheme.mono(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: c.textSecondary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: market.isInTwapWindow ? c.signalGreenTint : c.subtle,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: market.isInTwapWindow
                          ? c.signalGreen.withValues(alpha: 0.5)
                          : c.border,
                    ),
                  ),
                  child: Text(
                    market.isInTwapWindow
                        ? 'TWAP SAMPLING ACTIVE'
                        : 'TWAP BAND: FINAL ${market.timeframe.twapWindowSeconds}s',
                    style: TailPulseTheme.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: market.isInTwapWindow ? c.signalGreen : c.textTertiary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: CustomPaint(
                painter: _TwapChartPainter(
                  samples: market.priceHistory,
                  entryPrice: market.startPriceUsd,
                  isAboveEntry: isAboveEntry,
                  twapFraction:
                      (market.timeframe.twapWindowSeconds / market.timeframe.durationSeconds)
                          .clamp(0.15, 0.35),
                  lineColor: isAboveEntry ? c.signalGreen : c.textPrimary,
                  entryLineColor: c.textTertiary,
                  twapBandColor: market.isInTwapWindow
                      ? c.signalGreen.withValues(alpha: 0.10)
                      : c.textPrimary.withValues(alpha: 0.05),
                  twapBorderColor: market.isInTwapWindow ? c.signalGreen : c.border,
                  gridColor: c.border.withValues(alpha: 0.5),
                  dotCoreColor: c.canvas,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TwapChartPainter extends CustomPainter {
  _TwapChartPainter({
    required this.samples,
    required this.entryPrice,
    required this.isAboveEntry,
    required this.twapFraction,
    required this.lineColor,
    required this.entryLineColor,
    required this.twapBandColor,
    required this.twapBorderColor,
    required this.gridColor,
    required this.dotCoreColor,
  });

  final List<PriceSample> samples;
  final double entryPrice;
  final bool isAboveEntry;
  final double twapFraction;
  final Color lineColor;
  final Color entryLineColor;
  final Color twapBandColor;
  final Color twapBorderColor;
  final Color gridColor;
  final Color dotCoreColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty || size.width <= 0 || size.height <= 0) return;

    // 1. Shaded final-window TWAP Settlement Band on the right edge.
    final twapLeftX = size.width * (1.0 - twapFraction);
    final twapRect = Rect.fromLTWH(twapLeftX, 0, size.width - twapLeftX, size.height);
    canvas.drawRect(twapRect, Paint()..color = twapBandColor);

    final twapDividerPaint = Paint()
      ..color = twapBorderColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(twapLeftX, 0),
      Offset(twapLeftX, size.height),
      twapDividerPaint,
    );

    // 2. Price bounds with comfortable headroom.
    double minPrice = entryPrice;
    double maxPrice = entryPrice;
    for (final s in samples) {
      minPrice = min(minPrice, s.priceUsd);
      maxPrice = max(maxPrice, s.priceUsd);
    }
    final spread = max(maxPrice - minPrice, entryPrice * 0.004);
    final paddedMin = minPrice - spread * 0.22;
    final paddedMax = maxPrice + spread * 0.22;
    final range = paddedMax - paddedMin;

    double yFor(double price) {
      final norm = ((price - paddedMin) / range).clamp(0.0, 1.0);
      return size.height * (1.0 - norm);
    }

    // 3. Subtle horizontal gridlines.
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.75;
    for (int i = 1; i <= 3; i++) {
      final y = size.height * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 4. Dashed Entry Price Hairline.
    final entryY = yFor(entryPrice);
    final entryPaint = Paint()
      ..color = entryLineColor
      ..strokeWidth = 1.1;
    const dashWidth = 5.0;
    const dashGap = 4.0;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, entryY),
        Offset(min(x + dashWidth, size.width), entryY),
        entryPaint,
      );
      x += dashWidth + dashGap;
    }

    // 5. Price polyline.
    final path = Path();
    final stepX = samples.length == 1 ? 0.0 : size.width / max(samples.length - 1, 1);

    final points = <Offset>[];
    for (int i = 0; i < samples.length; i++) {
      final px = samples.length == 1 ? size.width * 0.5 : i * stepX;
      final py = yFor(samples[i].priceUsd);
      points.add(Offset(px, py));
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }

    // Subtle area fill under line.
    if (points.length >= 2) {
      final areaPath = Path.from(path)
        ..lineTo(points.last.dx, size.height)
        ..lineTo(points.first.dx, size.height)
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
      canvas.drawPath(areaPath, fillPaint);
    }

    final strokePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, strokePaint);

    // 6. Plot individual TWAP sample dots once inside the TWAP window.
    final sampleDotPaint = Paint()..color = lineColor;
    for (int i = 0; i < samples.length; i++) {
      if (samples[i].inTwapWindow) {
        canvas.drawCircle(points[i], 2.5, sampleDotPaint);
      }
    }

    // 7. Live endpoint beacon.
    final last = points.last;
    canvas.drawCircle(last, 5.5, Paint()..color = lineColor.withValues(alpha: 0.25));
    canvas.drawCircle(last, 3.8, Paint()..color = lineColor);
    canvas.drawCircle(last, 1.6, Paint()..color = dotCoreColor);
  }

  @override
  bool shouldRepaint(covariant _TwapChartPainter oldDelegate) => true;
}
