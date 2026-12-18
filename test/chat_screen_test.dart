import 'dart:async';
import 'dart:typed_data' as typed;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_group_messenger/core/contacts/contact_repository.dart';
import 'package:offline_group_messenger/core/messaging/chat_session_controller.dart';
import 'package:offline_group_messenger/core/messaging/tcp_message_transport.dart';
import 'package:offline_group_messenger/core/models/chat_attachment.dart';
import 'package:offline_group_messenger/core/models/chat_message.dart';
import 'package:offline_group_messenger/core/models/message_delivery.dart';
import 'package:offline_group_messenger/core/models/participant.dart';
import 'package:offline_group_messenger/features/chat/chat_media.dart';
import 'package:offline_group_messenger/features/chat/chat_screen.dart';

class FakeTransport extends TcpMessageTransport {
  final events = StreamController<ChatMessage>.broadcast();
  final requests = <ChatMessage>[];
  bool failSend = false;
  int next = 0;
  MessageDelivery? delivery;
  @override
  MessageDelivery? deliveryFor(String messageId) => delivery;
  void updateDelivery(Set<String> received) {
    delivery = MessageDelivery(
      sequence: 1,
      recipients: const [
        Participant(id: 'bob', displayName: 'Bob'),
        Participant(id: 'carol', displayName: 'Carol'),
      ],
      received: received,
    );
    notifyListeners();
  }

  @override
  String get groupId => 'g';
  @override
  Stream<ChatMessage> get incoming => events.stream;
  @override
  ChatMessage createMessage(String text, {ChatAttachment? attachment}) =>
      ChatMessage(
        id: '${++next}',
        groupId: 'g',
        senderId: 'me',
        text: text.trim(),
        attachment: attachment,
        sentAt: DateTime(2026),
      );
  @override
  Future<void> send(ChatMessage message) async {
    requests.add(message);
    if (failSend) throw TimeoutException('Lost acknowledgement');
    events.add(
      ChatMessage(
        id: 'me:${message.id}',
        groupId: 'g',
        senderId: 'me',
        text: message.text,
        attachment: message.attachment,
        sentAt: DateTime(2026),
        sequence: int.parse(message.id),
      ),
    );
  }

  @override
  void dispose() {
    events.close();
    super.dispose();
  }
}

class PrivateHostTransport extends FakeTransport {
  @override
  bool get canManagePrivateMembers => true;
  @override
  List<Participant> get participants => const [
    Participant(id: 'me', displayName: 'Host'),
  ];
  @override
  List<Participant> get members => const [
    Participant(id: 'me', displayName: 'Host'),
    Participant(id: 'bob', displayName: 'Bob'),
  ];
}

class _MediaTransport extends FakeTransport {
  @override
  bool get supportsMedia => true;
}

void main() {
  testWidgets(
    'record, transcribe and send voice message with mocked Android media',
    (tester) async {
      final wav = typed.ByteData(46)
        ..setUint32(0, 0x52494646)
        ..setUint32(4, 38, typed.Endian.little)
        ..setUint32(8, 0x57415645)
        ..setUint32(12, 0x666d7420)
        ..setUint32(16, 16, typed.Endian.little)
        ..setUint16(20, 1, typed.Endian.little)
        ..setUint16(22, 1, typed.Endian.little)
        ..setUint32(24, 16000, typed.Endian.little)
        ..setUint32(28, 32000, typed.Endian.little)
        ..setUint16(32, 2, typed.Endian.little)
        ..setUint16(34, 16, typed.Endian.little)
        ..setUint32(36, 0x64617461)
        ..setUint32(40, 2, typed.Endian.little);
      final bytes = wav.buffer.asUint8List();
      final calls = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(chatMediaChannel, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'startRecording' => null,
          'stopRecording' => bytes,
          'transcribe' => 'Hello from the voice message.',
          'play' => null,
          _ => throw MissingPluginException(call.method),
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(chatMediaChannel, null),
      );
      final transport = _MediaTransport()
        ..status = ChatStatus.ready
        ..selfId = 'me';
      final chat = ChatSessionController(transport: transport);
      addTearDown(chat.dispose);
      await tester.pumpWidget(MaterialApp(home: ChatScreen(chat: chat)));
      await tester.tap(find.byTooltip('Record voice message'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop recording'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Transcribe in English'));
      await tester.tap(find.text('Transcribe in English'));
      await tester.pumpAndSettle();
      expect(find.text('Hello from the voice message.'), findsOneWidget);
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();

      expect(
        transport.requests.single.attachment!.transcript,
        'Hello from the voice message.',
      );
      await tester.tap(find.text('Play voice message'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show transcript'));
      await tester.pumpAndSettle();
      expect(find.text('Hello from the voice message.'), findsOneWidget);
      expect(calls, ['startRecording', 'stopRecording', 'transcribe', 'play']);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets(
    'host can remove offline private member only after confirmation',
    (tester) async {
      final transport = PrivateHostTransport()
        ..status = ChatStatus.ready
        ..selfId = 'me';
      final chat = ChatSessionController(transport: transport);
      addTearDown(chat.dispose);
      final removed = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            chat: chat,
            removePrivateMember: (id) async => removed.add(id),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Group details and participants'));
      await tester.pumpAndSettle();
      expect(find.text('Offline member'), findsOneWidget);
      expect(find.byTooltip('Remove Host'), findsNothing);
      await tester.tap(find.byTooltip('Remove Bob'));
      await tester.pumpAndSettle();
      expect(find.text('Remove Bob?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(removed, isEmpty);
      await tester.tap(find.byTooltip('Remove Bob'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(removed, ['bob']);
    },
  );

  testWidgets('one, two and three checks expose live recipient details', (
    tester,
  ) async {
    final transport = FakeTransport()
      ..status = ChatStatus.ready
      ..selfId = 'me';
    final chat = ChatSessionController(transport: transport);
    addTearDown(chat.dispose);
    await tester.pumpWidget(MaterialApp(home: ChatScreen(chat: chat)));
    await tester.enterText(find.byType(TextField), 'Check delivery');
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    transport.updateDelivery({});
    await tester.pumpAndSettle();
    expect(
      find.byTooltip('Accepted by host; not a read receipt'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check), findsOneWidget);
    transport.updateDelivery({'bob'});
    await tester.pumpAndSettle();
    expect(
      find.byTooltip('Someone else received it; not a read receipt'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check), findsNWidgets(2));
    await tester.tap(
      find.byTooltip('Someone else received it; not a read receipt'),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 other phones received it'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('Carol'), findsOneWidget);
    expect(find.text('Awaiting confirmation'), findsOneWidget);
    transport.updateDelivery({'bob', 'carol'});
    await tester.pumpAndSettle();
    expect(find.text('2 of 2 other phones received it'), findsOneWidget);
    expect(find.text('Awaiting confirmation'), findsNothing);
    Navigator.of(tester.element(find.text('Message delivery'))).pop();
    await tester.pumpAndSettle();
    expect(
      find.byTooltip('Everyone received it; not a read receipt'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check), findsNWidgets(3));
  });

  testWidgets(
    'confirmed messages, failed retry keeps ID, draft survives navigation',
    (tester) async {
      final transport = FakeTransport()
        ..status = ChatStatus.ready
        ..selfId = 'me';
      final chat = ChatSessionController(transport: transport);
      addTearDown(chat.dispose);
      Future<void> open() =>
          tester.pumpWidget(MaterialApp(home: ChatScreen(chat: chat)));
      await open();
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(find.text('Hello'), findsOneWidget);
      expect(find.text('Host confirmed'), findsNothing);
      expect(
        find.byTooltip('Accepted by host; not a read receipt'),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      transport.failSend = true;
      await tester.enterText(find.byType(TextField), 'Keep draft');
      await tester.tap(find.byTooltip('Send message'));
      await tester.pumpAndSettle();
      expect(find.text('Not confirmed'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Keep draft',
      );
      final request = transport.requests.last.id;

      await tester.pumpWidget(const SizedBox());
      await open();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Keep draft',
      );
      transport.failSend = false;
      await tester.tap(find.text('Retry message'));
      await tester.pumpAndSettle();
      expect(transport.requests.last.id, request);
      expect(
        find.byTooltip('Accepted by host; not a read receipt'),
        findsNWidgets(2),
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      await transport.close();
      await tester.pumpAndSettle();
      expect(find.text('Chat disconnected'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Send message',
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'Offline draft');
      expect(chat.draft, 'Offline draft');
    },
  );

  testWidgets(
    'uses saved contact name, updates on rename, and marks unknown senders',
    (tester) async {
      final contacts = _MutableContacts([
        const SavedContact(
          id: 'c-bob',
          name: 'Saved Bob',
          trust: ContactTrust.verified,
        ),
      ]);
      final transport = _LabeledPeersTransport()
        ..status = ChatStatus.ready
        ..selfId = 'me';
      final chat = ChatSessionController(transport: transport);
      addTearDown(chat.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatScreen(
            chat: chat,
            contacts: contacts,
            openContacts: () async {
              contacts.list = const [
                SavedContact(
                  id: 'c-bob',
                  name: 'Renamed Bob',
                  trust: ContactTrust.verified,
                ),
              ];
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      transport.events.add(
        ChatMessage(
          id: 'm1',
          groupId: 'g',
          senderId: 'bob',
          senderName: 'Original Bob',
          senderContactId: 'c-bob',
          text: 'Hello there',
          sentAt: DateTime(2026),
        ),
      );
      transport.events.add(
        ChatMessage(
          id: 'm2',
          groupId: 'g',
          senderId: 'eve',
          senderName: 'Eve',
          senderContactId: 'c-eve',
          text: 'Who is this?',
          sentAt: DateTime(2026),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Saved Bob'), findsOneWidget);
      expect(find.text('Original Bob'), findsNothing);
      expect(find.text('Eve (unknown)'), findsOneWidget);

      await tester.tap(find.byTooltip('Contacts and calls'));
      await tester.pumpAndSettle();

      expect(find.text('Renamed Bob'), findsOneWidget);
      expect(find.text('Saved Bob'), findsNothing);
      expect(find.text('Eve (unknown)'), findsOneWidget);
    },
  );
}

class _MutableContacts extends ContactRepository {
  _MutableContacts(this.list);
  List<SavedContact> list;

  @override
  Future<ContactSnapshot> load() async => ContactSnapshot('self', list);
}

class _LabeledPeersTransport extends FakeTransport {
  @override
  List<Participant> get participants => const [
    Participant(id: 'me', displayName: 'Me', contactId: 'self'),
    Participant(id: 'bob', displayName: 'Original Bob', contactId: 'c-bob'),
    Participant(id: 'eve', displayName: 'Eve', contactId: 'c-eve'),
  ];
}
