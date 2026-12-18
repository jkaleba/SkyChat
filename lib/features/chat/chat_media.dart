import 'dart:async';
import 'dart:typed_data' as typed;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/chat_attachment.dart';
import '../../core/models/chat_message.dart';

const chatMediaChannel = MethodChannel('com.skychat/chat_media');

class ChatMessageBody extends StatelessWidget {
  const ChatMessageBody({super.key, required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) => switch (message.attachment) {
    final attachment? => ChatAttachmentView(attachment: attachment),
    null => SelectableText(message.text),
  };
}

class ChatAttachmentView extends StatelessWidget {
  const ChatAttachmentView({super.key, required this.attachment});

  final ChatAttachment attachment;

  @override
  Widget build(BuildContext context) {
    if (attachment.kind == AttachmentKind.voice) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VoicePlayback(bytes: attachment.bytes),
          if (attachment.transcript.isNotEmpty)
            TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Voice message transcript'),
                  content: SingleChildScrollView(
                    child: SelectableText(attachment.transcript),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
              child: const Text('Show transcript'),
            )
          else
            const Text('No transcript'),
        ],
      );
    }
    return Semantics(
      button: true,
      label: 'Open photo',
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => Scaffold(
              appBar: AppBar(title: const Text('Photo')),
              body: Center(
                child: InteractiveViewer(
                  child: _photo(attachment.bytes),
                ),
              ),
            ),
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: _photo(attachment.bytes, thumbnail: true),
        ),
      ),
    );
  }
}

Widget _photo(typed.Uint8List bytes, {bool thumbnail = false}) => Image.memory(
  bytes,
  fit: BoxFit.contain,
  cacheWidth: thumbnail ? 480 : null,
  errorBuilder: (_, _, _) => const Text('Could not display this photo.'),
);

class VoicePlayback extends StatefulWidget {
  const VoicePlayback({super.key, required this.bytes});
  final typed.Uint8List bytes;

  @override
  State<VoicePlayback> createState() => _VoicePlaybackState();
}

class _VoicePlaybackState extends State<VoicePlayback> {
  static int _nextOwner = 0;
  final int _owner = ++_nextOwner;
  bool _playing = false;

  Future<void> _stop() async {
    try {
      await chatMediaChannel.invokeMethod<void>('stopPlayback', {'owner': _owner});
    } on PlatformException {
      // The activity may be shutting down.
    } on MissingPluginException {
      // No player exists on this platform.
    }
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _stop();
      return;
    }
    setState(() => _playing = true);
    try {
      await chatMediaChannel.invokeMethod<void>('play', {
        'owner': _owner,
        'bytes': widget.bytes,
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not play this voice message.')),
        );
      }
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  @override
  void dispose() {
    if (_playing) unawaited(_stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _toggle,
    icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
    label: Text(_playing ? 'Stop playback' : 'Play voice message'),
  );
}

class VoiceMessageDialog extends StatefulWidget {
  const VoiceMessageDialog({super.key});

  @override
  State<VoiceMessageDialog> createState() => _VoiceMessageDialogState();
}

class _VoiceMessageDialogState extends State<VoiceMessageDialog> {
  final _transcript = TextEditingController();
  Timer? _timer;
  typed.Uint8List? _bytes;
  bool _busy = false;
  bool _recording = false;
  bool _transcribing = false;
  String? _error;

  Future<void> _record() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await chatMediaChannel.invokeMethod<void>('startRecording');
      if (!mounted) return;
      setState(() => _recording = true);
      _timer = Timer(const Duration(seconds: 20), () => unawaited(_stop()));
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on MissingPluginException {
      if (mounted) setState(() => _error = 'Recording is unavailable.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    if (!_recording || _busy) return;
    _timer?.cancel();
    setState(() {
      _busy = true;
      _recording = false;
    });
    try {
      final bytes = await chatMediaChannel.invokeMethod<typed.Uint8List>(
        'stopRecording',
      );
      if (!mounted || bytes == null) return;
      ChatAttachment(AttachmentKind.voice, bytes);
      setState(() => _bytes = bytes);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException {
      if (mounted) setState(() => _error = 'Could not prepare this recording.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _transcribe() async {
    setState(() {
      _transcribing = true;
      _error = null;
    });
    try {
      final transcript = await chatMediaChannel.invokeMethod<String>('transcribe', {
        'bytes': _bytes,
      });
      if (!mounted) return;
      if (transcript == null || transcript.trim().isEmpty) {
        setState(() {
          _error = 'On-device English transcription is unavailable for this recording. '
              'You can type a transcript or send the audio on its own.';
        });
      } else {
        _transcript.text = transcript;
      }
    } on PlatformException {
      if (mounted) setState(() => _error = 'Could not transcribe this recording.');
    } on MissingPluginException {
      if (mounted) setState(() => _error = 'Transcription is unavailable.');
    } finally {
      if (mounted) setState(() => _transcribing = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_busy || _recording || _transcribing) {
      unawaited(_cancelVoiceWork());
    }
    _transcript.dispose();
    super.dispose();
  }

  Future<void> _cancelVoiceWork() async {
    try {
      await chatMediaChannel.invokeMethod<void>('cancelVoiceWork');
    } on PlatformException {
      // The activity may already have stopped.
    } on MissingPluginException {
      // No microphone operation was started on this platform.
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return AlertDialog(
      title: Text(bytes == null ? 'Record a voice message' : 'Preview voice message'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bytes == null)
            Text(_recording ? 'Recording…' : 'Record up to 20 seconds.'),
          if (_busy || _transcribing)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            ),
          if (bytes != null) ...[
            VoicePlayback(bytes: bytes),
            TextButton.icon(
              onPressed: _transcribing ? null : _transcribe,
              icon: const Icon(Icons.subtitles_outlined),
              label: Text(
                _transcribing ? 'Transcribing…' : 'Transcribe in English',
              ),
            ),
            TextField(
              controller: _transcript,
              enabled: !_transcribing,
              maxLines: 3,
              maxLength: ChatAttachment.maxTranscriptLength,
              inputFormatters: const [_TranscriptLengthFormatter()],
              decoration: const InputDecoration(labelText: 'Transcript (optional)'),
            ),
          ],
          if (_error case final error?)
            Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (bytes == null)
          FilledButton(
            onPressed: _busy ? null : _recording ? _stop : _record,
            child: Text(_recording ? 'Stop recording' : 'Record'),
          )
        else
          FilledButton(
            onPressed: _transcribing
                ? null
                : () => Navigator.pop(
                    context,
                    ChatAttachment(
                      AttachmentKind.voice,
                      bytes,
                      transcript: _transcript.text.trim(),
                    ),
                  ),
            child: const Text('Send'),
          ),
      ],
    );
  }
}

class _TranscriptLengthFormatter extends TextInputFormatter {
  const _TranscriptLengthFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.text.length <= ChatAttachment.maxTranscriptLength
      ? newValue
      : oldValue;
}

Future<bool> confirmChatPhoto(BuildContext context, ChatAttachment attachment) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Preview photo'),
        content: _photo(attachment.bytes, thumbnail: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send'),
          ),
        ],
      ),
    ) ??
    false;
