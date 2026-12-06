import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum CallOutcome {
  completed,
  missed,
  noAnswer,
  declined,
  cancelled,
  busy,
  failed,
}

class RecentCall {
  const RecentCall({
    required this.id,
    required this.contactId,
    required this.name,
    required this.outgoing,
    required this.startedAt,
    required this.outcome,
    required this.durationSeconds,
  });

  final String id;
  final String contactId;
  final String name;
  final bool outgoing;
  final DateTime startedAt;
  final CallOutcome outcome;
  final int durationSeconds;

  Map<String, Object> toMap() => {
    'id': id,
    'contactId': contactId,
    'name': name,
    'outgoing': outgoing,
    'startedAt': startedAt.millisecondsSinceEpoch,
    'outcome': outcome.name,
    'durationSeconds': durationSeconds,
  };

  factory RecentCall.fromMap(Map<dynamic, dynamic> map) => RecentCall(
    id: map['id'] as String,
    contactId: map['contactId'] as String,
    name: map['name'] as String,
    outgoing: map['outgoing'] as bool,
    startedAt: DateTime.fromMillisecondsSinceEpoch(map['startedAt'] as int),
    outcome: CallOutcome.values.byName(map['outcome'] as String),
    durationSeconds: map['durationSeconds'] as int,
  );
}

class CallHistoryStorage {
  const CallHistoryStorage();
  static const _channel = MethodChannel('com.offlinegroupmessenger/history');

  // Native code merges the batch and reads it back on the same serialized worker.
  Future<List<RecentCall>> update(List<RecentCall> additions) async {
    final rows = await _channel.invokeListMethod<dynamic>('recentCalls', {
      'additions': additions.map((call) => call.toMap()).toList(),
    });
    return rows!.map((row) => RecentCall.fromMap(row as Map)).toList();
  }
}

class CallHistory extends ChangeNotifier {
  CallHistory(this.storage);
  final CallHistoryStorage storage;
  static const limit = 100;
  List<RecentCall> entries = const [];
  final _pending = <RecentCall>[];
  bool loading = true;
  String? error;
  bool _syncing = false;
  bool _disposed = false;

  void record(RecentCall call) {
    _pending.add(call);
    if (_pending.length > limit) _pending.removeAt(0);
    entries = _merge([call], entries);
    if (!_disposed) notifyListeners();
    unawaited(sync());
  }

  List<RecentCall> _merge(
    Iterable<RecentCall> newest,
    List<RecentCall> stored,
  ) {
    final seen = <(String, String)>{};
    return [...newest, ...stored]
        .where((call) => seen.add((call.contactId, call.id)))
        .take(limit)
        .toList(growable: false);
  }

  Future<void> sync() async {
    if (_syncing) return;
    _syncing = true;
    try {
      do {
        final batch = List.of(_pending);
        final stored = await storage.update(batch);
        _pending.removeWhere(batch.contains);
        entries = _merge(_pending.reversed, stored);
        error = null;
      } while (_pending.isNotEmpty);
    } catch (_) {
      error = _pending.isEmpty
          ? 'Could not load recent calls.'
          : 'Recent calls could not be saved.';
    } finally {
      _syncing = false;
      loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
