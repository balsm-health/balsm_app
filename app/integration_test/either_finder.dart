import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Matches when either finder does.
///
/// Each finder runs once per look at the screen. Asking both again for every
/// element on it (`find.byElementPredicate`) multiplies with each nesting, and
/// on a full screen keeps the app from drawing for many seconds.
Finder either(Finder a, Finder b) => _EitherFinder(a, b);

class _EitherFinder extends Finder {
  _EitherFinder(this._a, this._b);

  final Finder _a;
  final Finder _b;

  @override
  String get description => 'either (${_a.describeMatch(Plurality.many)}) or (${_b.describeMatch(Plurality.many)})';

  @override
  Iterable<Element> findInCandidates(Iterable<Element> candidates) {
    final matches = {..._a.evaluate(), ..._b.evaluate()};
    return candidates.where(matches.contains);
  }
}
