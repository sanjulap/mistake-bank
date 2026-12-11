/// Leitner schedule, kept identical to api/src/utils/srs.js.
class Srs {
  Srs._();

  static const List<int> intervalDays = [1, 2, 4, 7, 15, 30];
  static const int maxBox = 5;

  static DateTime nextReviewAt(DateTime from, int box) =>
      from.toUtc().add(Duration(days: intervalDays[box.clamp(0, maxBox)]));
}
