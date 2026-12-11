import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/models/task_category.dart';
import '../logic/planning/duration_rules.dart';
import '../logic/planning/suggestion_draft.dart';
import '../logic/planning/task_classifier.dart';
import '../logic/planning/task_decomposer.dart';
import '../logic/task_provider.dart';
import 'task_detail_screen.dart';

/// New-task form with the offline decomposition assistant (Iteration 5).
///
/// The student can ignore the assistant completely: tapping "Create task"
/// without generating suggestions behaves exactly like before. Suggested steps
/// live only in this screen's state until the task is created.
class CreateTaskScreen extends StatefulWidget {
  const CreateTaskScreen({super.key});

  @override
  State<CreateTaskScreen> createState() => _CreateTaskScreenState();
}

class _CreateTaskScreenState extends State<CreateTaskScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _classifier = const TaskClassifier();
  final _decomposer = const TaskDecomposer();

  ClassificationResult _classification = const ClassificationResult(
    status: ClassificationStatus.empty,
    category: TaskCategory.general,
  );

  /// Set when the student taps a category chip; it beats the suggestion.
  TaskCategory? _manualCategory;
  Difficulty? _difficulty;

  /// Null until the student asks for suggestions (or after "Reject all").
  List<SuggestionDraft>? _drafts;

  /// The category and difficulty the current drafts were generated for.
  (TaskCategory, Difficulty?)? _draftedFor;
  int _nextDraftId = 0;
  bool _saving = false;

  TaskCategory get _category => _classification.effective(_manualCategory);

  @override
  void initState() {
    super.initState();
    _titleCtrl.addListener(_reclassify);
    _descCtrl.addListener(_reclassify);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _reclassify() {
    final result = _classifier.classify(
      title: _titleCtrl.text,
      description: _descCtrl.text,
    );
    setState(() => _classification = result);
  }

  void _generate() {
    final suggestions = _decomposer.generate(
      title: _titleCtrl.text,
      category: _category,
      difficulty: _difficulty,
    );
    setState(() {
      _drafts = draftsFromSuggestions(suggestions, startId: _nextDraftId);
      _nextDraftId += suggestions.length;
      _draftedFor = (_category, _difficulty);
    });
  }

  void _rejectAll() {
    setState(() {
      _drafts = null;
      _draftedFor = null;
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final drafts = _drafts;
    if (drafts != null && !draftsCanBeSaved(drafts)) return;

    setState(() => _saving = true);
    final provider = context.read<TaskProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await provider.createTask(
        title: _titleCtrl.text,
        description: _descCtrl.text,
        category: _category,
        difficulty: _difficulty,
        subtasks: drafts == null ? const [] : draftsToNewSubtasks(drafts),
      );
      if (!mounted) return;
      // Jump straight to the task: starting small is the point.
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => TaskDetailScreen(taskId: id)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save the task. Please try again.')),
      );
    }
  }

  String get _categoryHint {
    final manual = _manualCategory;
    if (manual != null) return 'You chose ${manual.label}.';
    final text = _classification.explanation;
    return text.isEmpty
        ? 'A category is suggested as you type. You can change it.'
        : text;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final drafts = _drafts;
    final titleFilled = _titleCtrl.text.trim().isNotEmpty;
    final saveable = drafts == null || draftsCanBeSaved(drafts);
    final accepted = drafts == null ? 0 : selectedDraftCount(drafts);

    return Scaffold(
      appBar: AppBar(title: const Text('New task')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _titleCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'What do you need to get done?',
                hintText: 'e.g. Write the Chapter 2 report',
                border: OutlineInputBorder(),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Please enter a task title'
                  : null,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'Any details that help, such as the topic or the brief',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 20),
            Text('Category', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(_categoryHint, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final c in TaskCategory.values)
                  ChoiceChip(
                    label: Text(c.label),
                    selected: _category == c,
                    onSelected: (_) => setState(() => _manualCategory = c),
                  ),
              ],
            ),
            if (_manualCategory != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _manualCategory = null),
                  child: const Text('Use the automatic suggestion'),
                ),
              ),
            const SizedBox(height: 16),
            Text('Difficulty (optional)', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<Difficulty>(
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              segments: [
                for (final d in Difficulty.values)
                  ButtonSegment<Difficulty>(value: d, label: Text(d.label)),
              ],
              selected: {if (_difficulty != null) _difficulty!},
              onSelectionChanged: (s) =>
                  setState(() => _difficulty = s.isEmpty ? null : s.first),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: titleFilled ? _generate : null,
              icon: const Icon(Icons.auto_awesome),
              label: Text(drafts == null ? 'Suggest steps' : 'Regenerate steps'),
            ),
            if (!titleFilled)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Enter a title to get suggested steps.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            if (drafts != null) _buildPreview(theme, drafts, accepted),
            const SizedBox(height: 20),
            if (!saveable)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Fix the highlighted steps, or untick them, to continue.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
              ),
            FilledButton(
              onPressed: (_saving || !saveable) ? null : _submit,
              child: Text(accepted > 0
                  ? 'Create task with $accepted step${accepted == 1 ? '' : 's'}'
                  : 'Create task'),
            ),
            const SizedBox(height: 8),
            Text(
              'You can always add or edit steps yourself after creating the task.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(ThemeData theme, List<SuggestionDraft> drafts, int accepted) {
    final stale = _draftedFor != (_category, _difficulty);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Suggested steps', style: theme.textTheme.titleMedium),
                ),
                TextButton(onPressed: _rejectAll, child: const Text('Reject all')),
              ],
            ),
            Text(
              '$accepted of ${drafts.length} steps | about '
              '${formatMinutes(draftsTotalMinutes(drafts))}',
              style: theme.textTheme.bodySmall,
            ),
            if (stale)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'The category or difficulty changed. Tap "Regenerate steps" to update these.',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.tertiary),
                ),
              ),
            const SizedBox(height: 8),
            for (final d in drafts)
              _SuggestionRow(
                key: ValueKey('draft-${d.id}'),
                draft: d,
                onChanged: () => setState(() {}),
              ),
            const SizedBox(height: 4),
            Text(
              'Nothing is saved until you tap Create task. Edit, untick or reject any step.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// One editable suggestion: checkbox, title and estimated minutes.
class _SuggestionRow extends StatefulWidget {
  const _SuggestionRow({super.key, required this.draft, required this.onChanged});

  final SuggestionDraft draft;
  final VoidCallback onChanged;

  @override
  State<_SuggestionRow> createState() => _SuggestionRowState();
}

class _SuggestionRowState extends State<_SuggestionRow> {
  late final TextEditingController _title =
      TextEditingController(text: widget.draft.title);
  late final TextEditingController _minutes =
      TextEditingController(text: '${widget.draft.minutes ?? ''}');

  @override
  void dispose() {
    _title.dispose();
    _minutes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Checkbox(
              value: d.selected,
              onChanged: (v) {
                d.selected = v ?? false;
                widget.onChanged();
              },
            ),
          ),
          Expanded(
            child: TextField(
              controller: _title,
              enabled: d.selected,
              minLines: 1,
              maxLines: null,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                helperText: d.isFirstStep ? 'Small first step: start here' : null,
                errorText: d.selected && !d.hasValidTitle ? 'Enter a title' : null,
              ),
              onChanged: (v) {
                d.title = v;
                widget.onChanged();
              },
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: TextField(
              controller: _minutes,
              enabled: d.selected,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                suffixText: 'min',
                errorText: d.selected && !d.hasValidMinutes
                    ? '$minStepMinutes-$maxStepMinutes'
                    : null,
              ),
              onChanged: (v) {
                d.minutes = parseMinutes(v);
                widget.onChanged();
              },
            ),
          ),
        ],
      ),
    );
  }
}
