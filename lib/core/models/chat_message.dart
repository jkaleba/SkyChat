import 'chat_attachment.dart';

/// A host-accepted message. IDs and timestamps are scoped to a chat session.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.groupId,
    required this.senderId,
    required this.text,
    required this.sentAt,
    this.senderName = '',
    this.senderContactId,
    this.sequence = 0,
    this.attachment,
  });

  final String id;
  final String groupId;
  final String senderId;
  final String text;
  final DateTime sentAt;
  final String senderName;
  final String? senderContactId;
  final ChatAttachment? attachment;

  /// Host ordering cursor; zero for local notices and unsent messages.
  final int sequence;
}

void trimChatHistory(List<ChatMessage> messages, int maxCount) {
  var bytes = 0;
  var keep = 0;
  for (final message in messages.reversed) {
    bytes += message.attachment?.bytes.length ?? 0;
    if (bytes > ChatAttachment.retainedMediaBytes || keep == maxCount) break;
    keep++;
  }
  messages.removeRange(0, messages.length - keep);
}
