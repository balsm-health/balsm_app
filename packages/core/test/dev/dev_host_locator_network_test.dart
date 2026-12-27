import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real health probe and interface list, against this machine only.
void main() {
  Future<HttpServer> serve(int status) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.statusCode = status;
      await request.response.close();
    });
    addTearDown(() => server.close(force: true));
    return server;
  }

  DevHostLocator real() => DevHostLocator(subnets: () async => const [], probeTimeout: const Duration(seconds: 2));

  test('a server answering its health route with 2xx is found', () async {
    final server = await serve(200);
    expect(await real().find(server.port), '127.0.0.1');
  });

  test('an unwell server, and a closed port, are not', () async {
    final server = await serve(503);
    final port = server.port;
    expect(await real().find(port), isNull);
    await server.close(force: true);
    expect(await real().find(port), isNull);
  });

  test("sweeps this machine's own networks, never cellular or link-local", () async {
    final asked = <String>[];
    final locator = DevHostLocator(
      // Nothing is opened: the probe only records.
      probe: (host, port, timeout) async {
        asked.add(host);
        return false;
      },
      aliases: const [''],
    );
    expect(await locator.find(5050), isNull);
    expect(asked.first, '127.0.0.1');
    expect(asked.where((h) => h.isEmpty || h.startsWith('169.254.')), isEmpty);
    expect((asked.length - 1) % 254, 0, reason: 'whole /24s');
  });

  test('URLs without a port use the scheme default; unparseable ones are left alone', () async {
    final ports = <int>[];
    final locator = DevHostLocator(
      probe: (host, port, timeout) async {
        ports.add(port);
        return true;
      },
    );
    expect(await locator.resolve('http://localhost'), 'http://127.0.0.1');
    expect(await locator.resolve('https://[::1]/a'), 'https://127.0.0.1/a');
    expect(ports, [80, 443]);
    expect(await locator.resolve('http://['), 'http://[');
  });

  test('only Android has emulator aliases', () {
    expect(DevHostLocator.defaultAliases, isEmpty);
  });
}
