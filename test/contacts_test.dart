import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_connectivity/offline_connectivity.dart';
import 'package:offline_group_messenger/core/contacts/contact_repository.dart';
import 'package:offline_group_messenger/core/messaging/chat_session_controller.dart';
import 'package:offline_group_messenger/features/contacts/contacts_screen.dart';
import 'package:offline_group_messenger/features/home/home_screen.dart';

class ContactsFake extends ContactRepository {
  bool legacyTwoTap = false;
  int approvals = 0;
  int stops = 0;
  String username = 'SM-A217F';
  String? lastStartedName;
  bool? lastStartedReader;
  Map<String, dynamic>? state;
  List<SavedContact> list = [
    const SavedContact(id: 'peer', name: 'Bob', trust: ContactTrust.pending),
  ];
  final List<({String id, String name})> renames = [];

  @override
  Future<String> loadUsername() async => username;

  @override
  Future<void> saveUsername(String name) async {
    username = name;
  }

  @override
  Future<ContactSnapshot> load() async => ContactSnapshot('self', list);

  @override
  Future<void> rename(String id, String name) async {
    renames.add((id: id, name: name));
    list = [
      for (final c in list)
        c.id == id ? SavedContact(id: c.id, name: name, trust: c.trust) : c,
    ];
  }

  @override
  Future<void> startPairing(String name, {bool? reader}) async {
    lastStartedName = name;
    lastStartedReader = reader;
    state = {
      'state': 'confirm',
      'name': 'Bob',
      'code': legacyTwoTap ? '1234 abcd' : 'apple bell star tent',
      'attempt': 'current-tap',
      'approved': false,
    };
  }

  @override
  Future<Map<String, dynamic>?> pairingStatus() async => state;

  @override
  Future<void> approvePairing(String? attempt) async {
    expect(attempt, 'current-tap');
    approvals++;
    state!['approved'] = true;
    if (!legacyTwoTap) state!['state'] = 'verified';
  }

  @override
  Future<void> stopPairing() async {
    stops++;
    state = {'state': 'stopped'};
  }
}

void main() {
  testWidgets('pending contact cannot appear verified or callable', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ContactsScreen(repository: ContactsFake())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your username'), findsOneWidget);
    expect(find.text('SM-A217F'), findsOneWidget);
    expect(find.text('Share contact'), findsNothing);
    expect(find.text('Add contact'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.textContaining('Pairing incomplete'), findsOneWidget);
    expect(find.text('Verified by NFC'), findsNothing);
    expect(find.text('Call'), findsNothing);
  });

  testWidgets('username can be edited on Contacts screen', (tester) async {
    final repository = ContactsFake();
    await tester.pumpWidget(
      MaterialApp(home: ContactsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Change username'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Alice',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(repository.username, 'Alice');
    expect(find.text('Alice'), findsOneWidget);
  });

  testWidgets(
    'NFC comparison uses username, has no name field, and cleans up',
    (tester) async {
      final repository = ContactsFake();
      await tester.pumpWidget(
        MaterialApp(
          home: ContactPairingScreen(repository: repository, username: 'Alice'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(repository.lastStartedName, 'Alice');
      expect(repository.lastStartedReader, isNull);
      expect(repository.approvals, 0);
      expect(find.text('apple bell star tent'), findsOneWidget);
      await tester.ensureVisible(find.text('Words match, save contact'));
      await tester.tap(find.text('Words match, save contact'));
      await tester.pumpAndSettle();
      expect(repository.approvals, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(repository.stops, 1);
    },
  );

  testWidgets(
    'Add contact starts automatic NFC pairing and prompts rename on duplicate name',
    (tester) async {
      final repository = ContactsFake()
        ..list = const [
          SavedContact(id: 'peer-1', name: 'Bob', trust: ContactTrust.verified),
        ];
      await tester.pumpWidget(
        MaterialApp(home: ContactsScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add contact'));
      await tester.pumpAndSettle();
      expect(repository.lastStartedReader, isNull);
      expect(repository.lastStartedName, 'SM-A217F');

      // Simulate a second contact with the same name being saved during pairing.
      repository.list = const [
        SavedContact(id: 'peer-1', name: 'Bob', trust: ContactTrust.verified),
        SavedContact(id: 'peer-2', name: 'Bob', trust: ContactTrust.verified),
      ];

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Duplicate contact name'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Bob 2',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));

      expect(repository.renames, [(id: 'peer-2', name: 'Bob 2')]);
      expect(find.text('Bob 2'), findsOneWidget);
    },
  );

  testWidgets('username from Contacts is used as group chat displayName', (
    tester,
  ) async {
    final repository = ContactsFake()..username = 'Galaxy A21s';
    final chat = ChatSessionController();
    addTearDown(chat.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          connectivity: const OfflineConnectivity(),
          chat: chat,
          contacts: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(chat.transport.displayName, 'Galaxy A21s');

    await tester.tap(find.text('Contacts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Change username'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Jan',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));

    expect(chat.transport.displayName, 'Jan');
  });

  testWidgets('separate after the tap and save on this phone', (tester) async {
    final repository = ContactsFake();
    await tester.pumpWidget(
      MaterialApp(
        home: ContactPairingScreen(repository: repository, username: 'Alice'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add Bob to your contacts?'), findsOneWidget);
    expect(find.textContaining('separate the phones'), findsOneWidget);
    await tester.tap(find.text('Words match, save contact'));
    await tester.pumpAndSettle();
    expect(find.text('Bob is in your contacts'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('mismatched words can be dismissed without saving', (
    tester,
  ) async {
    final repository = ContactsFake();
    await tester.pumpWidget(
      MaterialApp(home: ContactsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add contact'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cancel without saving'));
    await tester.tap(find.text('Cancel without saving'));
    await tester.pumpAndSettle();
    expect(repository.approvals, 0);
    expect(find.widgetWithText(TextField, 'Search contacts'), findsOneWidget);
  });
}
