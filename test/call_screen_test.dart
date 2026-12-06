import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_group_messenger/core/calling/call_controller.dart';
import 'package:offline_group_messenger/core/calling/call_history.dart';
import 'package:offline_group_messenger/core/contacts/contact_repository.dart';
import 'package:offline_group_messenger/core/messaging/tcp_message_transport.dart';
import 'package:offline_group_messenger/features/calling/call_screen.dart';

import 'call_controller_test.dart' show MemoryCallStorage;

class EmptyCallContacts extends ContactRepository {
  @override
  Future<ContactSnapshot> load() async => const ContactSnapshot('self', []);
}

class CallUiFake extends CallController {
  CallUiFake()
    : super(
        TcpMessageTransport(),
        contacts: EmptyCallContacts(),
        historyStorage: MemoryCallStorage(),
      );
  int answered = 0;
  bool reachable = false;
  String? dialed;
  @override
  bool canCallBack(String id) => reachable;
  @override
  Future<void> dial(String id) async {
    dialed = id;
  }

  @override
  Future<void> answer() async {
    answered++;
    state = 'connecting';
    notifyListeners();
  }
}

void main() {
  testWidgets(
    'recent calls show details and only offer redial when reachable',
    (tester) async {
      final calls = CallUiFake();
      final call = RecentCall(
        id: 'call',
        contactId: 'peer',
        name: 'Anna',
        outgoing: false,
        startedAt: DateTime.now(),
        outcome: CallOutcome.completed,
        durationSeconds: 134,
      );
      calls.history.record(call);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CallScreen(calls: calls, embedded: true)),
        ),
      );
      await tester.pump();
      expect(find.text('Recent calls'), findsOneWidget);
      expect(find.text('Anna'), findsOneWidget);
      expect(find.textContaining('Incoming · 2:14'), findsOneWidget);
      expect(find.textContaining('Today'), findsOneWidget);
      expect(find.byTooltip('Call back'), findsNothing);
      calls.reachable = true;
      calls.notifyListeners();
      await tester.pump();
      await tester.tap(find.byTooltip('Call back'));
      expect(calls.dialed, 'peer');
      await tester.pumpWidget(const SizedBox());
      calls.dispose();
      calls.transport.dispose();
    },
  );

  testWidgets('incoming screen requires Answer and offers Decline', (
    tester,
  ) async {
    final calls = CallUiFake();
    await tester.pumpWidget(MaterialApp(home: CallScreen(calls: calls)));
    await tester.pump();
    calls.callId = 'call';
    calls.state = 'incoming';
    calls.notifyListeners();
    await tester.pump();
    expect(find.text('Incoming voice call'), findsOneWidget);
    expect(find.text('Answer'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
    expect(calls.answered, 0);
    await tester.tap(find.text('Answer'));
    await tester.pump();
    expect(calls.answered, 1);
    expect(find.text('Connecting audio…'), findsOneWidget);
    await tester.tap(find.text('Hang up'));
    await tester.pump();
    expect(calls.hasCall, isFalse);
    expect(find.text('Answer'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    calls.dispose();
    calls.transport.dispose();
  });
}
