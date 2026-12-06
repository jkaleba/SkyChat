import 'dart:async';
import 'package:flutter/material.dart';
import '../../design_system/sky_glass.dart';
import '../../design_system/sky_message.dart';
import '../../design_system/sky_tokens.dart';
import '../../core/contacts/contact_repository.dart';
import '../../core/calling/call_controller.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({
    super.key,
    this.repository = const ContactRepository(),
    this.calls,
    this.embedded = false,
    this.onUsernameChanged,
    this.nfcReaderOnly = false,
  });
  final ContactRepository repository;
  final CallController? calls;
  final bool embedded;
  final ValueChanged<String>? onUsernameChanged;
  final bool nfcReaderOnly;
  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  ContactSnapshot? snapshot;
  String _username = 'Guest';
  String? error;
  String _query = '';
  bool busy = false;
  @override
  void initState() {
    super.initState();
    widget.calls?.addListener(_callsChanged);
    unawaited(load());
  }

  void _callsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.calls?.removeListener(_callsChanged);
    super.dispose();
  }

  Future<void> load() async {
    try {
      final result = await widget.repository.load();
      final username = await widget.repository.loadUsername();
      await widget.calls?.refreshContacts();
      if (mounted) {
        setState(() {
          snapshot = result;
          _username = username;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Cannot access contacts on this device. Retry, or reset contacts if their keys were lost.',
        );
      }
    }
  }

  Future<void> _editUsername() async {
    final field = TextEditingController(text: _username);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => SkyDialog(
        title: const Text('Your username'),
        content: TextField(controller: field, maxLength: 32, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final trimmed = field.text.trim();
              if (trimmed.isNotEmpty) Navigator.pop(context, trimmed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), field.dispose);
    if (value != null && mounted) {
      await widget.repository.saveUsername(value);
      widget.onUsernameChanged?.call(value);
      if (mounted) setState(() => _username = value);
    }
  }

  Future<void> _openPairing() async {
    final previousIds = {
      for (final c in snapshot?.contacts ?? const <SavedContact>[]) c.id,
    };
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ContactPairingScreen(
          repository: widget.repository,
          username: _username,
          twoTapPairing: widget.nfcReaderOnly,
        ),
      ),
    );
    if (!mounted) return;
    await load();
    if (mounted) await _promptRenameIfDuplicate(previousIds);
  }

  Future<void> _promptRenameIfDuplicate(Set<String> previousIds) async {
    final contacts = snapshot?.contacts ?? const <SavedContact>[];
    final counts = <String, int>{};
    for (final c in contacts) {
      final key = c.name.trim().toLowerCase();
      counts[key] = (counts[key] ?? 0) + 1;
    }
    SavedContact? duplicate;
    for (final c in contacts) {
      final key = c.name.trim().toLowerCase();
      if ((counts[key] ?? 0) > 1 && !previousIds.contains(c.id)) {
        duplicate = c;
        break;
      }
    }
    if (duplicate == null || !mounted) return;
    final target = duplicate;
    final field = TextEditingController(text: target.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => SkyDialog(
        title: const Text('Duplicate contact name'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'A contact named "${target.name}" already exists. Please rename this contact.',
            ),
            const SizedBox(height: 12),
            TextField(controller: field, maxLength: 32, autofocus: true),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final trimmed = field.text.trim();
              if (trimmed.isNotEmpty) Navigator.pop(context, trimmed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(seconds: 1), field.dispose);
    if (newName != null && newName != target.name && mounted) {
      await run(() => widget.repository.rename(target.id, newName));
    }
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
      await load();
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not update contacts. Please retry.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => SkyDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> change(SavedContact contact, String action) async {
    if (action == 'rename') {
      final field = TextEditingController(text: contact.name);
      final value = await showDialog<String>(
        context: context,
        builder: (context) => SkyDialog(
          title: const Text('Contact name'),
          content: TextField(controller: field, maxLength: 32, autofocus: true),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                if (field.text.trim().isNotEmpty) {
                  Navigator.pop(context, field.text.trim());
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
      // Dialog route may still be animating; let its TextField detach first.
      Future<void>.delayed(const Duration(seconds: 1), field.dispose);
      if (value != null && mounted) {
        await run(() => widget.repository.rename(contact.id, value));
      }
    } else {
      final block = action == 'block';
      if (await confirm(
            block ? 'Block ${contact.name}?' : 'Delete ${contact.name}?',
            block
                ? 'This contact will not be able to request calls or pair again. Chat group membership stays unchanged.'
                : 'Remove saved trust. You will need to pair by NFC again. Deleting a blocked contact also removes its block.',
          ) &&
          mounted) {
        await run(
          () => block
              ? widget.repository.block(contact.id)
              : widget.repository.delete(contact.id),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final actions = [
      IconButton(
        onPressed: busy ? null : load,
        tooltip: 'Refresh contacts',
        icon: const Icon(Icons.refresh),
      ),
      IconButton(
        tooltip: 'Reset contact identity',
        icon: const Icon(Icons.delete_forever),
        onPressed: busy
            ? null
            : () async {
                if (await confirm(
                      'Reset all contacts?',
                      'Deletes your contact identity and all saved contacts. Everyone must pair with you by NFC again.',
                    ) &&
                    mounted) {
                  await run(widget.repository.reset);
                }
              },
      ),
    ];
    final contacts = (snapshot?.contacts ?? const <SavedContact>[])
        .where((contact) => contact.name.toLowerCase().contains(_query))
        .toList();
    final body = ListView(
      padding: SkyTokens.page,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Contacts',
                style: Theme.of(context).textTheme.displaySmall,
              ),
            ),
            SkyGlassButton(
              onPressed: busy || snapshot == null ? null : _openPairing,
              icon: Icons.nfc,
              label: 'Add contact',
            ),
          ],
        ),
        const SizedBox(height: 16),
        SkyTextField(
          label: 'Search contacts',
          icon: Icons.search,
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
        ),
        const SizedBox(height: 20),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (snapshot == null && error == null) const LinearProgressIndicator(),
        if (snapshot != null && contacts.isEmpty)
          SkyEmptyState(
            _query.isEmpty
                ? 'No contacts yet. Tap Add contact to pair by NFC.'
                : 'No contacts match your search.',
            icon: Icons.people_outline,
          ),
        if (contacts.isNotEmpty)
          SkyGlassSurface(
            child: Column(
              children: [
                for (final (index, contact) in contacts.indexed) ...[
                  if (index > 0) const Divider(height: 1, indent: 66),
                  SkyMemberTile(
                    name: contact.name,
                    blocked: contact.trust == ContactTrust.blocked,
                    subtitle: switch (contact.trust) {
                      ContactTrust.pending =>
                        'Pairing incomplete — repeat NFC on both phones',
                      ContactTrust.verified =>
                        widget.calls?.availability(contact.id) ??
                            'Verified by NFC',
                      ContactTrust.blocked =>
                        'Blocked — delete to allow a new NFC pairing',
                    },
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (contact.trust == ContactTrust.verified &&
                            widget.calls != null)
                          IconButton(
                            tooltip: 'Call',
                            icon: const Icon(Icons.call),
                            onPressed:
                                busy ||
                                    widget.calls!.hasCall ||
                                    widget.calls!.peerFor(contact.id) == null
                                ? null
                                : () => widget.calls!.dial(contact.id),
                          ),
                        PopupMenuButton<String>(
                          enabled: !busy,
                          onSelected: (value) => change(contact, value),
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'rename',
                              child: Text('Rename'),
                            ),
                            if (contact.trust != ContactTrust.blocked)
                              const PopupMenuItem(
                                value: 'block',
                                child: Text('Block'),
                              ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 24),
        SkyGlassSurface(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.badge_outlined)),
            title: const Text('Your username'),
            subtitle: Text(_username),
            trailing: IconButton(
              tooltip: 'Change username',
              icon: const Icon(Icons.edit),
              onPressed: busy ? null : _editUsername,
            ),
            onTap: busy ? null : _editUsername,
          ),
        ),
        if (widget.embedded)
          Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
      ],
    );
    if (widget.embedded) return body;
    return SkyScaffold(
      appBar: SkyAppBar(title: const Text('Contacts'), actions: actions),
      body: body,
    );
  }
}

class ContactPairingScreen extends StatefulWidget {
  const ContactPairingScreen({
    super.key,
    required this.repository,
    required this.username,
    this.twoTapPairing = false,
  });
  final ContactRepository repository;
  final String username;
  final bool twoTapPairing;
  @override
  State<ContactPairingScreen> createState() => _ContactPairingScreenState();
}

class _ContactPairingScreenState extends State<ContactPairingScreen>
    with WidgetsBindingObserver {
  Timer? timer;
  Map<String, dynamic>? pairing;
  bool busy = false;
  bool polling = false;
  bool started = false;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(milliseconds: 500), (_) => poll());
    unawaited(_start());
  }

  Future<void> _start() => run(
    () => widget.repository.startPairing(
      widget.username,
      reader: widget.twoTapPairing ? true : null,
    ),
  );

  Future<void> poll() async {
    if (polling || busy || !started) return;
    polling = true;
    try {
      final status = await widget.repository.pairingStatus();
      if (mounted) setState(() => pairing = status);
    } catch (_) {
      /* Actions show failures; polling must not create error loops. */
    } finally {
      polling = false;
    }
  }

  Future<void> run(Future<void> Function() action, {String? failure}) async {
    setState(() {
      busy = true;
      error = null;
      started = true;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              failure ??
              (widget.twoTapPairing
                  ? 'Pairing failed. Keep both phones unlocked, open Add contact on both phones, and start again.'
                  : 'Pairing failed. Enable NFC, keep both phones unlocked, and start again.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    await poll();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(widget.repository.stopPairing().catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(widget.repository.stopPairing().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = pairing?['state'];
    final name = pairing?['name'] as String? ?? 'this person';
    final attempt = pairing?['attempt'] as String?;
    final saved = state == 'verified';
    final review = state == 'confirm';
    final waitingForReceipt =
        widget.twoTapPairing && pairing?['approved'] == true;
    final stopped = state == 'stopped' || (error != null && !review);
    final String title;
    final String guidance;
    if (saved) {
      title = '$name is in your contacts';
      guidance = 'Saved on this phone.';
    } else if (stopped) {
      title = 'Pairing stopped';
      guidance =
          error ??
          pairing?['error'] as String? ??
          'Start a new tap when you are ready.';
    } else if (review && waitingForReceipt) {
      title = 'Tap the same Android phone again';
      guidance = 'Once both people confirm, touch the phones again to finish.';
    } else if (review) {
      title = widget.twoTapPairing
          ? 'Compare your codes'
          : 'Add $name to your contacts?';
      guidance = widget.twoTapPairing
          ? 'Separate the phones and compare the full code on both screens. Then tap again to finish.'
          : 'When both screens show words, separate the phones. The words help you check who you tapped. Save only if all four match in the same order.';
    } else {
      title = 'Touch the phones together';
      guidance =
          'Open Contacts and tap Add contact on the other phone too. Hold the backs of the unlocked phones together.';
    }
    return SkyScaffold(
      appBar: const SkyAppBar(title: Text('Pair contact'), centerTitle: true),
      bottomNavigationBar: saved || stopped
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: SkyGlassSurface(
                floating: true,
                radius: 26,
                padding: const EdgeInsets.all(4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (review && !waitingForReceipt)
                      FilledButton(
                        onPressed: busy
                            ? null
                            : () => run(
                                () => widget.repository.approvePairing(attempt),
                                failure:
                                    'Could not save this contact. Try again.',
                              ),
                        child: Text(
                          widget.twoTapPairing
                              ? 'Codes match'
                              : 'Words match, save contact',
                        ),
                      ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              await run(widget.repository.stopPairing);
                              if (context.mounted) {
                                await Navigator.maybePop(context);
                              }
                            },
                      child: Text(
                        review && !widget.twoTapPairing
                            ? 'Cancel without saving'
                            : 'Cancel pairing',
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 20),
                    SkyOrb(
                      saved
                          ? Icons.check_rounded
                          : stopped
                          ? Icons.nfc
                          : Icons.tap_and_play,
                      size: review ? 120 : 208,
                      symbol: saved || stopped || review
                          ? null
                          : const _PairingPhones(),
                    ),
                    const SizedBox(height: 28),
                    Semantics(
                      liveRegion: true,
                      header: true,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(guidance, textAlign: TextAlign.center),
                    if (!review && !saved && !stopped) ...[
                      const SizedBox(height: 16),
                      const SkyStatus('Ready for NFC tap', ready: true),
                    ],
                    if (review && !waitingForReceipt) ...[
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            pairing!['code'] as String,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ),
                      if (error != null)
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                    const SizedBox(height: 14),
                    if (stopped)
                      FilledButton(
                        onPressed: busy ? null : _start,
                        child: const Text('Try again'),
                      ),
                    if (saved)
                      FilledButton(
                        onPressed: () => Navigator.maybePop(context),
                        child: const Text('Done'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PairingPhones extends StatelessWidget {
  const _PairingPhones();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (angle, active) in [(-.16, true), (.14, false)])
          Transform.rotate(
            angle: angle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: active ? scheme.primary : scheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Icon(
                active ? Icons.phone_android : Icons.nfc,
                size: 19,
                color: active ? scheme.onPrimary : scheme.primary,
              ),
            ),
          ),
      ],
    );
  }
}
