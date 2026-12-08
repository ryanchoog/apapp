import 'package:anti_procrastination/logic/navigation_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('starts on the Tasks tab', () {
    expect(NavigationProvider().index, AppTab.tasks.index);
  });

  test('select changes the tab and notifies once', () {
    final nav = NavigationProvider();
    var calls = 0;
    nav.addListener(() => calls++);
    nav.select(AppTab.focus.index);
    nav.select(AppTab.focus.index); // same tab: no change
    expect(nav.index, AppTab.focus.index);
    expect(calls, 1);
  });

  test('focusOnTask opens Focus and hands the task over exactly once', () {
    final nav = NavigationProvider()..focusOnTask(42);
    expect(nav.index, AppTab.focus.index);
    expect(nav.pendingFocusTaskId, 42);
    expect(nav.takePendingFocusTask(), 42);
    expect(nav.takePendingFocusTask(), isNull);
  });
}
