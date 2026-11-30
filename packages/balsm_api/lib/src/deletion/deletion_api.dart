import 'package:dio/dio.dart' show CancelToken;

import '../../balsm_api.dart' show ApiException;
import '../transport/api_exception.dart' show ApiException;
import 'responses.dart';

/// Account-deletion endpoints (.NET module: Deletion).
/// All methods throw [ApiException] on transport or envelope errors.
/// Pass a [CancelToken] to abort the request; a cancelled request throws
/// [ApiException] with `isCancelled == true`.
abstract class DeletionApi {
  /// POST /deletion/intake
  Future<DeletionIntakeResponse> requestIntake({CancelToken? cancelToken});

  /// POST /deletion/cancel
  Future<DeletionCancelResponse> cancel({CancelToken? cancelToken});

  /// POST /deletion/immediate — erases the account now (204). Dev/staging
  /// servers only; a server that does not offer it answers 404.
  Future<void> deleteImmediately({CancelToken? cancelToken});
}
