import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_group_messenger/core/contacts/contact_repository.dart';
import 'package:offline_group_messenger/core/messaging/tcp_message_transport.dart';
import 'package:offline_group_messenger/core/models/chat_attachment.dart';

Future<void> until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for chat state');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  late TcpMessageTransport host;
  late TcpMessageTransport alice;
  late TcpMessageTransport bob;
  setUp(() async {
    host = TcpMessageTransport()..displayName = 'Host';
    alice = TcpMessageTransport()..displayName = 'Alice';
    bob = TcpMessageTransport()..displayName = 'Bob';
    await host.startHost(port: 0, address: '127.0.0.1');
    expect(host.status, ChatStatus.ready);
  });
  tearDown(() {
    alice.dispose();
    bob.dispose();
    host.dispose();
  });

  Future<void> join(TcpMessageTransport client) async {
    await client.connect(host: '127.0.0.1', port: host.listeningPort!);
    await until(() => client.status == ChatStatus.ready);
  }

  test('large attachments replay after reconnect and retry only once', () async {
    await join(alice);
    await join(bob);
    await bob.close();
    await until(() => host.participants.length == 2);

    final wav = ByteData(96_044)
      ..setUint32(0, 0x52494646)
      ..setUint32(4, 96_036, Endian.little)
      ..setUint32(8, 0x57415645)
      ..setUint32(12, 0x666d7420)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, 16000, Endian.little)
      ..setUint32(28, 32000, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(36, 0x64617461)
      ..setUint32(40, 96_000, Endian.little);
    final voice = ChatAttachment(
      AttachmentKind.voice,
      wav.buffer.asUint8List(),
      transcript: 'Próba głosu\nDruga linia',
    );
    final request = alice.createMessage(voice.kind.label, attachment: voice);
    await alice.send(request);
    await alice.send(request);
    await join(bob);

    for (final transport in [host, alice, bob]) {
      final message = transport.messages.singleWhere((m) => m.attachment != null);
      expect(message.attachment!.hasSameContent(voice), isTrue);
    }
  });

  test('peers without media receive a label and keep receiving text', () async {
    final legacy = TcpMessageTransport(mediaCapable: false);
    addTearDown(legacy.dispose);
    await join(alice);
    await join(legacy);
    final bytes = Uint8List(48_000)
      ..setAll(0, [
        0xff, 0xd8, // JPEG start
        0xff, 0xc0, 0, 8, 8, 0, 1, 0, 1, 1, // Frame dimensions
      ])
      ..[47_998] = 0xff
      ..[47_999] = 0xd9;
    final photo = ChatAttachment(AttachmentKind.image, bytes);
    await alice.send(alice.createMessage(photo.kind.label, attachment: photo));
    await legacy.sendText('Still connected');
    final incoming = legacy.messages.singleWhere((m) => m.text == 'Photo');
    expect(incoming.attachment, isNull);
    expect(host.messages.any((m) => m.text == 'Still connected'), isTrue);
    expect(legacy.supportsMedia, isFalse);
  });

  test(
    'host and two clients exchange Unicode messages once with assigned identities',
    () async {
      await join(alice);
      await join(bob);
      await until(() => alice.participants.length == 3);
      expect(bob.participants.map((p) => p.displayName), [
        'Host',
        'Alice',
        'Bob',
      ]);
      await alice.sendText('Cześć 👋\nsecond line');
      await until(() => bob.messages.any((m) => m.senderId == alice.selfId));
      await bob.sendText('Hi Alice');
      await host.sendText('Welcome');
      await until(
        () =>
            alice.messages.where((m) => m.senderId.isNotEmpty).length == 3 &&
            bob.messages.where((m) => m.senderId.isNotEmpty).length == 3,
      );
      final expected = host.messages
          .where((m) => m.senderId.isNotEmpty)
          .map((m) => m.id)
          .toList();
      for (final client in [alice, bob]) {
        final messages = client.messages
            .where((m) => m.senderId.isNotEmpty)
            .toList();
        expect(messages.map((m) => m.id), expected);
        expect(messages.first.text, 'Cześć 👋\nsecond line');
        expect(messages.first.senderName, 'Alice');
      }
    },
  );

  test(
    'participant leave updates roster; host loss disables sending and supports retry',
    () async {
      await join(alice);
      await join(bob);
      await bob.close();
      await until(() => alice.participants.length == 2);
      expect(alice.messages.last.text, 'Bob left');
      await host.close();
      await until(() => alice.status == ChatStatus.offline);
      expect(alice.sessionEnded, isTrue);
      await expectLater(alice.sendText('Lost'), throwsStateError);
      await host.startHost(port: 0, address: '127.0.0.1');
      alice.resetSession();
      await join(alice);
      await alice.sendText('Rejoined');
      expect(host.messages.last.text, 'Rejoined');
    },
  );

  test('malformed and oversized clients cannot take down the host', () async {
    await join(alice);
    for (final data in [
      utf8.encode('{bad json}\n'),
      List.filled(TcpMessageTransport.maxFrameBytes + 1, 65),
    ]) {
      final socket = await Socket.connect('127.0.0.1', host.listeningPort!);
      socket.add(data);
      await socket.drain<void>().timeout(const Duration(seconds: 3));
      socket.destroy();
      expect(host.status, ChatStatus.ready);
    }
    await alice.sendText('Still here');
    expect(host.messages.last.text, 'Still here');
    await expectLater(alice.sendText(' '), throwsFormatException);
    await expectLater(alice.sendText('x' * 2001), throwsFormatException);
  });

  test(
    'split and coalesced frames, duplicate sends and spoofed identity',
    () async {
      final socket = await Socket.connect('127.0.0.1', host.listeningPort!);
      socket.listen((_) {});
      addTearDown(socket.destroy);
      final hello = utf8.encode(
        '${jsonEncode({'v': TcpMessageTransport.protocolVersion, 'type': 'hello', 'name': 'Raw', 'after': 0})}\n',
      );
      socket.add(hello.sublist(0, 8));
      await socket.flush();
      socket.add(hello.sublist(8));
      await until(() => host.participants.length == 2);
      final frame =
          '${jsonEncode({'v': TcpMessageTransport.protocolVersion, 'type': 'send', 'id': '1', 'text': 'Hello', 'senderId': host.selfId})}\n';
      socket.add(utf8.encode('$frame$frame'));
      await until(() => host.messages.any((m) => m.text == 'Hello'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final messages = host.messages.where((m) => m.text == 'Hello');
      expect(messages.length, 1);
      expect(messages.single.senderId, isNot(host.selfId));
      expect(messages.single.senderName, 'Raw');
    },
  );

  test('closing while host starts prevents a stale listener', () async {
    final pending = bob.startHost(port: 0, address: '127.0.0.1');
    await bob.close();
    await pending;
    expect(bob.status, ChatStatus.offline);
    expect(bob.listeningPort, isNull);
  });

  test(
    'old client gets no chat membership and host explains the version mismatch',
    () async {
      final oldClient = await Socket.connect('127.0.0.1', host.listeningPort!);
      final received = <int>[];
      oldClient.listen(received.addAll, onError: (Object _) {});
      addTearDown(oldClient.destroy);
      oldClient.add(
        utf8.encode(
          '${jsonEncode({'v': 2, 'type': 'hello', 'name': 'Old client', 'after': 0})}\n',
        ),
      );
      await until(
        () => host.error == TcpMessageTransport.versionMismatchMessage,
      );
      expect(host.status, ChatStatus.ready);
      expect(host.participants.length, 1);
      expect(received, isEmpty);
      await join(alice);
      expect(host.error, isNull);
      await alice.sendText('Compatible chat still works');
      expect(host.messages.last.text, 'Compatible chat still works');
    },
  );

  test(
    'new client explains an old host response without accepting its session',
    () async {
      final oldHost = await ServerSocket.bind('127.0.0.1', 0);
      final sockets = <Socket>[];
      oldHost.listen((socket) {
        sockets.add(socket);
        socket.listen((_) {
          socket.add(
            utf8.encode('${jsonEncode({'v': 2, 'type': 'welcome'})}\n'),
          );
        }, onError: (Object _) {});
      });
      addTearDown(() async {
        for (final socket in sockets) {
          socket.destroy();
        }
        await oldHost.close();
      });
      await alice.connect(host: '127.0.0.1', port: oldHost.port);
      await until(() => alice.status == ChatStatus.offline);
      expect(alice.error, TcpMessageTransport.versionMismatchMessage);
      expect(alice.selfId, isNull);
      expect(alice.participants, isEmpty);
    },
  );

  test(
    'propagates immutable contactId on participants and chat messages',
    () async {
      final hostRepo = _FakeContactRepo('host-contact-id');
      final aliceRepo = _FakeContactRepo('alice-contact-id');
      final customHost = TcpMessageTransport(contacts: hostRepo)
        ..displayName = 'Host';
      final customAlice = TcpMessageTransport(contacts: aliceRepo)
        ..displayName = 'Alice';
      addTearDown(() {
        customAlice.dispose();
        customHost.dispose();
      });

      await customHost.startHost(port: 0, address: '127.0.0.1');
      await customAlice.connect(
        host: '127.0.0.1',
        port: customHost.listeningPort!,
      );
      await until(
        () =>
            customHost.participants.length == 2 &&
            customAlice.participants.length == 2,
      );

      final aliceOnHost = customHost.participants.firstWhere(
        (p) => p.displayName == 'Alice',
      );
      expect(aliceOnHost.contactId, 'alice-contact-id');
      final hostOnAlice = customAlice.participants.firstWhere(
        (p) => p.displayName == 'Host',
      );
      expect(hostOnAlice.contactId, 'host-contact-id');

      final hostReceived = customHost.incoming.firstWhere(
        (m) => m.senderId == customAlice.selfId,
      );
      final msg = customAlice.createMessage('Hi from Alice');
      await customAlice.send(msg);
      final received = await hostReceived;
      expect(received.senderName, 'Alice');
      expect(received.senderContactId, 'alice-contact-id');
    },
  );

  test(
    'rejoining with the same contactId replaces prior participant and updates username',
    () async {
      final hostRepo = _FakeContactRepo('host-contact-id');
      final aliceRepo = _FakeContactRepo('alice-contact-id');
      final customHost = TcpMessageTransport(contacts: hostRepo)
        ..displayName = 'Host';
      final firstAlice = TcpMessageTransport(contacts: aliceRepo)
        ..displayName = 'SM-A217F';
      final secondAlice = TcpMessageTransport(contacts: aliceRepo)
        ..displayName = 'Alice';
      addTearDown(() {
        firstAlice.dispose();
        secondAlice.dispose();
        customHost.dispose();
      });

      await customHost.startHost(port: 0, address: '127.0.0.1');
      await firstAlice.connect(
        host: '127.0.0.1',
        port: customHost.listeningPort!,
      );
      await until(() => customHost.participants.length == 2);
      expect(customHost.participants.map((p) => p.displayName).toList(), [
        'Host',
        'SM-A217F',
      ]);
      await until(() => firstAlice.status == ChatStatus.ready);
      await firstAlice.sendText('Before leaving one');
      await firstAlice.sendText('Before leaving two');

      await secondAlice.connect(
        host: '127.0.0.1',
        port: customHost.listeningPort!,
      );
      await until(() => secondAlice.status == ChatStatus.ready);
      await until(
        () => customHost.participants.any((p) => p.displayName == 'Alice'),
      );

      expect(customHost.participants.length, 2);
      expect(customHost.members.length, 2);
      expect(customHost.participants.map((p) => p.displayName).toList(), [
        'Host',
        'Alice',
      ]);
      expect(secondAlice.participants.map((p) => p.displayName).toList(), [
        'Host',
        'Alice',
      ]);
      await secondAlice.sendText('First message after rejoining');
      await secondAlice.sendText('Second message after rejoining');
      expect(
        customHost.messages
            .where((message) => message.sequence > 0)
            .map((message) => message.text),
        [
          'Before leaving one',
          'Before leaving two',
          'First message after rejoining',
          'Second message after rejoining',
        ],
      );
    },
  );
}

class _FakeContactRepo extends ContactRepository {
  const _FakeContactRepo(this.selfId);
  final String selfId;

  @override
  Future<ContactSnapshot> load() async => ContactSnapshot(selfId, const []);
}
