// Pure-Dart tests for the model layer (no database needed).
import 'package:anti_procrastination/data/models/subtask.dart';
import 'package:anti_procrastination/data/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

Subtask _s(int id, {bool done = false}) =>
    Subtask(id: id, taskId: 1, title: 'step $id', isDone: done, position: id);

void main() {
  group('Task.progress', () {
    test('is 0 with no subtasks and not completed', () {
      final t = Task(id: 1, title: 'A', createdAt: DateTime(2026));
      expect(t.progress, 0.0);
    });

    test('is 1 with no subtasks when marked completed', () {
      final t = Task(
        id: 1,
        title: 'A',
        createdAt: DateTime(2026),
        completedAt: DateTime(2026, 1, 2),
      );
      expect(t.progress, 1.0);
    });

    test('is the fraction of finished subtasks', () {
      final t = Task(
        id: 1,
        title: 'A',
        createdAt: DateTime(2026),
        subtasks: [_s(1, done: true), _s(2), _s(3, done: true), _s(4)],
      );
      expect(t.doneCount, 2);
      expect(t.progress, 0.5);
    });
  });

  group('Subtask map conversion', () {
    test('round-trips through toMap/fromMap', () {
      final s = _s(7, done: true);
      final copy = Subtask.fromMap(s.toMap());
      expect(copy.id, 7);
      expect(copy.isDone, true);
      expect(copy.title, 'step 7');
    });
  });
}
