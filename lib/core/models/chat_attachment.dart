import 'dart:convert';
import 'dart:typed_data';

enum AttachmentKind {
  image('Photo'),
  voice('Voice message');

  const AttachmentKind(this.label);
  final String label;
}

class ChatAttachment {
  ChatAttachment(this.kind, Uint8List bytes, {this.transcript = ''})
    : bytes = Uint8List.fromList(bytes).asUnmodifiableView() {
    if (bytes.length > maxBytes ||
        transcript.length > maxTranscriptLength ||
        (kind == AttachmentKind.image && transcript.isNotEmpty) ||
        !_validBytes()) {
      throw const FormatException('Invalid chat attachment');
    }
  }

  static const maxBytes = 640044; // 20 seconds of 16 kHz mono PCM plus WAV header.
  static const maxTranscriptLength = 2000;
  static const retainedMediaBytes = 8 * 1024 * 1024;
  static const _maxEncodedLength = ((maxBytes + 2) ~/ 3) * 4;

  final AttachmentKind kind;
  final Uint8List bytes;
  final String transcript;
  late final String _encoded = base64Encode(bytes);
  int get encodedLength => ((bytes.length + 2) ~/ 3) * 4;

  bool _validBytes() {
    if (kind == AttachmentKind.image) return _validPhoto();
    if (bytes.length < 46 || bytes.length.isOdd) return false;
    final wav = ByteData.sublistView(bytes);
    return wav.getUint32(0) == 0x52494646 && // RIFF
        wav.getUint32(4, Endian.little) == bytes.length - 8 &&
        wav.getUint32(8) == 0x57415645 && // WAVE
        wav.getUint32(12) == 0x666d7420 && // fmt
        wav.getUint32(16, Endian.little) == 16 &&
        wav.getUint16(20, Endian.little) == 1 &&
        wav.getUint16(22, Endian.little) == 1 &&
        wav.getUint32(24, Endian.little) == 16000 &&
        wav.getUint32(28, Endian.little) == 32000 &&
        wav.getUint16(32, Endian.little) == 2 &&
        wav.getUint16(34, Endian.little) == 16 &&
        wav.getUint32(36) == 0x64617461 && // data
        wav.getUint32(40, Endian.little) == bytes.length - 44;
  }

  bool _validPhoto() {
    if (bytes.length < 4 ||
        bytes[0] != 0xff ||
        bytes[1] != 0xd8 ||
        bytes[bytes.length - 2] != 0xff ||
        bytes.last != 0xd9) {
      return false;
    }
    // Read the JPEG frame size before giving the image to the decoder.
    final jpeg = ByteData.sublistView(bytes);
    var offset = 2;
    while (offset + 4 <= bytes.length && bytes[offset] == 0xff) {
      while (offset < bytes.length && bytes[offset] == 0xff) {
        offset++;
      }
      if (offset + 3 > bytes.length) return false;
      final marker = bytes[offset++];
      final length = jpeg.getUint16(offset);
      if (length < 2 || offset + length > bytes.length) return false;
      if (marker == 0xc0 || marker == 0xc1 || marker == 0xc2) {
        if (length < 8) return false;
        final height = jpeg.getUint16(offset + 3);
        final width = jpeg.getUint16(offset + 5);
        return width > 0 && width <= 1280 && height > 0 && height <= 1280;
      }
      if (marker == 0xda || marker == 0xd9) return false;
      offset += length;
    }
    return false;
  }

  bool hasSameContent(ChatAttachment other) =>
      kind == other.kind &&
      transcript == other.transcript &&
      _encoded == other._encoded;

  Map<String, String> toJson() => {
    'kind': kind.name,
    'data': _encoded,
    if (transcript.isNotEmpty) 'transcript': transcript,
  };

  static ChatAttachment? fromJson(Object? value) {
    if (value == null) return null;
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid chat attachment');
    }
    final kind = AttachmentKind.values
        .where((kind) => kind.name == value['kind'])
        .firstOrNull;
    final data = value['data'];
    final transcript = value['transcript'] ?? '';
    if (kind == null ||
        data is! String ||
        data.length > _maxEncodedLength ||
        transcript is! String) {
      throw const FormatException('Invalid chat attachment');
    }
    return ChatAttachment(kind, base64Decode(data), transcript: transcript);
  }
}
