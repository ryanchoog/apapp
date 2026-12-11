import 'package:anti_procrastination/data/models/task_category.dart';
import 'package:anti_procrastination/logic/planning/task_classifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const classifier = TaskClassifier();

  ClassificationResult run(String title, [String description = '']) =>
      classifier.classify(title: title, description: description);

  group('normalizeText', () {
    test('lower-cases and strips punctuation', () {
      expect(normalizeText('  Hello,   WORLD!! '), 'hello world');
    });
    test('keeps C++ and C# recognisable', () {
      expect(normalizeText('Fix C++ bug'), 'fix cpp bug');
      expect(normalizeText('learn C#'), 'learn csharp');
    });
  });

  group('clear suggestions', () {
    final cases = <String, TaskCategory>{
      'Write essay on climate change': TaskCategory.essay,
      'WRITE ESSAY ON CLIMATE CHANGE': TaskCategory.essay,
      'Revise for chemistry exam': TaskCategory.examRevision,
      'CS101 python assignment': TaskCategory.programming,
      'Prepare presentation slides for biology': TaskCategory.presentation,
      'Lab report on titration experiment': TaskCategory.labReport,
      'Literature review on machine learning': TaskCategory.researchReport,
      'Fix bug in C++ code': TaskCategory.programming,
      'Study for mid-term': TaskCategory.examRevision,
    };
    cases.forEach((title, expected) {
      test('"$title" -> ${expected.label}', () {
        final r = run(title);
        expect(r.status, ClassificationStatus.suggested);
        expect(r.category, expected);
      });
    });
  });

  group('fallbacks', () {
    test('blank input is empty', () {
      for (final t in ['', '   ', '???']) {
        expect(run(t).status, ClassificationStatus.empty);
      }
      expect(run('').category, TaskCategory.general);
    });

    test('no keyword is insufficient and General', () {
      final r = run('Buy groceries');
      expect(r.status, ClassificationStatus.insufficient);
      expect(r.category, TaskCategory.general);
    });

    test('weak single match stays below the minimum score', () {
      expect(run('Write report').status, ClassificationStatus.insufficient);
    });

    test('whole-word matching: partial words do not match', () {
      expect(run('Essayist biography').status, ClassificationStatus.insufficient);
      expect(run('Examine the data').status, ClassificationStatus.insufficient);
    });

    test('word order matters for phrases', () {
      expect(run('Review literature on machine learning').status,
          ClassificationStatus.insufficient);
    });

    test('close scores are ambiguous and list the candidates', () {
      final r = run('Essay presentation');
      expect(r.status, ClassificationStatus.ambiguous);
      expect(r.category, TaskCategory.general);
      expect(r.candidates,
          containsAll([TaskCategory.essay, TaskCategory.presentation]));

      final r2 = run('Data structures exam');
      expect(r2.status, ClassificationStatus.ambiguous);
      expect(r2.candidates,
          containsAll([TaskCategory.examRevision, TaskCategory.programming]));
    });
  });

  group('description and overrides', () {
    test('description keywords count at 0.75', () {
      final r = run('Assignment 3', 'Write an essay about climate');
      expect(r.status, ClassificationStatus.suggested);
      expect(r.category, TaskCategory.essay);
      expect(r.ranked.first.score, closeTo(3.75, 1e-9));
    });

    test('a weak description-only match is not enough', () {
      expect(run('Assignment 3', 'Write a report').status,
          ClassificationStatus.insufficient);
    });

    test('a repeated keyword counts once', () {
      expect(run('Essay', 'essay essay essay').ranked.first.score,
          closeTo(5.0, 1e-9));
    });

    test('manual override beats the suggestion', () {
      final r = run('Write essay on climate change');
      expect(r.effective(null), TaskCategory.essay);
      expect(r.effective(TaskCategory.presentation), TaskCategory.presentation);
    });

    test('confidence is the winner share of total score', () {
      final r = run('Revise for chemistry exam');
      expect(r.confidence, closeTo(9.0 / 11.0, 1e-9));
    });
  });
}
