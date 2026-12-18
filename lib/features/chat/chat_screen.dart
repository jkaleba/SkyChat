import 'dart:async';
import 'dart:typed_data' as typed;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../design_system/sky_glass.dart';
import '../../design_system/sky_message.dart';
import 'package:flutter/services.dart';

import '../../core/contacts/contact_repository.dart';
import '../../core/messaging/tcp_message_transport.dart';
import '../../core/messaging/chat_session_controller.dart';
import '../../core/models/chat_attachment.dart';
import '../../core/models/chat_message.dart';
import '../../core/models/participant.dart';
import 'private_membership_panel.dart';
import '../history/saved_chats_screen.dart';
import 'chat_media.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.chat,
    this.contacts = const ContactRepository(),
    this.removePrivateMember,
    this.openContacts,
    this.openCall,
    this.groupActions,
  });
  final ChatSessionController chat;
  final ContactRepository contacts;
  final Future<void> Function(String id)? removePrivateMember;
  final FutureOr<void> Function()? openContacts;
  final VoidCallback? openCall;
  final WidgetBuilder? groupActions;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final TextEditingController _text;
  Map<String, String> _contactNames = {};
  bool _contactsLoaded = false;
  bool _preparingAttachment = false;
  ChatAttachment? _attachmentDraft;
  String? _attachmentGroup;

  bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> _prepareAttachment(AttachmentKind kind) async {
    final group = widget.chat.transport.groupId;
    if (_preparingAttachment || group == null) return;
    setState(() => _preparingAttachment = true);
    try {
      final ChatAttachment? attachment;
      if (kind == AttachmentKind.image) {
        final bytes = await chatMediaChannel.invokeMethod<typed.Uint8List>(
          'pickImage',
        );
        if (!mounted || bytes == null) return;
        final photo = ChatAttachment(kind, bytes);
        attachment = await confirmChatPhoto(context, photo) ? photo : null;
      } else {
        attachment = await showDialog<ChatAttachment>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const VoiceMessageDialog(),
        );
      }
      if (!mounted || attachment == null) return;
      if (widget.chat.transport.groupId != group || widget.chat.sessionEnded) {
        _mediaError('The group changed before the attachment could be sent.');
        return;
      }
      setState(() {
        _attachmentDraft = attachment;
        _attachmentGroup = group;
      });
      _sendAttachment();
    } on PlatformException catch (error) {
      if (mounted) {
        _mediaError(error.message ?? 'Could not prepare the attachment.');
      }
    } on FormatException {
      if (mounted) _mediaError('Could not prepare the attachment.');
    } on MissingPluginException {
      if (mounted) _mediaError('Attachments are unavailable on this device.');
    } finally {
      if (mounted) setState(() => _preparingAttachment = false);
    }
  }

  void _mediaError(String message) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );

  void _sendAttachment() {
    final attachment = _attachmentDraft;
    if (attachment == null || _attachmentGroup != widget.chat.transport.groupId) {
      return;
    }
    if (widget.chat.queueAttachment(attachment)) {
      setState(() => _attachmentDraft = null);
    }
  }

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: widget.chat.draft);
    widget.chat.addListener(_syncDraft);
    unawaited(_loadContacts());
  }

  Future<void> _loadContacts() async {
    try {
      final snapshot = await widget.contacts.load();
      if (!mounted) return;
      setState(() {
        _contactNames = {
          for (final c in snapshot.contacts)
            if (c.trust == ContactTrust.verified) c.id: c.name,
        };
        _contactsLoaded = true;
      });
    } on MissingPluginException {
      // Ignored in tests without contacts channel.
    } on PlatformException {
      // Best-effort.
    }
  }

  String _senderLabel(ChatMessage message) {
    if (message.senderId == widget.chat.selfId) return 'You';
    if (message.senderId.isEmpty) return message.senderName;
    final contactId =
        message.senderContactId ??
        widget.chat.members
            .where((p) => p.id == message.senderId)
            .map((p) => p.contactId)
            .firstOrNull;
    return resolveSenderLabel(
      senderName: message.senderName,
      senderContactId: contactId,
      contactNames: _contactNames,
      contactsLoaded: _contactsLoaded,
    );
  }

  String _participantLabel(Participant participant) {
    if (participant.id == widget.chat.selfId) return participant.displayName;
    return resolveSenderLabel(
      senderName: participant.displayName,
      senderContactId: participant.contactId,
      contactNames: _contactNames,
      contactsLoaded: _contactsLoaded,
    );
  }

  void _syncDraft() {
    if (_text.text != widget.chat.draft) {
      _text.value = TextEditingValue(
        text: widget.chat.draft,
        selection: TextSelection.collapsed(offset: widget.chat.draft.length),
      );
    }
  }

  Future<void> _startNewChat() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => SkyDialog(
        title: const Text('Start a new chat?'),
        content: const Text(
          'Starts a separate conversation. Previous messages and drafts stay in saved history when local saving is enabled. Unconfirmed messages will not be sent to the new session.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Start new chat'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) widget.chat.startNewChat();
  }

  Future<void> _removeMember(String id, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => SkyDialog(
        title: Text('Remove $name?'),
        content: const Text(
          'Their saved access will stop working. Older NFC invitations will also expire. They can join again only with a new NFC invitation.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.removePrivateMember!(id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not remove this member. Check the group connection and retry.',
            ),
          ),
        );
      }
    }
  }

  String _deliveryLabel(String id) {
    final delivery = widget.chat.deliveryFor(id);
    return switch (delivery?.checks ?? 1) {
      3 => 'Everyone received it; not a read receipt',
      2 => 'Someone else received it; not a read receipt',
      _ => 'Accepted by host; not a read receipt',
    };
  }

  void _showDelivery(String id) => showModalBottomSheet<void>(
    context: context,
    builder: (_) => ListenableBuilder(
      listenable: widget.chat,
      builder: (context, _) {
        final delivery = widget.chat.deliveryFor(id);
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(
                title: Text('Message delivery'),
                subtitle: Text('Received by the app, not necessarily read.'),
              ),
              const ListTile(
                leading: Icon(Icons.check),
                title: Text('Host received it'),
              ),
              if (delivery == null)
                const ListTile(title: Text('Recipient details unavailable'))
              else ...[
                ListTile(
                  title: Text(
                    '${delivery.received.length} of ${delivery.recipients.length} other phones received it',
                  ),
                  subtitle: const Text(
                    'Phones connected when the host accepted this message.',
                  ),
                ),
                if (delivery.recipients.isEmpty)
                  const ListTile(
                    title: Text('No other recipient phones were connected.'),
                  ),
                for (final p in delivery.recipients)
                  ListTile(
                    title: Text(
                      p.id == delivery.hostId
                          ? '${_participantLabel(p)} (host)'
                          : _participantLabel(p),
                    ),
                    subtitle: Text(
                      delivery.received.contains(p.id)
                          ? 'Received'
                          : 'Awaiting confirmation',
                    ),
                    leading: Icon(
                      delivery.received.contains(p.id)
                          ? Icons.done_all
                          : Icons.schedule,
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    ),
  );

  Widget _deliveryChecks(String id) {
    final checks = widget.chat.deliveryFor(id)?.checks ?? 1;
    return Tooltip(
      message: _deliveryLabel(id),
      child: TextButton(
        onPressed: () => _showDelivery(id),
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
        child: SizedBox(
          width: 14 + (checks - 1) * 7,
          height: 14,
          child: Stack(
            children: [
              for (var i = 0; i < checks; i++)
                Positioned(
                  left: i * 7,
                  child: const Icon(Icons.check, size: 14),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    widget.chat.removeListener(_syncDraft);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.chat,
    builder: (context, _) {
      final chat = widget.chat;
      final ready = chat.status == ChatStatus.ready && !chat.sessionEnded;
      final canAttach = ready && chat.transport.supportsMedia && !chat.sending;
      final attachment = _attachmentGroup == chat.transport.groupId
          ? _attachmentDraft
          : null;
      final messages = chat.messages;
      final scheme = Theme.of(context).colorScheme;
      return SkyScaffold(
        atmosphere: false,
        appBar: SkyAppBar(
          centerTitle: true,
          title: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                chat.isPrivateGroup ? 'Private group' : 'Group chat',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (ready)
                Text(
                  '${chat.participants.length} nearby${chat.transport.privateChannelAuthenticated ? ' ? Encrypted' : ''}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          actions: [
            if (widget.openContacts != null)
              IconButton(
                tooltip: 'Contacts and calls',
                onPressed: () async {
                  await widget.openContacts!();
                  if (mounted) await _loadContacts();
                },
                icon: const Icon(Icons.contacts),
              ),
            if (widget.openCall != null)
              IconButton(
                tooltip: 'Current call',
                onPressed: widget.openCall,
                icon: const Icon(Icons.call),
              ),
            IconButton(
              tooltip: 'Group details and participants',
              icon: const Icon(Icons.info_outline),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => SkyScaffold(
                    appBar: const SkyAppBar(
                      title: Text('Group details'),
                      centerTitle: true,
                    ),
                    body: ListenableBuilder(
                      listenable: chat,
                      builder: (context, _) => SafeArea(
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            const SkyOrb(
                              Icons.explore_outlined,
                              size: 80,
                              rings: false,
                            ),
                            const SizedBox(height: 8),
                            Center(
                              child: Text(
                                chat.isPrivateGroup
                                    ? 'Private group'
                                    : 'Public group',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineSmall,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: SkyStatus(
                                chat.status == ChatStatus.ready
                                    ? 'Connected'
                                    : 'Disconnected',
                                ready: chat.status == ChatStatus.ready,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              'Participants (${chat.members.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            SkyGlassSurface(
                              child: Column(
                                children: [
                                  for (final p in chat.members)
                                    SkyMemberTile(
                                      name: _participantLabel(p),
                                      subtitle: p.id == chat.selfId
                                          ? 'You'
                                          : chat.participants.any(
                                              (active) => active.id == p.id,
                                            )
                                          ? 'Connected'
                                          : 'Offline member',
                                      trailing:
                                          widget.removePrivateMember != null &&
                                              chat.canManagePrivateMembers &&
                                              p.id != chat.selfId
                                          ? IconButton(
                                              tooltip:
                                                  'Remove ${p.displayName}',
                                              onPressed: chat.removingMember
                                                  ? null
                                                  : () => _removeMember(
                                                      p.id,
                                                      p.displayName,
                                                    ),
                                              icon: const Icon(
                                                Icons.person_remove_outlined,
                                              ),
                                            )
                                          : null,
                                    ),
                                ],
                              ),
                            ),
                            if (widget.groupActions != null)
                              widget.groupActions!(context),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              PrivateMembershipPanel(transport: chat.transport),
              if (!ready || chat.error != null)
                ListTile(
                  dense: true,
                  title: Text(
                    chat.sessionEnded
                        ? 'Chat session ended'
                        : switch (chat.status) {
                            ChatStatus.ready => 'Chat connected',
                            ChatStatus.connecting => 'Connecting to chat...',
                            ChatStatus.offline => 'Chat disconnected',
                          },
                  ),
                  subtitle: Text(
                    chat.error ??
                        (chat.transport.privateChannelAuthenticated
                            ? 'Private connection encrypted. The host forwards messages. History is kept in memory.'
                            : 'Prototype: no end-to-end encryption. History is kept in memory only.'),
                  ),
                  trailing: chat.sessionEnded && chat.networkConnected
                      ? TextButton(
                          onPressed: _startNewChat,
                          child: const Text('Start new chat'),
                        )
                      : chat.status == ChatStatus.offline && !chat.sessionEnded
                      ? TextButton(
                          onPressed: chat.networkConnected ? chat.retry : null,
                          child: const Text('Retry chat'),
                        )
                      : null,
                ),
              if (chat.historyWarning != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(chat.historyWarning!),
                ),
              if (!chat.networkConnected)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text('Rejoin the host\'s Wi-Fi group to resume chat.'),
                ),
              Expanded(
                child: messages.isEmpty
                    ? const Center(child: Text('No messages yet. Say hello!'))
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.all(16),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final entry = messages[messages.length - 1 - index];
                          final message = entry.message;
                          if (message.senderId.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(8),
                              child: Center(child: Text(message.text)),
                            );
                          }
                          final mine = message.senderId == chat.selfId;
                          return SkyMessageBubble(
                            key: ValueKey(message.id),
                            mine: mine,
                            failed: entry.delivery == DeliveryState.failed,
                            sender: _senderLabel(message),
                            message: message.text,
                            content: message.attachment == null
                                ? null
                                : ChatMessageBody(message: message),
                            delivery: !mine
                                ? null
                                : switch (entry.delivery) {
                                    DeliveryState.confirmed => _deliveryChecks(
                                      message.id,
                                    ),
                                    DeliveryState.pending => const Text(
                                      'Sending…',
                                    ),
                                    DeliveryState.failed => Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        const Text('Not confirmed'),
                                        TextButton(
                                          onPressed: ready && !chat.sending
                                              ? () => chat.retryMessage(
                                                  '${message.senderId}:${message.id}',
                                                )
                                              : null,
                                          child: const Text('Retry message'),
                                        ),
                                      ],
                                    ),
                                  },
                          );
                        },
                      ),
              ),
              if (chat.history != null)
                ListenableBuilder(
                  listenable: chat.history!,
                  builder: (context, _) => chat.history!.error == null
                      ? const SizedBox.shrink()
                      : TextButton.icon(
                          icon: const Icon(Icons.error_outline),
                          label: const Text(
                            'Messages are not being saved. Manage history',
                          ),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SavedChatsScreen(
                                history: chat.history!,
                                contacts: widget.contacts,
                              ),
                            ),
                          ),
                        ),
                ),
              if (chat.sendError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    chat.sendError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_android &&
                  (chat.transport.supportsMedia || attachment != null))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      if (attachment == null) ...[
                        IconButton(
                          tooltip: 'Attach photo',
                          onPressed: canAttach && !_preparingAttachment
                              ? () => _prepareAttachment(AttachmentKind.image)
                              : null,
                          icon: const Icon(Icons.photo_outlined),
                        ),
                        IconButton(
                          tooltip: 'Record voice message',
                          onPressed: canAttach && !_preparingAttachment
                              ? () => _prepareAttachment(AttachmentKind.voice)
                              : null,
                          icon: const Icon(Icons.mic_none),
                        ),
                      ] else ...[
                        Expanded(
                          child: Text('${attachment.kind.label} ready to send'),
                        ),
                        IconButton(
                          tooltip: 'Discard attachment',
                          onPressed: _preparingAttachment
                              ? null
                              : () => setState(() => _attachmentDraft = null),
                          icon: const Icon(Icons.close),
                        ),
                        TextButton(
                          onPressed: canAttach && !_preparingAttachment
                              ? _sendAttachment
                              : null,
                          child: const Text('Send attachment'),
                        ),
                      ],
                    ],
                  ),
                ),
              SkyMessageComposer(
                controller: _text,
                sending: chat.sending,
                onChanged: (value) => chat.draft = value,
                maxLength: TcpMessageTransport.maxTextLength,
                onSend: ready && !chat.sending ? chat.sendDraft : null,
              ),
            ],
          ),
        ),
      );
    },
  );
}
