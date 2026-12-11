import '../../data/models/task_category.dart';

/// One suggested step: an action sentence and a base duration in minutes.
class StepTemplate {
  const StepTemplate(this.title, this.minutes);

  final String title;
  final int minutes;
}

/// Step templates per category. The FIRST step of each list is the small
/// "start here" step: it stays short and is never scaled by difficulty.
const Map<TaskCategory, List<StepTemplate>> stepTemplates = {
  TaskCategory.essay: [
    StepTemplate('Write down the essay question and your first ideas', 5),
    StepTemplate('Find three to five reliable sources', 30),
    StepTemplate('Read your sources and highlight key points', 45),
    StepTemplate('Draft a thesis statement', 15),
    StepTemplate('Outline the main arguments and structure', 20),
    StepTemplate('Write the introduction', 25),
    StepTemplate('Write the body paragraphs', 60),
    StepTemplate('Write the conclusion', 20),
    StepTemplate('Revise for clarity and flow', 30),
    StepTemplate('Proofread and format your references', 20),
  ],
  TaskCategory.researchReport: [
    StepTemplate('Write down the research question or brief', 5),
    StepTemplate('Search for sources using keywords', 20),
    StepTemplate('Read the key sources', 60),
    StepTemplate('Take notes and summarise each source', 40),
    StepTemplate('Outline the report sections', 20),
    StepTemplate('Draft the introduction and aims', 30),
    StepTemplate('Write the methods and findings', 60),
    StepTemplate('Draft the discussion and conclusion', 40),
    StepTemplate('Compile references and proofread', 30),
  ],
  TaskCategory.programming: [
    StepTemplate('Write down the requirements from the brief', 5),
    StepTemplate('Split the requirements into features', 15),
    StepTemplate('Sketch the design or pseudocode', 20),
    StepTemplate('Set up the project and version control', 15),
    StepTemplate('Implement the core feature', 60),
    StepTemplate('Implement the remaining features', 60),
    StepTemplate('Test the program and fix bugs', 40),
    StepTemplate('Clean up and comment the code', 20),
    StepTemplate('Write the README or submission notes', 15),
  ],
  TaskCategory.examRevision: [
    StepTemplate('List the topics the exam covers', 5),
    StepTemplate('Gather notes, slides and past papers', 15),
    StepTemplate('Rank the topics by how confident you feel', 10),
    StepTemplate('Summarise the weakest topic in your own words', 40),
    StepTemplate('Make flashcards or summary sheets', 30),
    StepTemplate('Attempt a past paper under timed conditions', 60),
    StepTemplate('Review mistakes and revisit weak areas', 30),
    StepTemplate('Skim the key points one last time', 20),
  ],
  TaskCategory.presentation: [
    StepTemplate('Write down the main message in one sentence', 5),
    StepTemplate('Research the key points', 30),
    StepTemplate('Outline the structure of the talk', 15),
    StepTemplate('Draft the slides', 45),
    StepTemplate('Add visuals and simplify the text', 25),
    StepTemplate('Write speaker notes', 20),
    StepTemplate('Rehearse out loud and time yourself', 25),
    StepTemplate('Prepare answers to likely questions', 15),
  ],
  TaskCategory.labReport: [
    StepTemplate('Gather your lab notes and raw data', 5),
    StepTemplate('Process the data and tabulate results', 30),
    StepTemplate('Create graphs and figures', 30),
    StepTemplate('Write the introduction and aim', 25),
    StepTemplate('Write the method section', 20),
    StepTemplate('Write the results section', 25),
    StepTemplate('Discuss the results and sources of error', 35),
    StepTemplate('Write the conclusion', 15),
    StepTemplate('Format references and proofread', 20),
  ],
  TaskCategory.general: [
    StepTemplate('Write down exactly what needs to be done', 5),
    StepTemplate('List the materials or information you need', 10),
    StepTemplate('Split the work into two or three parts', 10),
    StepTemplate('Complete the first part', 30),
    StepTemplate('Complete the remaining parts', 45),
    StepTemplate('Check the work against the requirements', 15),
    StepTemplate('Submit or hand in the finished work', 5),
  ],
};

/// Verbs every suggested step may start with (checked by a unit test).
const Set<String> actionVerbs = {
  'add',
  'attempt',
  'check',
  'clean',
  'compile',
  'complete',
  'create',
  'discuss',
  'draft',
  'find',
  'format',
  'gather',
  'implement',
  'list',
  'make',
  'outline',
  'prepare',
  'process',
  'proofread',
  'rank',
  'read',
  'rehearse',
  'research',
  'review',
  'revise',
  'search',
  'set',
  'sketch',
  'skim',
  'split',
  'submit',
  'summarise',
  'take',
  'test',
  'write',
};
