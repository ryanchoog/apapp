/// Academic category of a task. The order here is also the display order and
/// the tie-break order used by the classifier.
enum TaskCategory {
  essay('essay', 'Essay'),
  researchReport('research_report', 'Research report'),
  programming('programming', 'Programming assignment'),
  examRevision('exam_revision', 'Exam revision'),
  presentation('presentation', 'Presentation'),
  labReport('lab_report', 'Laboratory report'),
  general('general', 'General task');

  const TaskCategory(this.id, this.label);

  /// Stable value stored in the database. Never change an existing id.
  final String id;
  final String label;

  /// Unknown or missing ids fall back to [general] instead of crashing.
  static TaskCategory fromId(String? id) {
    for (final c in TaskCategory.values) {
      if (c.id == id) return c;
    }
    return TaskCategory.general;
  }
}

/// How hard the student expects a task to be. Optional.
enum Difficulty {
  easy('easy', 'Easy'),
  medium('medium', 'Medium'),
  hard('hard', 'Hard');

  const Difficulty(this.id, this.label);

  final String id;
  final String label;

  /// Returns null for a missing or unknown id (difficulty is optional).
  static Difficulty? fromId(String? id) {
    for (final d in Difficulty.values) {
      if (d.id == id) return d;
    }
    return null;
  }
}
