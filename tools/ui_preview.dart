import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offline_connectivity/offline_connectivity.dart';
import 'package:offline_group_messenger/app/theme.dart';
import 'package:offline_group_messenger/core/calling/call_controller.dart';
import 'package:offline_group_messenger/core/calling/call_history.dart';
import 'package:offline_group_messenger/core/contacts/contact_repository.dart';
import 'package:offline_group_messenger/core/history/chat_history_repository.dart';
import 'package:offline_group_messenger/core/messaging/chat_session_controller.dart';
import 'package:offline_group_messenger/core/messaging/tcp_message_transport.dart';
import 'package:offline_group_messenger/core/models/chat_message.dart';
import 'package:offline_group_messenger/core/models/participant.dart';
import 'package:offline_group_messenger/core/profile/user_profile.dart';
import 'package:offline_group_messenger/design_system/sky_glass.dart';
import 'package:offline_group_messenger/features/calling/call_screen.dart';
import 'package:offline_group_messenger/features/chat/chat_screen.dart';
import 'package:offline_group_messenger/features/contacts/contacts_screen.dart';
import 'package:offline_group_messenger/features/history/saved_chats_screen.dart';
import 'package:offline_group_messenger/features/home/home_screen.dart';
import 'package:offline_group_messenger/features/invitations/nfc_invitation_screen.dart';
import 'package:offline_group_messenger/features/onboarding/first_run_gate.dart';

void main() {
  if (kReleaseMode) throw StateError('Run the SkyChat preview in debug mode.');
  runApp(const SkyUiPreview());
}

enum PreviewScreen {
  groups('Groups'),
  create('Create group'),
  nearby('Join nearby'),
  chat('Group chat'),
  details('Group details'),
  contacts('Contacts'),
  pairing('Pair contact'),
  calls('Calls'),
  incoming('Incoming call'),
  outgoing('Outgoing call'),
  active('Active call'),
  saved('Saved conversations'),
  invite('NFC invitation'),
  welcome('First launch'),
  empty('Empty dashboard'),
  error('Connection error');

  const PreviewScreen(this.label);
  final String label;
}

class SkyUiPreview extends StatefulWidget {
  const SkyUiPreview({
    super.key,
    this.initial,
    this.themeMode = ThemeMode.system,
  });
  final PreviewScreen? initial;
  final ThemeMode themeMode;

  @override
  State<SkyUiPreview> createState() => _SkyUiPreviewState();
}

class _SkyUiPreviewState extends State<SkyUiPreview> {
  late ThemeMode _mode = widget.themeMode;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: messengerTheme(Brightness.light),
    darkTheme: messengerTheme(Brightness.dark),
    themeMode: _mode,
    home: widget.initial == null
        ? Builder(
            builder: (context) => SkyScaffold(
              appBar: SkyAppBar(
                title: const Text('SkyChat UI preview'),
                actions: [
                  IconButton(
                    tooltip: 'Toggle appearance',
                    onPressed: () => setState(() {
                      _mode = _mode == ThemeMode.dark
                          ? ThemeMode.light
                          : ThemeMode.dark;
                    }),
                    icon: const Icon(Icons.contrast),
                  ),
                ],
              ),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final preview in PreviewScreen.values)
                    ListTile(
                      title: Text(preview.label),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _PreviewPage(preview),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          )
        : _PreviewPage(widget.initial!),
  );
}

class _PreviewPage extends StatefulWidget {
  const _PreviewPage(this.screen);
  final PreviewScreen screen;
  @override
  State<_PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<_PreviewPage> {
  final contacts = _PreviewContacts();
  late final _PreviewConnection connection = _PreviewConnection(widget.screen);
  late final ChatHistoryRepository history = ChatHistoryRepository(
    _MemoryHistory(),
  );
  late final _PreviewChat chat = _PreviewChat(history, widget.screen);
  late final _PreviewCallController calls = _PreviewCallController(contacts);
  bool _callInitialized = false;

  @override
  void initState() {
    super.initState();
    if (widget.screen != PreviewScreen.empty) {
      history.setDraft(
        'alpine',
        'Alpine Ridge Camp',
        false,
        'Meet at the trailhead at 7:00 AM.',
      );
      history.setDraft(
        'design',
        'Design Summit Crew',
        true,
        'Shared the keynote room notes.',
      );
      history.setDraft(
        'main',
        'Main Stage North',
        false,
        'Heading back to the west exit.',
      );
    }
  }

  @override
  void dispose() {
    if (_callInitialized) {
      calls.dispose();
      calls.transport.dispose();
    }
    chat.dispose();
    history.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = widget.screen;
    switch (screen) {
      case PreviewScreen.chat:
      case PreviewScreen.details:
        return ChatScreen(chat: chat, contacts: contacts);
      case PreviewScreen.contacts:
        return _PreviewTab(
          index: 1,
          child: ContactsScreen(repository: contacts, embedded: true),
        );
      case PreviewScreen.pairing:
        return ContactPairingScreen(repository: contacts, username: 'Alice');
      case PreviewScreen.calls:
      case PreviewScreen.incoming:
      case PreviewScreen.outgoing:
      case PreviewScreen.active:
        if (!_callInitialized) {
          _callInitialized = true;
          if (screen != PreviewScreen.calls) {
            calls.callId = 'preview-call';
            calls.contactId = 'elena';
            if (screen == PreviewScreen.active) {
              calls.connectedAt = DateTime(2026, 11, 28);
            }
            calls.state = screen == PreviewScreen.active
                ? 'active'
                : screen == PreviewScreen.incoming
                ? 'incoming'
                : 'outgoing';
          }
        }
        return screen == PreviewScreen.calls
            ? _PreviewTab(
                index: 2,
                child: CallScreen(calls: calls, embedded: true),
              )
            : CallScreen(calls: calls);
      case PreviewScreen.saved:
        return SavedChatsScreen(history: history, contacts: contacts);
      case PreviewScreen.invite:
        return NfcInvitationScreen(connectivity: connection, sharing: false);
      case PreviewScreen.welcome:
        return FirstRunGate(
          store: _PreviewProfile(),
          builder: (context, profile) => HomeScreen(
            connectivity: connection,
            chat: chat,
            contacts: contacts,
            initialUsername: profile.username,
          ),
        );
      case PreviewScreen.groups:
      case PreviewScreen.create:
      case PreviewScreen.nearby:
      case PreviewScreen.empty:
      case PreviewScreen.error:
        return HomeScreen(
          connectivity: connection,
          chat: chat,
          contacts: contacts,
          initialUsername: 'Alice Lane',
        );
    }
  }
}

class _PreviewConnection extends OfflineConnectivity {
  _PreviewConnection(this.screen);
  final PreviewScreen screen;

  @override
  Future<ConnectionCapabilities> getCapabilities() async {
    if (screen == PreviewScreen.error) {
      throw PlatformException(
        code: 'preview',
        message: 'Could not check nearby connectivity.',
      );
    }
    return const ConnectionCapabilities(
      platform: 'android',
      wifiDirectSupported: true,
      implementationReady: true,
      description: 'Nearby ready',
      canJoinQr: true,
      canJoinNfc: true,
    );
  }

  @override
  Stream<GroupConnectionState> get states => Stream.value(
    GroupConnectionState(
      wifiEnabled: true,
      permissionGranted: true,
      peers: screen == PreviewScreen.nearby
          ? const [
              NearbyPeer(
                id: '1',
                name: 'Gate 14 Travelers',
                isGroupOwner: true,
              ),
              NearbyPeer(
                id: '2',
                name: 'Alpine Ridge Camp',
                isGroupOwner: true,
              ),
              NearbyPeer(
                id: '3',
                name: 'Private group',
                privateGroup: true,
                isGroupOwner: true,
              ),
            ]
          : const [],
    ),
  ).asBroadcastStream();

  @override
  Future<void> discoverPeers() async {}
  @override
  Future<GroupInvitation> readNfcInvitation() =>
      Completer<GroupInvitation>().future;
  @override
  Future<void> stopNfc() async {}
}

class _PreviewChat extends ChatSessionController {
  _PreviewChat(ChatHistoryRepository history, this.screen)
    : super(
        history: history,
        transport: TcpMessageTransport(callCapable: false),
      );
  final PreviewScreen screen;
  static const roster = [
    Participant(id: 'me', displayName: 'Alice Lane'),
    Participant(id: 'noah', displayName: 'Noah Kim'),
    Participant(id: 'elena', displayName: 'Elena Rostova'),
    Participant(id: 'marco', displayName: 'Marco Costa'),
  ];

  @override
  void updateConnection(
    GroupConnectionState connection, {
    required String displayName,
  }) {}
  @override
  ChatStatus get status => ChatStatus.ready;
  @override
  String? get selfId => 'me';
  @override
  bool get networkConnected => true;
  @override
  bool get hasConversation => screen == PreviewScreen.groups;
  @override
  List<Participant> get participants => roster;
  @override
  List<Participant> get members => roster;
  @override
  Future<void> sendDraft() async {}
  @override
  List<SessionMessage> get messages => [
    for (final (index, row) in const [
      ('', '', 'Today · 9:34 AM'),
      (
        'noah',
        'Noah',
        'Airport wifi is completely down at Terminal B. Glad everyone joined here.',
      ),
      (
        'me',
        'Alice',
        'Same here—did they announce the new boarding time for 418?',
      ),
      (
        'elena',
        'Elena',
        'Yes, pushed 25 minutes to 10:15 AM. Group 3 is lining up by the window.',
      ),
      (
        'me',
        'Alice',
        'Walking over to Gate 14 now, grabbing coffee on the way.',
      ),
      ('me', 'Alice', 'Save a seat near the charging pillar if there’s space!'),
    ].indexed)
      SessionMessage(
        ChatMessage(
          id: 'message-$index',
          groupId: 'preview',
          senderId: row.$1,
          senderName: row.$2,
          text: row.$3,
          sentAt: DateTime(2026, 11, 28, 9, 34),
        ),
        index == 5 ? DeliveryState.failed : DeliveryState.confirmed,
      ),
  ];
}

class _PreviewContacts extends ContactRepository {
  @override
  Future<String> loadUsername() async => 'Alice Lane';
  @override
  Future<ContactSnapshot> load() async => const ContactSnapshot('preview', [
    SavedContact(
      id: 'elena',
      name: 'Elena Rostova',
      trust: ContactTrust.verified,
    ),
    SavedContact(id: 'noah', name: 'Noah Kim', trust: ContactTrust.verified),
    SavedContact(
      id: 'marco',
      name: 'Marco Costa',
      trust: ContactTrust.verified,
    ),
    SavedContact(id: 'sana', name: 'Sana Patel', trust: ContactTrust.verified),
  ]);
  @override
  Future<void> startPairing(String name, {bool? reader}) async {}
  @override
  Future<Map<String, dynamic>> pairingStatus() async => {'state': 'waiting'};
  @override
  Future<void> stopPairing() async {}
}

class _PreviewTab extends StatelessWidget {
  const _PreviewTab({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => SkyScaffold(
    appBar: const SkyAppBar(
      title: Row(
        children: [
          CircleAvatar(radius: 16, child: Icon(Icons.wb_twilight, size: 18)),
          SizedBox(width: 8),
          Text('SkyChat'),
        ],
      ),
      actions: [
        SkyStatus('Nearby ready', ready: true),
        SizedBox(width: 8),
        CircleAvatar(radius: 18, child: Text('AL')),
        SizedBox(width: 16),
      ],
    ),
    body: SafeArea(child: child),
    bottomNavigationBar: SkyNavigationBar(
      selectedIndex: index,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.forum_outlined),
          label: 'Groups',
        ),
        NavigationDestination(
          icon: Icon(Icons.people_outline),
          label: 'Contacts',
        ),
        NavigationDestination(icon: Icon(Icons.call_outlined), label: 'Calls'),
      ],
      onDestinationSelected: (index) {
        if (index == this.index) return;
        final target = [
          PreviewScreen.groups,
          PreviewScreen.contacts,
          PreviewScreen.calls,
        ][index];
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => _PreviewPage(target)),
        );
      },
    ),
  );
}

class _PreviewCallController extends CallController {
  _PreviewCallController(ContactRepository contacts)
    : super(
        TcpMessageTransport(callCapable: false),
        contacts: contacts,
        historyStorage: _PreviewCalls(),
      );
  @override
  int get duration => 134;
}

class _PreviewCalls extends CallHistoryStorage {
  @override
  Future<List<RecentCall>> update(List<RecentCall> additions) async => [
    for (final (index, row) in const [
      ('elena', 'Elena Rostova', CallOutcome.completed, false),
      ('noah', 'Noah Kim', CallOutcome.missed, false),
      ('marco', 'Marco Costa', CallOutcome.completed, true),
    ].indexed)
      RecentCall(
        id: 'call-$index',
        contactId: row.$1,
        name: row.$2,
        outgoing: row.$4,
        startedAt: DateTime(2026, 11, 28 - index, 9, 34),
        outcome: row.$3,
        durationSeconds: 134,
      ),
  ];
}

class _MemoryHistory implements ChatHistoryStorage {
  String? _data;
  @override
  Future<String?> read() async => _data;
  @override
  Future<void> write(String data) async => _data = data;
  @override
  Future<void> clear() async => _data = null;
}

class _PreviewProfile implements UserProfileStore {
  @override
  Future<LocalUserProfile> load() async =>
      const LocalUserProfile(username: '', configured: false);
  @override
  Future<void> complete(String username) async {}
}
