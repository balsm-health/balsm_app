import 'package:collection/collection.dart';

/// [answers] so that no two read the same: those that would get more words,
/// as little as is needed, from [more] in turn (null: nothing to say), and at
/// last a number. Two
/// answers that differ in something no words say would be a guess otherwise.
List<String> toldApart(List<String> answers, List<String? Function(int index)> more) => [
      ...more,
      (int index) => '${index + 1}',
    ].fold(answers, (labels, words) {
      final same = labels.groupListsBy(_read);
      return labels
          .mapIndexed((i, label) => [label, if (same[_read(label)]!.length > 1) words(i)].nonNulls.join(' · '))
          .toList();
    });

/// Spaces and case are not a difference that is seen.
String _read(String label) => label.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
