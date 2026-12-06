import 'package:flutter/material.dart';
import '../../core/calling/call_controller.dart';
import '../../core/calling/call_history.dart';

class CallScreen extends StatelessWidget {
  const CallScreen({super.key, required this.calls, this.embedded = false});
  final CallController calls;
  final bool embedded;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: calls,
    builder: (context, _) {
      final body = !calls.hasCall
          ? _RecentCalls(calls: calls, embedded: embedded)
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(Icons.account_circle, size: 88),
                Text(
                  calls.contactName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 16),
                Text(
                  switch (calls.state) {
                    'outgoing' => 'Calling…',
                    'ringing' => 'Ringing…',
                    'incoming' => 'Incoming voice call',
                    'connecting' => 'Connecting audio…',
                    'active' => 'Connected',
                    'reconnecting' => 'Reconnecting…',
                    _ => 'Voice call',
                  },
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (calls.connectedAt != null)
                  Text(
                    '${calls.duration ~/ 60}:${(calls.duration % 60).toString().padLeft(2, '0')}',
                    textAlign: TextAlign.center,
                  ),
                if (calls.error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(calls.error!, textAlign: TextAlign.center),
                  ),
                const SizedBox(height: 24),
                if (calls.state == 'incoming')
                  FilledButton.icon(
                    onPressed: calls.answer,
                    icon: const Icon(Icons.call),
                    label: const Text('Answer'),
                  ),
                if (calls.state == 'active' ||
                    calls.state == 'reconnecting') ...[
                  OutlinedButton.icon(
                    onPressed: calls.toggleMute,
                    icon: Icon(calls.muted ? Icons.mic_off : Icons.mic),
                    label: Text(calls.muted ? 'Unmute' : 'Mute'),
                  ),
                  OutlinedButton.icon(
                    onPressed: calls.toggleSpeaker,
                    icon: const Icon(Icons.volume_up),
                    label: Text(calls.speaker ? 'Use earpiece' : 'Use speaker'),
                  ),
                ],
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () => calls.end(
                    calls.state == 'incoming' ? 'Call declined' : 'Call ended',
                    kind: calls.state == 'incoming'
                        ? 'declined'
                        : ['outgoing', 'ringing'].contains(calls.state)
                        ? 'cancel'
                        : 'end',
                  ),
                  icon: const Icon(Icons.call_end),
                  label: Text(
                    calls.state == 'incoming' ? 'Decline' : 'Hang up',
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Keep SkyChat open. Leaving the app ends this call. You can return to chat while talking.',
                ),
                if (!embedded)
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Back to SkyChat'),
                  ),
              ],
            );
      if (embedded) return body;
      return Scaffold(
        appBar: AppBar(title: const Text('Voice call')),
        body: body,
      );
    },
  );
}

class _RecentCalls extends StatelessWidget {
  const _RecentCalls({required this.calls, required this.embedded});
  final CallController calls;
  final bool embedded;

  String _when(BuildContext context, DateTime start) {
    final local = start.toLocal();
    final strings = MaterialLocalizations.of(context);
    final day = DateUtils.isSameDay(local, DateTime.now())
        ? 'Today'
        : strings.formatShortDate(local);
    return '$day, ${TimeOfDay.fromDateTime(local).format(context)}';
  }

  String _details(RecentCall call) {
    final direction = call.outgoing ? 'Outgoing' : 'Incoming';
    final seconds = call.durationSeconds;
    final result = switch (call.outcome) {
      CallOutcome.completed =>
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
      CallOutcome.missed => 'Missed',
      CallOutcome.noAnswer => 'No answer',
      CallOutcome.declined => 'Declined',
      CallOutcome.cancelled => 'Cancelled',
      CallOutcome.busy => 'Busy',
      CallOutcome.failed => 'Failed',
    };
    return '$direction · $result';
  }

  @override
  Widget build(BuildContext context) {
    final history = calls.history;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Recent calls', style: Theme.of(context).textTheme.headlineSmall),
        if (!embedded && calls.error != null) Text(calls.error!),
        if (history.error != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(history.error!),
            trailing: TextButton(
              onPressed: history.sync,
              child: const Text('Retry'),
            ),
          ),
        if (history.entries.isEmpty && history.loading)
          const LinearProgressIndicator()
        else if (history.entries.isEmpty && history.error == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No calls yet. Open Contacts to call someone in your group.',
            ),
          ),
        for (final call in history.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              call.outcome == CallOutcome.missed
                  ? Icons.call_missed
                  : call.outgoing
                  ? Icons.call_made
                  : Icons.call_received,
            ),
            title: Text(calls.saved[call.contactId]?.name ?? call.name),
            subtitle: Text(
              '${_details(call)}\n${_when(context, call.startedAt)}',
            ),
            isThreeLine: true,
            trailing: calls.canCallBack(call.contactId)
                ? IconButton(
                    tooltip: 'Call back',
                    icon: const Icon(Icons.call),
                    onPressed: () => calls.dial(call.contactId),
                  )
                : null,
          ),
        if (!embedded)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
      ],
    );
  }
}
