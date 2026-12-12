import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

const uuid = Uuid();
String dayKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);
DateTime dayDate(DateTime d) => DateTime(d.year, d.month, d.day);
String get todayKey => dayKey(DateTime.now());
String get timestamp => DateTime.now().toUtc().toIso8601String();
Map<String, dynamic> objectJson(String value) =>
    Map<String, dynamic>.from(jsonDecode(value) as Map);
const defaultCategories = [
  'Work',
  'Personal',
  'Health',
  'Learning',
  'Finance',
  'Family',
  'Shopping',
  'Personal Growth',
];
const priorities = ['High', 'Medium', 'Low'];
int priorityPoints(String priority) => switch (priority) {
  'High' => 5,
  'Low' => 1,
  _ => 3,
};
Color priorityColor(String priority) => switch (priority) {
  'High' => const Color(0xFFC56B5C),
  'Low' => const Color(0xFF16805D),
  _ => const Color(0xFFE8B44C),
};

class Task {
  Task({
    required this.id,
    required this.title,
    required this.day,
    this.priority = 'Medium',
    this.category = 'Personal',
    this.status = 'pending',
    this.description = '',
    this.notes = '',
    this.top = false,
    this.rank = 0,
    this.created = '',
    this.updated = '',
    this.completed,
    this.source,
    this.recurrenceId,
    this.occurrence,
    this.movedTo,
    this.deleted = false,
    this.subtasks = const [],
    this.checklist,
    this.estimatedMinutes,
    this.goalId,
    this.inboxId,
  });
  final String id,
      title,
      day,
      priority,
      category,
      status,
      description,
      notes,
      created,
      updated;
  final bool top, deleted;
  final int rank;
  final int? estimatedMinutes;
  final String? goalId, inboxId;
  final String? completed, source, recurrenceId, occurrence, movedTo;
  final List<Map<String, dynamic>> subtasks;
  final Map<String, dynamic>? checklist;
  bool get pending => status == 'pending';
  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'day': day,
    'priority': priority,
    'category': category,
    'status': status,
    'description': description,
    'notes': notes,
    'top': top,
    'rank': rank,
    'created': created,
    'updated': updated,
    'completed': completed,
    'source': source,
    'recurrenceId': recurrenceId,
    'occurrence': occurrence,
    'movedTo': movedTo,
    'deleted': deleted,
    'subtasks': subtasks,
    'checklist': checklist,
    'estimatedMinutes': estimatedMinutes,
    'goalId': goalId,
    'inboxId': inboxId,
  };
  factory Task.fromMap(Map<String, dynamic> m) => Task(
    id: m['id'],
    title: m['title'],
    day: m['day'],
    priority: m['priority'] ?? 'Medium',
    category: m['category'] ?? 'Personal',
    status: m['status'] ?? 'pending',
    description: m['description'] ?? '',
    notes: m['notes'] ?? '',
    top: m['top'] ?? false,
    rank: m['rank'] ?? 0,
    created: m['created'] ?? '',
    updated: m['updated'] ?? '',
    completed: m['completed'],
    source: m['source'],
    recurrenceId: m['recurrenceId'],
    occurrence: m['occurrence'],
    movedTo: m['movedTo'],
    deleted: m['deleted'] ?? false,
    subtasks: (m['subtasks'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList(),
    estimatedMinutes: m['estimatedMinutes'] as int?,
    goalId: m['goalId'] as String?,
    inboxId: m['inboxId'] as String?,
    checklist: m['checklist'] == null
        ? null
        : Map<String, dynamic>.from(m['checklist']),
  );
  Task copy(Map<String, dynamic> changes) =>
      Task.fromMap({...toMap(), ...changes});
}

class AppSettings {
  AppSettings([Map<String, dynamic>? values])
    : data = {...defaults, ...?values};
  final Map<String, dynamic> data;
  static const defaults = <String, dynamic>{
    'onboarded': false,
    'theme': 'system',
    'defaultPriority': 'Medium',
    'defaultCategory': 'Personal',
    'morning': 420,
    'afternoon': 780,
    'evening': 1080,
    'review': 1260,
    'morningEnabled': true,
    'afternoonEnabled': true,
    'eveningEnabled': true,
    'reviewEnabled': true,
    'noTaskInterval': 30,
    'pendingInterval': 30,
    'snooze': 30,
    'quietStart': 1380,
    'quietEnd': 420,
    'activeDays': [1, 2, 3, 4, 5, 6, 7],
    'weekends': true,
    'vacation': false,
    'sound': true,
    'vibration': true,
    'motivation': true,
    'weeklyReport': true,
    'reflectionReminder': true,
    'autoCarry': false,
    'haptics': true,
    'reducedMotion': false,
  };
  bool flag(String key) => data[key] == true;
  int number(String key) => (data[key] as num).toInt();
  String text(String key) => data[key].toString();
  bool active(DateTime date) =>
      (data['activeDays'] as List).contains(date.weekday) &&
      (flag('weekends') || date.weekday < 6);
}

class DaySummary {
  DaySummary(this.day, this.tasks, {this.skipped = false, this.active = true});
  final String day;
  final List<Task> tasks;
  final bool skipped, active;
  int get planned => tasks.length;
  int get completed => tasks.where((t) => t.status == 'completed').length;
  int get pending => tasks.where((t) => t.pending).length;
  int get cancelled => tasks.where((t) => t.status == 'cancelled').length;
  int get rescheduled => tasks.where((t) => t.status == 'rescheduled').length;
  double get rate => planned == 0 ? 0 : completed / planned;
  double get weighted => tasks.isEmpty
      ? 0
      : tasks
                .where((t) => t.status == 'completed')
                .fold<int>(0, (v, t) => v + priorityPoints(t.priority)) /
            tasks.fold<int>(0, (v, t) => v + priorityPoints(t.priority));
  bool get perfect => planned > 0 && completed == planned && !skipped && active;
  String get status => skipped
      ? 'Skipped'
      : !active
      ? 'Inactive'
      : planned == 0
      ? 'Unplanned'
      : perfect
      ? 'Completed'
      : day.compareTo(todayKey) > 0
      ? 'Planned'
      : completed > 0
      ? 'Partial'
      : day == todayKey
      ? 'In progress'
      : 'Missed';
}

DateTime weekStart(DateTime date) =>
    DateTime(date.year, date.month, date.day - date.weekday + 1);
bool goalContains(Map<String, dynamic> goal, String day) =>
    day.compareTo(goal['week'] as String) >= 0 &&
    day.compareTo(
          dayKey(DateTime.parse(goal['week']).add(const Duration(days: 6))),
        ) <=
        0;
int goalProgress(Map<String, dynamic> goal, List<Task> tasks) => tasks
    .where(
      (t) =>
          t.goalId == goal['id'] &&
          t.status == 'completed' &&
          goalContains(goal, t.day),
    )
    .length;
