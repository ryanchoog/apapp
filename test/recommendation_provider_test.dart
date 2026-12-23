import 'package:anti_procrastination/logic/recommendation/recommendation_config.dart';
import 'package:anti_procrastination/logic/recommendation_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('starts in priority mode on the best recommendation', () {
    final p = RecommendationProvider();
    expect(p.mode, RecommendationMode.priority);
    expect(p.indexFor(3), 0);
    expect(p.indexFor(0), 0);
  });

  test('show another moves through the list and wraps around', () {
    final p = RecommendationProvider();
    var notified = 0;
    p.addListener(() => notified++);
    expect(p.indexFor(3), 0);
    p.showAnother();
    expect(p.indexFor(3), 1);
    p.showAnother();
    expect(p.indexFor(3), 2);
    p.showAnother();
    expect(p.indexFor(3), 0);
    expect(notified, 3);
  });

  test('changing the mode starts again from the best', () {
    final p = RecommendationProvider();
    p.indexFor(4);
    p.showAnother();
    p.showAnother();
    expect(p.indexFor(4), 2);
    p.setMode(RecommendationMode.quickStart);
    expect(p.mode, RecommendationMode.quickStart);
    expect(p.indexFor(4), 0);
  });

  test('selecting the same mode does nothing', () {
    final p = RecommendationProvider();
    var notified = 0;
    p.addListener(() => notified++);
    p.setMode(RecommendationMode.priority);
    expect(notified, 0);
  });

  test('a changed number of candidates resets the position', () {
    final p = RecommendationProvider();
    p.indexFor(3);
    p.showAnother();
    expect(p.indexFor(3), 1);
    expect(p.indexFor(2), 0, reason: 'a task was finished or added');
  });
}
