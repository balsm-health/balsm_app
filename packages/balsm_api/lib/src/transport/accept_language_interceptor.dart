import 'package:dio/dio.dart';

/// Sends the app's current UI language as `Accept-Language` on every request,
/// so whatever the server writes for the person (an email above all) is in the
/// language they are reading the app in.
///
/// [language] is read per request, not captured: the person can switch
/// language while the client lives on. A request that sets its own header
/// keeps it; a blank language sends none.
class AcceptLanguageInterceptor extends Interceptor {
  AcceptLanguageInterceptor(this.language);

  final String Function() language;

  static const header = 'Accept-Language';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final hasOwn = options.headers.keys.any((k) => k.toLowerCase() == header.toLowerCase());
    if (!hasOwn) {
      final lang = language().trim();
      if (lang.isNotEmpty) options.headers[header] = lang;
    }
    handler.next(options);
  }
}
