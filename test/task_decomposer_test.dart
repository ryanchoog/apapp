import 'package:anti_procrastination/data/models/task_category.dart';
import 'package:anti_procrastination/logic/planning/duration_rules.dart';
import 'package:anti_procrastination/logic/planning/keyword_data.dart';
import 'package:anti_procrastination/logic/planning/suggestion_draft.dart';
import 'package:anti_procrastination/logic/planning/task_classifier.dart';
import 'package:anti_procrastination/logic/planning/task_decomposer.dart';
import 'package:anti_procrastination/logic/planning/template_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const decomposer = TaskDecomposer();

  List<int> mins(TaskCategory c, Difficulty? d) => decomposer
      .generate(title: 'x', category: c, difficulty: d)
      .map((s) => s.minutes)
      .toList();

  group('generate', () {
    test('blank title gives nothing', () {
      expect(
          decomposer.generate(title: '  ', category: TaskCategory.essay), isEmpty);
    });

    test('essay medium/none uses the template durations', () {
      expect(mins(TaskCategory.essay, null),
          [5, 30, 45, 15, 20, 25, 60, 20, 30, 20]);
      expect(mins(TaskCategory.essay, Difficulty.medium),
          mins(TaskCategory.essay, null));
    });

    test('essay easy and hard scale all but the first step', () {
      expect(mins(TaskCategory.essay, Difficulty.easy),
          [5, 25, 35, 10, 15, 20, 45, 15, 25, 15]);
      expect(mins(TaskCategory.essay, Difficulty.hard),
          [5, 45, 70, 25, 30, 40, 90, 30, 45, 30]);
    });

    test('totals match the cross-checked values', () {
      int total(TaskCategory c, Difficulty? d) => sumMinutes(mins(c, d));
      expect(total(TaskCategory.essay, null), 270);
      expect(total(TaskCategory.essay, Difficulty.easy), 210);
      expect(total(TaskCategory.essay, Difficulty.hard), 410);
      expect(total(TaskCategory.researchReport, null), 305);
      expect(total(TaskCategory.programming, null), 250);
      expect(total(TaskCategory.examRevision, null), 210);
      expect(total(TaskCategory.presentation, null), 180);
      expect(total(TaskCategory.labReport, null), 205);
      expect(total(TaskCategory.general, null), 120);
      expect(total(TaskCategory.general, Difficulty.hard), 185);
    });

    test('first step is flagged and never scaled', () {
      final steps = decomposer.generate(
          title: 'x', category: TaskCategory.programming, difficulty: Difficulty.hard);
      expect(steps.first.isFirstStep, isTrue);
      expect(steps.first.minutes, 5);
      expect(steps.skip(1).every((s) => !s.isFirstStep), isTrue);
    });
  });

  group('scaleMinutes', () {
    test('rounds to 5, clamps to range', () {
      expect(decomposer.scaleMinutes(10, Difficulty.easy), 10); // 7.5 -> 10
      expect(decomposer.scaleMinutes(5, Difficulty.easy), 5); // 3.75 -> floor to 5
      expect(decomposer.scaleMinutes(400, Difficulty.hard), 480); // 600 -> cap
    });
  });

  group('template and keyword data', () {
    test('every category has templates with sane first steps', () {
      for (final c in TaskCategory.values) {
        final t = stepTemplates[c]!;
        expect(t.length, inInclusiveRange(7, 10), reason: c.id);
        expect(t.first.minutes, lessThanOrEqualTo(10), reason: c.id);
        for (final s in t) {
          expect(s.minutes % 5, 0, reason: '${c.id}: ${s.title}');
          expect(actionVerbs.contains(s.title.split(' ').first.toLowerCase()),
              isTrue,
              reason: '${c.id}: ${s.title}');
        }
      }
    });

    test('keywords are normalised and unique per category', () {
      for (final e in categoryKeywords.entries) {
        final seen = <String>{};
        for (final k in e.value) {
          expect(normalizeText(k.phrase), k.phrase, reason: k.phrase);
          expect(k.weight, inInclusiveRange(1, 5));
          expect(seen.add(k.phrase), isTrue, reason: 'dup ${k.phrase}');
        }
      }
    });
  });

  group('duration rules', () {
    test('parseMinutes', () {
      expect(parseMinutes('45'), 45);
      expect(parseMinutes(' 480 '), 480);
      for (final bad in ['', '0', '481', '-5', '4.5', 'abc', '12345']) {
        expect(parseMinutes(bad), isNull, reason: bad);
      }
    });
    test('formatMinutes', () {
      expect(formatMinutes(0), '0 min');
      expect(formatMinutes(45), '45 min');
      expect(formatMinutes(120), '2 h');
      expect(formatMinutes(155), '2 h 35 min');
    });
  });

  group('SuggestionDraft', () {
    final drafts = draftsFromSuggestions(
        decomposer.generate(title: 'x', category: TaskCategory.essay));

    test('starts fully selected and valid', () {
      expect(selectedDraftCount(drafts), 10);
      expect(draftsTotalMinutes(drafts), 270);
      expect(draftsCanBeSaved(drafts), isTrue);
      expect(draftsToNewSubtasks(drafts).length, 10);
    });

    test('unselecting, editing and invalid rows', () {
      final d = draftsFromSuggestions(
          decomposer.generate(title: 'x', category: TaskCategory.essay));
      d[1].selected = false;
      expect(draftsTotalMinutes(d), 240);
      d[2].minutes = null; // invalid and selected
      expect(draftsCanBeSaved(d), isFalse);
      d[2].selected = false;
      expect(draftsCanBeSaved(d), isTrue);
      d[3].title = '   ';
      expect(draftsCanBeSaved(d), isFalse);
      d[3].title = '  Outline  ';
      final out = draftsToNewSubtasks(d);
      expect(out.length, 8);
      expect(out.any((s) => s.title == 'Outline'), isTrue);
    });

    test('rejecting everything is still saveable', () {
      final d = draftsFromSuggestions(
          decomposer.generate(title: 'x', category: TaskCategory.essay));
      for (final x in d) {
        x.selected = false;
      }
      expect(draftsCanBeSaved(d), isTrue);
      expect(draftsToNewSubtasks(d), isEmpty);
    });
  });
}
