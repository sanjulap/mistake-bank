import 'enums.dart';

enum MistakeFilterStatus {
  all('All'),
  due('Due'),
  active('Active'),
  mastered('Mastered');

  const MistakeFilterStatus(this.label);

  final String label;
}

enum MistakeSort {
  newest('Newest first'),
  oldest('Oldest first'),
  nextReview('Next review'),
  severity('Most serious');

  const MistakeSort(this.label);

  final String label;
}

class MistakeQuery {
  const MistakeQuery({
    this.subjectId,
    this.topicId,
    this.type,
    this.status = MistakeFilterStatus.all,
    this.search = '',
    this.sort = MistakeSort.newest,
  });

  final String? subjectId;
  final String? topicId;
  final MistakeType? type;
  final MistakeFilterStatus status;
  final String search;
  final MistakeSort sort;

  bool get hasFilters => subjectId != null || topicId != null || type != null || status != MistakeFilterStatus.all;

  MistakeQuery copyWith({
    String? subjectId,
    bool clearSubject = false,
    String? topicId,
    bool clearTopic = false,
    MistakeType? type,
    bool clearType = false,
    MistakeFilterStatus? status,
    String? search,
    MistakeSort? sort,
  }) {
    final subjectChanged = clearSubject || (subjectId != null && subjectId != this.subjectId);
    return MistakeQuery(
      subjectId: clearSubject ? null : subjectId ?? this.subjectId,
      // A topic only makes sense inside its subject, so changing subject clears it.
      topicId: clearTopic || subjectChanged ? null : topicId ?? this.topicId,
      type: clearType ? null : type ?? this.type,
      status: status ?? this.status,
      search: search ?? this.search,
      sort: sort ?? this.sort,
    );
  }
}
