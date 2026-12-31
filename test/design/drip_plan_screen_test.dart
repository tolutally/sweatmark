import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sweatmark/ai/ai_workers.dart';
import 'package:sweatmark/data/exercise_catalog.dart';
import 'package:sweatmark/models/coach_data.dart';
import 'package:sweatmark/models/template_model.dart';
import 'package:sweatmark/models/user_goals.dart';
import 'package:sweatmark/models/user_settings.dart';
import 'package:sweatmark/models/workout_model.dart';
import 'package:sweatmark/screens/drip_plan_screen.dart';
import 'package:sweatmark/services/drip_planner.dart';
import 'package:sweatmark/state/settings_notifier.dart';
import 'package:sweatmark/state/template_notifier.dart';
import 'package:sweatmark/state/workout_notifier.dart';
import 'package:sweatmark/theme/app_theme.dart';

const _capture = bool.fromEnvironment('CAPTURE_DESIGN');

class _Settings extends ChangeNotifier implements SettingsNotifier {
  @override
  final UserSettings userSettings = const UserSettings(
      weeklyGoals: {'2026-01-01': 3},
      goals: UserGoals(
          mainGoal: MainGoal.buildMuscle,
          level: TrainingLevel.beginner,
          place: TrainingPlace.gym));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Workouts extends ChangeNotifier implements WorkoutNotifier {
  @override
  List<WorkoutLog> get workoutHistory => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Templates extends ChangeNotifier implements TemplateNotifier {
  final saved = <(String, String?, List<TemplateExercise>)>[];
  final folders = <String>[];
  @override
  List<TemplateCollection> get collections => const [];
  @override
  Future<TemplateCollection?> createCollection(
      {required String name,
      String? description,
      TemplateIcon icon = TemplateIcon.dumbbell}) async {
    folders.add(name);
    return TemplateCollection(id: 'f1', userId: 'u', name: name, icon: icon);
  }

  @override
  Future<WorkoutTemplate?> createTemplate(
      {required String name,
      required List<TemplateExercise> exercises,
      String? description,
      TemplateIcon icon = TemplateIcon.dumbbell,
      WorkoutSchedule? schedule,
      String? collectionId}) async {
    saved.add((name, collectionId, exercises));
    return _fakeTemplate(name);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

WorkoutTemplate _fakeTemplate(String name) => WorkoutTemplate(
    id: name,
    userId: 'u',
    name: name,
    exercises: const [],
    createdAt: DateTime(2026));

final _shot = GlobalKey();

Future<_Templates> _pump(WidgetTester tester, PlanAi? ai) async {
  tester.view.physicalSize = const Size(390, 844) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final equipment = <String, String>{};
  await tester.runAsync(() async {
    for (final e in await ExerciseCatalog.load()) {
      equipment[e.id] = e.equipment;
    }
    if (_capture) {
      final font = FontLoader('General Sans');
      for (final style in ['Regular', 'Medium', 'Semibold', 'Bold']) {
        font.addFont(rootBundle
            .load('assets/fonts/general_sans/GeneralSans-$style.otf'));
      }
      await font.load();
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    }
  });
  final coach = CoachData.parse(
      File('assets/coach/patterns.json').readAsStringSync(),
      File('assets/coach/skeletons.json').readAsStringSync());
  final templates = _Templates();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsNotifier>.value(value: _Settings()),
      ChangeNotifierProvider<WorkoutNotifier>.value(value: _Workouts()),
      ChangeNotifierProvider<TemplateNotifier>.value(value: templates),
    ],
    child: MaterialApp(
      theme: lightTheme,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: RepaintBoundary(
        key: _shot,
        child: DripPlanScreen(
            planner: () async => DripPlanner(coach, equipment, ai: ai)),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return templates;
}

Future<void> _save(WidgetTester tester, String name) async {
  if (!_capture) return;
  await tester.runAsync(() async {
    final boundary =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('${Directory.systemTemp.path}/$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('without AI, code builds a plan; Use saves it as routines',
      (tester) async {
    Future<Map<String, dynamic>> down(
            {required String skeletonId,
            required List<String> goals,
            required String level,
            required String place,
            required int weeklyWorkouts,
            required Map<String, List<String>> shortlist,
            List<String> avoid = const [],
            String? name}) async =>
        throw const AiUnavailable('down');
    final templates = await _pump(tester, down);
    expect(find.text('Full body, 3 days'), findsNothing);
    expect(find.textContaining('Built from Drip’s training rules'),
        findsOneWidget);
    final first =
        tester.widget<Text>(find.byKey(const ValueKey('plan-name'))).data;
    await _save(tester, 'drip_plan');

    // A swap changes the first exercise.
    final row = find.byKey(const ValueKey('plan-row-0-0'));
    String rowName() => tester
        .widgetList<Text>(find.descendant(of: row, matching: find.byType(Text)))
        .first
        .data!;
    final before = rowName();
    await tester
        .tap(find.descendant(of: row, matching: find.byTooltip('Swap')));
    await tester.pump();
    expect(rowName(), isNot(before));

    // Show me another gives a different plan.
    await tester.tap(find.byKey(const ValueKey('plan-another')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('plan-name'))).data,
        isNot(first));

    await tester.tap(find.byKey(const ValueKey('plan-use')));
    await tester.pumpAndSettle();
    expect(templates.folders, [dripPlanCollection]);
    expect(templates.saved, isNotEmpty);
    for (final (_, folder, exercises) in templates.saved) {
      expect(folder, 'f1');
      expect(exercises, isNotEmpty);
      expect(exercises.first.name, isNot(startsWith('gg:')));
      expect(exercises.first.notes, contains('reps'));
    }
  });

  testWidgets('with AI, Drip’s words and reasons show', (tester) async {
    late Map<String, List<String>> sent;
    Future<Map<String, dynamic>> ai(
        {required String skeletonId,
        required List<String> goals,
        required String level,
        required String place,
        required int weeklyWorkouts,
        required Map<String, List<String>> shortlist,
        List<String> avoid = const [],
        String? name}) async {
      sent = shortlist;
      expect(goals, ['buildMuscle']);
      expect(level, 'beginner');
      final id = shortlist['squat']!.first;
      return jsonDecode(jsonEncode({
        'skeletonId': skeletonId,
        'planName': '3-day full body',
        'reply': 'A simple start that builds every muscle.',
        'days': 3,
        'source': 'ai',
        'workouts': [
          {
            'name': 'Day A',
            'exercises': [
              {
                'id': id,
                'pattern': 'squat',
                'sets': 2,
                'repsLow': 8,
                'repsHigh': 12,
                'rest': 90,
                'why': 'Easy to learn',
                'alternatives': shortlist['squat']!.skip(1).toList()
              },
            ]
          }
        ],
      })) as Map<String, dynamic>;
    }

    await _pump(tester, ai);
    expect(sent.values.every((ids) => ids.isNotEmpty), isTrue);
    expect(find.text('3-day full body'), findsOneWidget);
    expect(find.textContaining('Easy to learn'), findsOneWidget);
    expect(find.textContaining('Picked by Drip'), findsOneWidget);
  });
}
