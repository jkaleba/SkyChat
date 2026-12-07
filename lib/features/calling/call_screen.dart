import 'package:flutter/material.dart';
import '../../design_system/sky_glass.dart';
import '../../design_system/sky_tokens.dart';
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
          : _ActiveCall(calls: calls, embedded: embedded);
      if (embedded) return body;
      return SkyScaffold(
        appBar: calls.hasCall
            ? null
            : const SkyAppBar(title: Text('Voice call')),
        body: SafeArea(child: body),
      );
    },
  );
}

class _ActiveCall extends StatelessWidget {
  const _ActiveCall({required this.calls, required this.embedded});
  final CallController calls;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = calls.state;
    final connected = state == 'active' || state == 'reconnecting';
    final status = switch (state) {
      'active' => 'Verified · Offline voice',
      'incoming' => 'Incoming voice call',
      'ringing' => 'Ringing…',
      'connecting' => 'Connecting audio…',
      'reconnecting' => 'Reconnecting…',
      _ => 'Calling…',
    };
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 22),
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SkyStatus(status, ready: state == 'active'),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Column(
                    children: [
                      const SkyOrb(
                        Icons.person_outline,
                        size: 126,
                        rings: true,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        calls.contactName,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                      if (calls.connectedAt != null)
                        Text(
                          '${calls.duration ~/ 60}:${(calls.duration % 60).toString().padLeft(2, '0')}',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontFamily: SkyTokens.monoFont,
                          ),
                        ),
                      if (calls.error != null)
                        Text(calls.error!, textAlign: TextAlign.center),
                    ],
                  ),
                ),
                Column(
                  children: [
                    SkyGlassSurface(
                      floating: true,
                      padding: const EdgeInsets.all(10),
                      radius: 28,
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          if (state == 'incoming')
                            SkyGlassButton(
                              label: 'Answer',
                              icon: Icons.call,
                              primary: true,
                              onPressed: calls.answer,
                            ),
                          if (connected) ...[
                            IconButton.filledTonal(
                              tooltip: calls.muted ? 'Unmute' : 'Mute',
                              onPressed: calls.toggleMute,
                              icon: Icon(
                                calls.muted ? Icons.mic_off : Icons.mic,
                              ),
                            ),
                            IconButton.filledTonal(
                              tooltip: calls.speaker
                                  ? 'Use earpiece'
                                  : 'Use speaker',
                              onPressed: calls.toggleSpeaker,
                              icon: const Icon(Icons.volume_up),
                            ),
                          ],
                          if (connected)
                            IconButton.filled(
                              tooltip: 'Hang up',
                              style: IconButton.styleFrom(
                                backgroundColor: theme.colorScheme.error,
                                foregroundColor: theme.colorScheme.onError,
                              ),
                              icon: const Icon(Icons.call_end),
                              onPressed: () => calls.end('Call ended'),
                            )
                          else
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: theme.colorScheme.error,
                                foregroundColor: theme.colorScheme.onError,
                              ),
                              onPressed: () => calls.end(
                                state == 'incoming'
                                    ? 'Call declined'
                                    : 'Call ended',
                                kind: state == 'incoming'
                                    ? 'declined'
                                    : state == 'outgoing' || state == 'ringing'
                                    ? 'cancel'
                                    : 'end',
                              ),
                              icon: const Icon(Icons.call_end),
                              label: Text(
                                state == 'incoming' ? 'Decline' : 'Hang up',
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Keep SkyChat open during the call.',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (!embedded)
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Back to SkyChat'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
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
        Text('Calls', style: Theme.of(context).textTheme.displaySmall),
        const SizedBox(height: 4),
        const Text('Offline voice calls with verified contacts nearby.'),
        const SizedBox(height: 24),
        Text('Recent calls', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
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
          const SkyEmptyState(
            'No calls yet. Open Contacts to call someone in your group.',
            icon: Icons.call_outlined,
          ),
        if (history.entries.isNotEmpty)
          SkyGlassSurface(
            child: Column(
              children: [
                for (final (index, call) in history.entries.indexed) ...[
                  if (index > 0) const Divider(height: 1, indent: 64),
                  ListTile(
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
                ],
              ],
            ),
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
