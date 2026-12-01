import 'package:balsm_api/balsm_api.dart';
import 'package:core/core.dart';
import 'package:deletion/deletion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Production servers confirm a deletion request by emailed link: intake
/// answers `confirmation: "email"` and no grace period starts until then.
class _IntakeApi implements DeletionApi {
  _IntakeApi(this.response);

  final DeletionIntakeResponse response;

  @override
  Future<DeletionIntakeResponse> requestIntake({CancelToken? cancelToken}) async => response;

  @override
  Future<DeletionCancelResponse> cancel({CancelToken? cancelToken}) => throw UnimplementedError();

  @override
  Future<void> deleteImmediately({CancelToken? cancelToken}) => throw UnimplementedError();
}

void main() {
  const checkEmail = 'Check your email to confirm deleting your account';

  test('intake JSON with confirmation email and null grace parses', () {
    final res = DeletionIntakeResponse.fromJson({'grace_until': null, 'confirmation': 'email'});

    expect((res.graceUntil, res.confirmation), (null, 'email'));
  });

  Future<ProviderContainer> pump(WidgetTester tester, DeletionIntakeResponse response) async {
    FlavorConfig.init(brand: AppBrand.balsm, flavor: Flavor.prod);
    final container = ProviderContainer(
      retry: noProviderRetry,
      overrides: [deletionApiProvider.overrideWithValue(_IntakeApi(response))],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DeletionConfirmScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('emailed confirmation shows Check your email, not a countdown', (tester) async {
    await pump(tester, const DeletionIntakeResponse(graceUntil: null, confirmation: 'email'));

    await tester.tap(find.text('Yes, delete my account'));
    await tester.pumpAndSettle();

    expect(find.text(checkEmail), findsOneWidget);
    expect(find.text('Deletion scheduled for'), findsNothing);
  });

  testWidgets('reopening the screen still shows the pending confirmation', (tester) async {
    final container = await pump(tester, const DeletionIntakeResponse(graceUntil: null, confirmation: 'email'));
    await tester.tap(find.text('Yes, delete my account'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DeletionConfirmScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(checkEmail), findsOneWidget);
  });
}
