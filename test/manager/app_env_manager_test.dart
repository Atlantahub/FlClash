import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/dashboard/dashboard.dart';
import 'package:fl_clash/views/dashboard/widgets/live_status.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_app.dart';
import '../helpers/test_profiles.dart';

void main() {
  for (final env in ['stable', 'pre', 'dev']) {
    for (final safeMode in [false, true]) {
      testWidgets('$env safeMode=$safeMode keeps the status button clear', (
        tester,
      ) async {
        globalState.appEnv = env;
        final container = ProviderContainer(
          overrides: [
            profilesProvider.overrideWith(TestProfiles.new),
            safeModeProvider.overrideWithValue(safeMode),
          ],
        );
        globalState.container = container;
        addTearDown(() {
          globalState.appEnv = 'stable';
          container.dispose();
        });
        container.read(viewSizeProvider.notifier).value = const Size(800, 600);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const TestApp(
              locale: Locale('en'),
              child: DashboardView(platform: SupportPlatform.Windows),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(Banner), findsNothing);
        expect(find.byType(CheckedModeBanner), findsNothing);
        expect(find.byType(LiveStatusButton), findsOneWidget);
        expect(
          find.text(safeMode ? 'Kuroclash (Safe mode)' : 'Kuroclash'),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      });
    }
  }
}
