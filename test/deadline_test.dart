import 'package:anti_procrastination/data/models/task.dart';
import 'package:anti_procrastination/logic/due_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 24, 12, 0);

  group('relativeDue', () {
    test('future deadline in hours', () {
      expect(relativeDue(now.add(const Duration(hours: 2, minutes: 10)), now: now),
          'Due in 2 hours');
    });

    test('singular day and overdue wording', () {
      expect(relativeDue(now.subtract(const Duration(days: 1, hours: 3)), now: now),
          'Overdue by 1 day');
    });

    test('under a minute rounds up to 1 min', () {
      expect(relativeDue(now.add(const Duration(seconds: 30)), now: now),
          'Due in 1 min');
    });
  });

  group('reminder labels', () {
    test('labels', () {
      expect(reminderLabel(null), 'No reminder');
      expect(reminderLabel(0), 'At deadline');
      expect(reminderLabel(15), '15 minutes before');
      expect(reminderLabel(60), '1 hour before');
      expect(reminderLabel(1440), '1 day before');
    });
  });

  group('Task deadline getters', () {
    final base = DateTime(2026, 1, 1);

    test('reminderAt subtracts the lead time', () {
      final t = Task(
        id: 1,
        title: 'A',
        createdAt: base,
        dueAt: DateTime(2026, 12, 1, 10, 0),
        reminderMinutes: 60,
      );
      expect(t.reminderAt, DateTime(2026, 12, 1, 9, 0));
    });

    test('reminderAt is null without a deadline or reminder', () {
      expect(Task(id: 1, title: 'A', createdAt: base).reminderAt, isNull);
      expect(
        Task(id: 1, title: 'A', createdAt: base, dueAt: DateTime(2030)).reminderAt,
        isNull,
      );
    });

    test('isOverdue only for unfinished tasks past their deadline', () {
      final past = DateTime(2000);
      expect(Task(id: 1, title: 'A', createdAt: base, dueAt: past).isOverdue, true);
      expect(
        Task(id: 1, title: 'A', createdAt: base, dueAt: past, completedAt: base)
            .isOverdue,
        false,
      );
      expect(Task(id: 1, title: 'A', createdAt: base).isOverdue, false);
    });
  });
}
