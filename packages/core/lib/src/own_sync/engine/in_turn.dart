/// Runs [body] for each item, one after the other, and gives the results.
Future<List<R>> inTurn<T, R>(Iterable<T> items, Future<R> Function(T item) body) async {
  final results = <R>[];
  await Future.forEach(items, (item) async => results.add(await body(item)));
  return results;
}
