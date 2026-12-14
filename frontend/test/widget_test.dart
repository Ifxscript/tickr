import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:tailpulse/main.dart';

void main() {
  testWidgets('tickr splash screen appears on launch and transitions cleanly', (tester) async {
    await tester.pumpWidget(const TailPulseApp(enableSplash: true));
    expect(find.textContaining('tickr'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    expect(find.textContaining('WIF'), findsAtLeastNWidgets(1));
    expect(find.text('Hot Combos'), findsOneWidget);
    expect(find.textContaining('Up/Down'), findsAtLeastNWidgets(1));
  });

  testWidgets('shadcn_ui Polymarket-style Sign-In dialog renders cleanly', (tester) async {
    await tester.pumpWidget(const TailPulseApp(enableSplash: false));
    expect(find.textContaining('tickr'), findsOneWidget);
    expect(find.textContaining('WIF'), findsAtLeastNWidgets(1));
    expect(find.text('Hot Combos'), findsOneWidget);
    expect(find.textContaining('Up/Down'), findsAtLeastNWidgets(1));
    expect(find.text('Sign up'), findsOneWidget);
    expect(find.text('Profile'), findsNothing);

    await tester.tap(find.text('Sign up'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to start trading'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with Email'), findsOneWidget);
    expect(find.text('Connect Wallet/Social'), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to start trading'), findsNothing);
  });
}
