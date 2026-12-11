import 'package:sqflite/sqflite.dart';

/// Reading and changing the snooze-token balance. Always call these inside a
/// transaction together with whatever the tokens are earned or spent for, so
/// the balance and the transaction history can never disagree.
const String tokensKey = 'snooze_tokens';

Future<int> readTokens(DatabaseExecutor db) async {
  final rows = await db.query(
    'app_state',
    columns: ['int_value'],
    where: 'key = ?',
    whereArgs: [tokensKey],
  );
  return rows.isEmpty ? 0 : rows.first['int_value'] as int;
}

/// True if a token transaction with this [requestId] already exists.
Future<bool> tokenRequestSeen(DatabaseExecutor db, String requestId) async {
  final rows = await db.query(
    'token_transactions',
    columns: ['id'],
    where: 'request_id = ?',
    whereArgs: [requestId],
    limit: 1,
  );
  return rows.isNotEmpty;
}

/// Adds [delta] (negative to spend) to the balance and records the change.
/// Throws [StateError] instead of ever letting the balance go below zero.
/// Returns the new balance.
Future<int> adjustTokens(
  DatabaseExecutor db, {
  required int delta,
  required String reason,
  required DateTime at,
  int? taskId,
  String? requestId,
}) async {
  final balance = await readTokens(db);
  final next = balance + delta;
  if (next < 0) {
    throw StateError('Token balance cannot be negative ($balance $delta)');
  }
  await db.insert(
    'app_state',
    {'key': tokensKey, 'int_value': next},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  await db.insert('token_transactions', {
    'delta': delta,
    'reason': reason,
    'task_id': taskId,
    'balance_after': next,
    'request_id': requestId,
    'created_at': at.millisecondsSinceEpoch,
  });
  return next;
}
