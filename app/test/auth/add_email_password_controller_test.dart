import 'package:app/balsm_app/auth/add_email_password_controller.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

/// Add email + password: address → code → password. The server checks the
/// code only with the password, so its failures send the flow back a step.
class _MockUseCase extends Mock implements SignInMethodsUseCase {}

const _methods = [
  SignInMethod(provider: SignInMethodProvider.email, email: 'layla@example.com', canDisconnect: true),
  SignInMethod(provider: SignInMethodProvider.apple, canDisconnect: true),
];

void main() {
  late _MockUseCase useCase;
  late ProviderContainer container;

  setUp(() {
    useCase = _MockUseCase();
    container = ProviderContainer(
      retry: (_, __) => null,
      overrides: [signInMethodsUseCaseProvider.overrideWithValue(useCase)],
    );
    addTearDown(container.dispose);
    // Keep the autoDispose controller alive for the whole test.
    container.listen(addEmailPasswordControllerProvider, (_, __) {});
  });

  AddEmailPasswordController controller() => container.read(addEmailPasswordControllerProvider.notifier);
  AddEmailState state() => container.read(addEmailPasswordControllerProvider);

  Future<void> toPasswordStep() async {
    when(() => useCase.startEmail(any())).thenAnswer((_) async => AppResult.success(null));
    await controller().sendCode(' layla@example.com ');
    controller().enterCode('123456');
  }

  test('sending the code moves to the code step with the trimmed address', () async {
    when(() => useCase.startEmail(any())).thenAnswer((_) async => AppResult.success(null));

    await controller().sendCode(' layla@example.com ');

    expect(state().step, AddEmailStep.code);
    expect(state().email, 'layla@example.com');
    verify(() => useCase.startEmail('layla@example.com')).called(1);
  });

  test('an address another account has stays on the email step with the failure', () async {
    when(() => useCase.startEmail(any())).thenAnswer((_) async => AppResult.failure(const ConflictFailure('in use')));

    await controller().sendCode('layla@example.com');

    expect(state().step, AddEmailStep.email);
    expect(state().error, isA<ConflictFailure>());
  });

  test('the right code and password finish with the new methods', () async {
    await toPasswordStep();
    when(() => useCase.completeEmail(email: 'layla@example.com', code: '123456', password: 'correct horse'))
        .thenAnswer((_) async => AppResult.success(_methods));

    await controller().complete('correct horse');

    expect(state().step, AddEmailStep.done);
    expect(state().methods, _methods);
  });

  test('a wrong code goes back to the code step', () async {
    await toPasswordStep();
    when(
      () => useCase.completeEmail(
        email: any(named: 'email'),
        code: any(named: 'code'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => AppResult.failure(const UnauthorizedFailure('wrong code')));

    await controller().complete('correct horse');

    expect(state().step, AddEmailStep.code);
    expect(state().code, isEmpty);
    expect(state().error?.message, 'wrong code');
  });

  test('a mailbox taken meanwhile goes back to the email step', () async {
    await toPasswordStep();
    when(
      () => useCase.completeEmail(
        email: any(named: 'email'),
        code: any(named: 'code'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => AppResult.failure(const ConflictFailure('in use')));

    await controller().complete('correct horse');

    expect(state().step, AddEmailStep.email);
    expect(state().email, 'layla@example.com');
  });

  test('a refused password stays on the password step with the code kept', () async {
    await toPasswordStep();
    when(
      () => useCase.completeEmail(
        email: any(named: 'email'),
        code: any(named: 'code'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => AppResult.failure(const ValidationFailure('too short')));

    await controller().complete('short');

    expect(state().step, AddEmailStep.password);
    expect(state().code, '123456');
    expect(state().error, isA<ValidationFailure>());
  });

  test('an address the server refuses on complete goes back to the email step', () async {
    await toPasswordStep();
    when(
      () => useCase.completeEmail(
        email: any(named: 'email'),
        code: any(named: 'code'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => AppResult.failure(const ValidationFailure('bad address', code: 'InvalidEmail')));

    await controller().complete('correct horse');

    expect(state().step, AddEmailStep.email);
    expect(state().email, 'layla@example.com');
    expect(state().error, isA<ValidationFailure>());
  });

  test('editEmail returns to the first step keeping the address', () async {
    await toPasswordStep();

    controller().editEmail();

    expect(state().step, AddEmailStep.email);
    expect(state().email, 'layla@example.com');
  });
}
