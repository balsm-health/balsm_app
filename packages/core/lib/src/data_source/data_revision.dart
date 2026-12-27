import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Counts how often this phone's health data was changed other than through
/// the data sources: own-cloud sync writes what another phone sent straight
/// into the tables, which no open screen hears of.
///
/// A data source's provider watches it, so every stream read from that source
/// starts again with what is there now.
final dataRevisionProvider = NotifierProvider<DataRevision, int>(DataRevision.new);

class DataRevision extends Notifier<int> {
  @override
  int build() => 0;

  /// The data was changed underneath: read it again.
  void dataChanged() => state++;
}
