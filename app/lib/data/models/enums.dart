enum MistakeType {
  careless('Careless', 'Knew it, slipped up'),
  concept('Concept', 'Did not understand the idea'),
  misread('Misread', 'Read the question wrong'),
  time('Time', 'Ran out of time'),
  formula('Formula', 'Wrong or forgotten formula'),
  other('Other', 'Something else');

  const MistakeType(this.label, this.description);

  final String label;
  final String description;

  static MistakeType fromName(String value) =>
      MistakeType.values.firstWhere((t) => t.name == value, orElse: () => MistakeType.other);
}

enum MistakeStatus {
  active,
  mastered;

  static MistakeStatus fromName(String value) =>
      MistakeStatus.values.firstWhere((s) => s.name == value, orElse: () => MistakeStatus.active);
}

enum ReviewResult {
  got('Got it'),
  partly('Partly'),
  missed('Missed');

  const ReviewResult(this.label);

  final String label;

  static ReviewResult fromName(String value) =>
      ReviewResult.values.firstWhere((r) => r.name == value, orElse: () => ReviewResult.missed);
}
