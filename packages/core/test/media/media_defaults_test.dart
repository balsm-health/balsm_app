import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void mockPathProvider() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => '.dart_tool/artwork_test',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an axis falls back to its first option when the default is unknown', () {
    const axis = MediaAxis(
      id: 'a',
      source: MediaAxisSource.user,
      label: 'A',
      options: [MediaOption(value: 'x', label: 'X')],
      defaultValue: 'gone',
    );
    expect(axis.resolve('other'), 'x');
  });

  test('a view with no image override draws from the disk-cached artwork', () {
    mockPathProvider();
    const view = MediaView(media: Media(renditions: []));
    // The shared cache opens its index in the background, which needs the sqflite plugin a host test lacks.
    final image = runZonedGuarded(() => view.imageFor('https://x.test/a.png'), (_, __) {});
    expect(image, isA<CachedNetworkImageProvider>());
  });
}
