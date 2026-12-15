import '../../data/models/enums.dart';

/// Leitner schedule, kept identical to api/src/utils/srs.js.
class Srs {
  Srs._();

  static const List<int> intervalDays = [1, 2, 4, 7, 15, 30];
  static const int maxBox = 5;

  static DateTime nextReviewAt(DateTime from, int box) =>
      from.toUtc().add(Duration(days: intervalDays[box.clamp(0, maxBox)]));

  /// Box and status after a review: got moves up a box (mastered after the
  /// last one), partly stays, missed goes back to the first box.
  static ({int box, MistakeStatus status}) nextState(int box, MistakeStatus status, ReviewResult result) =>
      switch (result) {
        ReviewResult.missed => (box: 0, status: MistakeStatus.active),
        ReviewResult.partly => (box: box, status: status),
        ReviewResult.got when box >= maxBox => (box: maxBox, status: MistakeStatus.mastered),
        ReviewResult.got => (box: box + 1, status: MistakeStatus.active),
      };
}
