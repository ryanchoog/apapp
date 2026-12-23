import 'package:anti_procrastination/logic/recommendation/recommendation_config.dart';
import 'package:anti_procrastination/logic/recommendation/recommendation_engine.dart';
import 'package:anti_procrastination/logic/recommendation/recommendation_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 7, 12);
  DateTime ahead(num hours) =>
      now.add(Duration(microseconds: (hours * 3.6e9).round()));
  DateTime ago(num hours) =>
      now.subtract(Duration(microseconds: (hours * 3.6e9).round()));

  const engine = RecommendationEngine();

  Candidate cand({
    int id = 1,
    int? sub,
    DateTime? due,
    int? est,
    int? remaining,
    double progress = 0,
    DateTime? created,
    DateTime? started,
    String title = 'Step',
  }) =>
      Candidate(
        taskId: id,
        subtaskId: sub,
        title: title,
        taskTitle: 'Task $id',
        dueAt: due,
        estimatedMinutes: est,
        remainingMinutes: remaining,
        progress: progress,
        createdAt: created,
        startedAt: started,
      );

  // Scenarios whose expected values were worked out independently
  // (tools/verify_recommendation.py).
  final s1 = cand(id: 1, due: ahead(5), est: 45, remaining: 45, created: ago(24));
  final s2 = cand(id: 2, due: ahead(120), est: 5, remaining: 5, created: ago(72));
  final x = cand(
      id: 3,
      due: ahead(20),
      est: 10,
      remaining: 10,
      progress: 0.8,
      created: ago(100),
      started: ago(50));
  final y = cand(id: 4, due: ahead(30), est: 120, remaining: 600, created: ago(50));

  group('weights', () {
    test('are named constants that add up to 1', () {
      expect(priorityWeights.total, closeTo(1.0, 1e-12));
      expect(quickStartWeights.total, closeTo(1.0, 1e-12));
      expect(priorityWeights.urgency, 0.40);
      expect(priorityWeights.risk, 0.30);
      expect(priorityWeights.ease, 0.15);
      expect(priorityWeights.age, 0.15);
      expect(quickStartWeights.urgency, 0.20);
      expect(quickStartWeights.risk, 0.15);
      expect(quickStartWeights.ease, 0.50);
      expect(quickStartWeights.age, 0.15);
    });
  });

  group('urgency', () {
    test('overdue and the band edges', () {
      expect(urgencyScore(now.subtract(const Duration(seconds: 1)), now), 100);
      expect(urgencyScore(now, now), 95, reason: 'due right now is not overdue');
      expect(urgencyScore(ahead(6), now), 95);
      expect(urgencyScore(ahead(6).add(const Duration(seconds: 1)), now), 85);
      expect(urgencyScore(ahead(24), now), 85);
      expect(urgencyScore(ahead(24).add(const Duration(seconds: 1)), now), 65);
      expect(urgencyScore(ahead(72), now), 65);
      expect(urgencyScore(ahead(72).add(const Duration(seconds: 1)), now), 40);
      expect(urgencyScore(ahead(168), now), 40);
      expect(urgencyScore(ahead(168).add(const Duration(seconds: 1)), now), 20);
    });
    test('no deadline', () => expect(urgencyScore(null, now), 10));
  });

  group('ease of initiation', () {
    test('bands and unknown values', () {
      final expected = {
        1: 100, 5: 100, 6: 85, 15: 85, 16: 65, 25: 65, 26: 40, 45: 40, 46: 20, 480: 20,
      };
      expected.forEach((minutes, score) {
        expect(easeScore(minutes), score, reason: '$minutes min');
      });
      expect(easeScore(null), 50);
      expect(easeScore(0), 50);
      expect(easeScore(-5), 50);
    });
  });

  group('age', () {
    test('grows to 100 over 72 hours', () {
      expect(ageScore(now, null, now), 0);
      expect(ageScore(ago(24), null, now), closeTo(33.3333333, 1e-6));
      expect(ageScore(ago(36), null, now), closeTo(50, 1e-9));
      expect(ageScore(ago(72), null, now), closeTo(100, 1e-9));
      expect(ageScore(ago(500), null, now), 100);
    });
    test('zero once started, fallback when the creation time is missing', () {
      expect(ageScore(ago(100), ago(1), now), 0);
      expect(ageScore(null, null, now), 50);
      expect(ageScore(null, ago(1), now), 0);
    });
    test('a creation time in the future counts as zero', () {
      expect(ageScore(ahead(5), null, now), 0);
    });
  });

  group('completion risk heuristic', () {
    double risk(DateTime? due, int? remaining, [double progress = 0]) => riskScore(
        due: due, now: now, remainingMinutes: remaining, progress: progress);

    test('worked examples', () {
      expect(risk(ahead(5), 45), closeTo(60.0, 1e-6));
      expect(risk(ahead(24), 120), closeTo(33.333333, 1e-5));
      expect(risk(ahead(120), 5), closeTo(0.277778, 1e-5));
      expect(risk(ahead(48), 30), closeTo(4.166667, 1e-5));
      expect(risk(ahead(72), 600), closeTo(55.555556, 1e-5));
    });
    test('too little time is the maximum', () {
      expect(risk(ahead(3), 60), 100);
      expect(risk(now, 60), 100, reason: 'zero time left');
    });
    test('overdue is 100 and no deadline uses the fallback', () {
      expect(risk(ago(1), 30), 100);
      expect(risk(null, 30), 10);
    });
    test('progress lowers the risk by at most a quarter', () {
      expect(risk(ahead(5), 45, 0.5), closeTo(52.5, 1e-6));
      expect(risk(ahead(5), 45, 1), closeTo(45.0, 1e-6));
      expect(risk(ahead(5), 45, 7), closeTo(45.0, 1e-6), reason: 'progress is clamped');
    });
    test('unknown remaining effort uses the default task length', () {
      expect(risk(ahead(5), null), closeTo(80.0, 1e-6));
      expect(risk(ahead(5), 0), closeTo(80.0, 1e-6));
    });
  });

  group('scores', () {
    test('priority formula', () {
      final r = engine.rank([s1, s2], mode: RecommendationMode.priority, now: now);
      expect(r.first.taskId, 1);
      expect(r[0].score, closeTo(67.0, 1e-6));
      expect(r[1].score, closeTo(46.083333, 1e-5));
    });

    test('quick-start formula', () {
      final r = engine.rank([s1, s2], mode: RecommendationMode.quickStart, now: now);
      expect(r.first.taskId, 2);
      expect(r[0].score, closeTo(73.041667, 1e-5));
      expect(r[1].score, closeTo(53.0, 1e-6));
    });

    test('factor scores are exposed on each result', () {
      final r = engine.best([s1], mode: RecommendationMode.priority, now: now)!;
      expect(r.factors.urgency, 95);
      expect(r.factors.risk, closeTo(60, 1e-6));
      expect(r.factors.ease, 40);
      expect(r.factors.age, closeTo(33.3333333, 1e-6));
      expect(r.taskId, 1);
      expect(r.subtaskId, isNull);
    });

    test('a subtask recommendation carries both ids', () {
      final r = engine.best([cand(id: 9, sub: 42, due: ahead(5), est: 10)],
          mode: RecommendationMode.priority, now: now)!;
      expect(r.taskId, 9);
      expect(r.subtaskId, 42);
    });

    test('the two modes can disagree on the same candidates', () {
      final p = engine.best([s1, s2], mode: RecommendationMode.priority, now: now)!;
      final q = engine.best([s1, s2], mode: RecommendationMode.quickStart, now: now)!;
      expect(p.taskId, isNot(q.taskId));
    });

    test('priority prefers urgent work, quick start prefers short steps', () {
      final urgentLong = cand(id: 1, due: ahead(4), est: 90, remaining: 90, created: ago(1));
      final laterShort = cand(id: 2, due: ahead(100), est: 5, remaining: 5, created: ago(1));
      expect(
          engine.best([laterShort, urgentLong], mode: RecommendationMode.priority, now: now)!.taskId,
          1);
      expect(
          engine.best([urgentLong, laterShort], mode: RecommendationMode.quickStart, now: now)!.taskId,
          2);
    });

    test('overdue ranks above due later, all else equal', () {
      final overdue = cand(id: 1, due: ago(2), est: 30, remaining: 30, created: ago(10));
      final later = cand(id: 2, due: ahead(200), est: 30, remaining: 30, created: ago(10));
      expect(engine.rank([later, overdue], mode: RecommendationMode.priority, now: now).first.taskId, 1);
    });

    test('a task with no deadline ranks below one with a nearby deadline', () {
      final none = cand(id: 1, est: 30, created: ago(10));
      final soon = cand(id: 2, due: ahead(20), est: 30, remaining: 30, created: ago(10));
      expect(engine.rank([none, soon], mode: RecommendationMode.priority, now: now).first.taskId, 2);
    });

    test('missing duration and missing timestamps use the documented fallbacks', () {
      final r = engine.best([cand(id: 1, due: ahead(48))],
          mode: RecommendationMode.priority, now: now)!;
      expect(r.factors.ease, 50);
      expect(r.factors.age, 50);
    });

    test('no candidates gives an empty ranking and no best', () {
      expect(engine.rank(const [], mode: RecommendationMode.priority, now: now), isEmpty);
      expect(engine.best(const [], mode: RecommendationMode.quickStart, now: now), isNull);
    });
  });

  group('score boundaries', () {
    test('the maximum is exactly 100 in both modes', () {
      final top = cand(due: ago(1), est: 5, remaining: 500, created: ago(200));
      for (final mode in RecommendationMode.values) {
        expect(engine.best([top], mode: mode, now: now)!.score, closeTo(100, 1e-9));
      }
    });

    test('every score and factor stays within 0 to 100', () {
      final dues = <DateTime?>[null, ago(500), ago(0.01), now, ahead(0.5), ahead(5),
          ahead(30), ahead(80), ahead(200), ahead(5000)];
      final ests = <int?>[null, 0, -3, 1, 5, 20, 40, 100, 600];
      final remainings = <int?>[null, 0, 10, 600, 100000];
      final progresses = [0.0, 0.5, 1.0];
      final createds = <DateTime?>[null, now, ago(10), ago(5000), ahead(10)];
      final starteds = <DateTime?>[null, ago(1)];
      var count = 0;
      for (final d in dues) {
        for (final e in ests) {
          for (final rem in remainings) {
            for (final p in progresses) {
              for (final c in createds) {
                for (final st in starteds) {
                  final cd = cand(due: d, est: e, remaining: rem, progress: p, created: c, started: st);
                  for (final mode in RecommendationMode.values) {
                    final r = engine.best([cd], mode: mode, now: now)!;
                    expect(r.score, inInclusiveRange(0, 100));
                    for (final f in [r.factors.urgency, r.factors.risk, r.factors.ease, r.factors.age]) {
                      expect(f, inInclusiveRange(0, 100));
                    }
                    count++;
                  }
                }
              }
            }
          }
        }
      }
      expect(count, greaterThan(5000));
    });

    test('the lowest possible priority score is 10', () {
      final worst = cand(est: 100, created: now, started: ago(1));
      expect(engine.best([worst], mode: RecommendationMode.priority, now: now)!.score,
          closeTo(10.0, 1e-9));
    });
  });

  group('deterministic tie-breaking', () {
    Recommendation rec(Candidate c) => Recommendation(
          candidate: c,
          mode: RecommendationMode.priority,
          score: 50,
          factors: const FactorScores(urgency: 0, risk: 0, ease: 0, age: 0),
          reasons: const [],
        );

    List<int> order(List<Candidate> cs) {
      final list = cs.map(rec).toList()..sort(compareRecommendations);
      return [for (final r in list) r.taskId];
    }

    test('earlier deadline first, no deadline last', () {
      expect(order([cand(id: 1), cand(id: 2, due: ahead(50)), cand(id: 3, due: ahead(10))]),
          [3, 2, 1]);
    });
    test('then shorter estimate, unknown last', () {
      final d = ahead(10);
      expect(order([cand(id: 1, due: d), cand(id: 2, due: d, est: 30), cand(id: 3, due: d, est: 10)]),
          [3, 2, 1]);
    });
    test('then earlier creation, unknown last', () {
      final d = ahead(10);
      expect(
          order([
            cand(id: 1, due: d, est: 5),
            cand(id: 2, due: d, est: 5, created: ago(1)),
            cand(id: 3, due: d, est: 5, created: ago(9)),
          ]),
          [3, 2, 1]);
    });
    test('then record id, task before step ids', () {
      expect(order([cand(id: 5), cand(id: 2), cand(id: 9)]), [2, 5, 9]);
      final list = [cand(id: 1, sub: 8), cand(id: 1, sub: 3), cand(id: 1)]
          .map(rec)
          .toList()
        ..sort(compareRecommendations);
      expect([for (final r in list) r.subtaskId], [null, 3, 8]);
    });
    test('the same input always gives the same output', () {
      final input = [s1, s2, x, y];
      final a = engine.rank(input, mode: RecommendationMode.priority, now: now);
      final b = engine.rank(input.reversed.toList(), mode: RecommendationMode.priority, now: now);
      expect([for (final r in a) r.taskId], [for (final r in b) r.taskId]);
    });
  });

  group('comparison with the old deadline-only behaviour', () {
    test('the baseline picks the nearest deadline', () {
      expect(deadlineOnlyOrder([y, x]).first.taskId, 3);
      expect(deadlineOnlyOrder([cand(id: 1), cand(id: 2, due: ahead(900))]).first.taskId, 2);
    });
    test('without deadlines, the newest task comes first (as before)', () {
      final older = cand(id: 1, created: ago(50));
      final newer = cand(id: 2, created: ago(5));
      expect(deadlineOnlyOrder([older, newer]).first.taskId, 2);
    });

    test('scenario: nearly-done task due sooner vs long untouched task due later', () {
      // Deadline-only sends the student to X. The engine in priority mode
      // notices that Y has far more work for the time left.
      final px = engine.rank([x, y], mode: RecommendationMode.priority, now: now);
      expect(px.firstWhere((r) => r.taskId == 3).score, closeTo(47.55, 1e-6));
      expect(px.firstWhere((r) => r.taskId == 4).score, closeTo(69.416667, 1e-5));
      expect(px.first.taskId, 4);
      expect(deadlineOnlyOrder([x, y]).first.taskId, 3);

      final qx = engine.rank([x, y], mode: RecommendationMode.quickStart, now: now);
      expect(qx.first.taskId, 3, reason: 'quick start favours the short step');
      expect(qx.firstWhere((r) => r.taskId == 3).score, closeTo(59.9, 1e-6));
    });

    test('scenario: engine and baseline can agree', () {
      expect(deadlineOnlyOrder([s1, s2]).first.taskId,
          engine.best([s1, s2], mode: RecommendationMode.priority, now: now)!.taskId);
    });
  });

  group('reasons', () {
    test('urgent medium task in priority mode', () {
      final r = engine.best([s1], mode: RecommendationMode.priority, now: now)!;
      expect(r.reasons.map((e) => e.kind), [ReasonKind.dueWithin6Hours, ReasonKind.tightTime]);
    });
    test('short, old task in quick-start mode', () {
      final r = engine.best([s2], mode: RecommendationMode.quickStart, now: now)!;
      expect(r.reasons.map((e) => e.kind), [ReasonKind.shortStep, ReasonKind.notStarted]);
      expect(r.reasons[0].value, 5);
      expect(r.reasons[1].value, 3);
    });
    test('overdue is stated first', () {
      final r = engine.best([cand(due: ago(3), est: 60, remaining: 60, created: ago(5))],
          mode: RecommendationMode.priority, now: now)!;
      expect(r.reasons.first.kind, ReasonKind.overdue);
    });
    test('falls back to best match when nothing stands out', () {
      final r = engine.best([cand(est: 30, created: ago(1))],
          mode: RecommendationMode.priority, now: now)!;
      expect(r.reasons.map((e) => e.kind), [ReasonKind.bestMatch]);
    });
    test('at most three reasons', () {
      final r = engine.best([cand(due: ago(1), est: 5, remaining: 500, created: ago(200))],
          mode: RecommendationMode.priority, now: now)!;
      expect(r.reasons.length, lessThanOrEqualTo(3));
    });
    test('wording lives in a separate formatter', () {
      expect(reasonText(const Reason(ReasonKind.overdue)), 'Already past its deadline');
      expect(reasonText(const Reason(ReasonKind.shortStep, 5)),
          'Short step (about 5 min), easy to start');
      expect(reasonText(const Reason(ReasonKind.notStarted, 3)),
          'Not started yet, waiting 3 days');
      expect(reasonText(const Reason(ReasonKind.notStarted, 1)),
          'Not started yet, waiting 1 day');
      expect(reasonText(const Reason(ReasonKind.notStarted, 0)), 'Not started yet');
      for (final k in ReasonKind.values) {
        expect(reasonText(Reason(k, 2)), isNotEmpty);
      }
      expect(effortText(null), 'Time not estimated');
      expect(effortText(10), 'About 10 min');
      expect(effortText(120), 'About 2 h');
      expect(effortText(135), 'About 2 h 15 min');
    });
  });

  group('urgent deadlines stay visible', () {
    test('returns the most urgent candidate only if it is urgent enough', () {
      expect(mostUrgentCandidate([s1, s2], now)!.taskId, 1);
      expect(mostUrgentCandidate([s2, y], now), isNull,
          reason: 'due in 30 h is not urgent enough');
      expect(mostUrgentCandidate(const [], now), isNull);
    });
  });
}
