import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// "Delete now (dev)": a dev-flavor-only shortcut that erases the account at
/// once via `POST /deletion/immediate`. The server decides whether it is
/// offered (404 when not); staging and prod builds never show it.
class _ImmediateApi implements DeletionApi {
  _ImmediateApi({this.status});

  /// Null → 204; otherwise the request fails with this status.
  final int? status;
  int calls = 0;

  @override
  Future<void> deleteImmediately({CancelToken? cancelToken}) async {
    calls++;
    if (status case final s?) throw ApiException(code: 'http_$s', statusCode: s);
  }

  @override
  Future<DeletionIntakeResponse> requestIntake({CancelToken? cancelToken}) => throw UnimplementedError();

  @override
  Future<DeletionCancelResponse> cancel({CancelToken? cancelToken}) => throw UnimplementedError();
}

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required Flavor flavor,
    required DeletionApi api,
    Future<void> Function()? onDeletedNow,
    bool flagOn = true,
  }) async {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: flavor);
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        overrides: [deletionApiProvider.overrideWithValue(api)],
        child: MaterialApp(home: DeletionConfirmScreen(onDeletedNow: onDeletedNow, deleteNowEnabled: flagOn)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapDeleteNowAndConfirm(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Delete now (dev)'));
    await tester.tap(find.text('Delete now (dev)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete now'));
    // Not pumpAndSettle: after a 204 the screen keeps its spinner until the
    // host's sign-out navigates away.
    await tester.pump();
    await tester.pump();
  }

  testWidgets('dev flavor shows the Delete now (dev) action', (tester) async {
    await pump(tester, flavor: Flavor.dev, api: _ImmediateApi());

    expect(find.text('Delete now (dev)'), findsOneWidget);
  });

  testWidgets('dev flavor with the account_delete_now flag off hides it', (tester) async {
    await pump(tester, flavor: Flavor.dev, api: _ImmediateApi(), flagOn: false);

    expect(find.text('Delete now (dev)'), findsNothing);
  });

  for (final flavor in [Flavor.staging, Flavor.prod]) {
    testWidgets('${flavor.name} flavor never shows it, even with the flag on', (tester) async {
      await pump(tester, flavor: flavor, api: _ImmediateApi());

      expect(find.text('Delete now (dev)'), findsNothing);
    });
  }

  testWidgets('cancelling the confirm dialog calls nothing', (tester) async {
    final api = _ImmediateApi();
    await pump(tester, flavor: Flavor.dev, api: api);

    await tester.tap(find.text('Delete now (dev)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(api.calls, 0);
  });

  testWidgets('204 runs the sign-out callback', (tester) async {
    var signedOut = false;
    await pump(
      tester,
      flavor: Flavor.dev,
      api: _ImmediateApi(),
      onDeletedNow: () async => signedOut = true,
    );

    await tapDeleteNowAndConfirm(tester);

    expect(signedOut, isTrue);
  });

  testWidgets('404 says the server does not allow it and stays signed in', (tester) async {
    var signedOut = false;
    await pump(
      tester,
      flavor: Flavor.dev,
      api: _ImmediateApi(status: 404),
      onDeletedNow: () async => signedOut = true,
    );

    await tapDeleteNowAndConfirm(tester);

    expect(find.text("This server doesn't allow immediate deletion"), findsOneWidget);
    expect(signedOut, isFalse);
  });
}
