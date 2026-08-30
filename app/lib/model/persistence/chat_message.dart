import 'dart:convert';

/// The direction of a chat message.
enum ChatDirection {
  /// The message was sent by this device to another device.
  sent,

  /// The message was received from another device.
  received,
}

/// The kind of a chat message.
enum ChatMessageKind {
  /// A plain text message.
  text,

  /// A file transfer.
  file,

  /// An image transfer.
  image,
}

/// A single message inside a chat (per-device conversation).
///
/// This model is intentionally independent from [CrossFile] and the transfer
/// session models so the chat history stays stable across app restarts.
/// Serialization is done manually to avoid the code generation step.
class ChatMessage {
  final String id;

  /// The chat this message belongs to.
  /// Identified by the device fingerprint.
  final String chatId;

  final ChatDirection direction;
  final ChatMessageKind kind;

  /// Text content. Only used when [kind] is [ChatMessageKind.text].
  final String? text;

  /// File name. Used when [kind] is [ChatMessageKind.file] or [image].
  final String? fileName;

  /// The MIME-ish type of the file (from [FileType.name]).
  final String? fileType;

  final int fileSize;

  /// Local path of the file (for received files, or the source of sent files).
  final String? path;

  /// Epoch milliseconds of when the message was created.
  final int timestamp;

  /// Delivery status: `sending`, `sent`, `failed`.
  final String status;

  /// The transfer session id this message belongs to, if any.
  /// Used to link a message to a running transfer so the status can be
  /// updated when the transfer finishes.
  final String? sessionId;

  const ChatMessage({
    required this.id,
    required this.chatId,
    required this.direction,
    required this.kind,
    required this.text,
    required this.fileName,
    required this.fileType,
    required this.fileSize,
    required this.path,
    required this.timestamp,
    required this.status,
    required this.sessionId,
  });

  ChatMessage copyWith({
    String? id,
    String? chatId,
    ChatDirection? direction,
    ChatMessageKind? kind,
    String? text,
    String? fileName,
    String? fileType,
    int? fileSize,
    String? path,
    int? timestamp,
    String? status,
    String? sessionId,
    bool clearText = false,
    bool clearFileName = false,
    bool clearFileType = false,
    bool clearPath = false,
    bool clearSessionId = false,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      direction: direction ?? this.direction,
      kind: kind ?? this.kind,
      text: clearText ? null : (text ?? this.text),
      fileName: clearFileName ? null : (fileName ?? this.fileName),
      fileType: clearFileType ? null : (fileType ?? this.fileType),
      fileSize: fileSize ?? this.fileSize,
      path: clearPath ? null : (path ?? this.path),
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      sessionId: clearSessionId ? null : (sessionId ?? this.sessionId),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'chatId': chatId,
      'direction': direction.name,
      'kind': kind.name,
      'text': text,
      'fileName': fileName,
      'fileType': fileType,
      'fileSize': fileSize,
      'path': path,
      'timestamp': timestamp,
      'status': status,
      'sessionId': sessionId,
    };
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String,
      chatId: json['chatId'] as String,
      direction: ChatDirection.values.firstWhere((e) => e.name == json['direction'], orElse: () => ChatDirection.received),
      kind: ChatMessageKind.values.firstWhere((e) => e.name == json['kind'], orElse: () => ChatMessageKind.file),
      text: json['text'] as String?,
      fileName: json['fileName'] as String?,
      fileType: json['fileType'] as String?,
      fileSize: (json['fileSize'] as num?)?.toInt() ?? 0,
      path: json['path'] as String?,
      timestamp: (json['timestamp'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'sent',
      sessionId: json['sessionId'] as String?,
    );
  }

  String toJsonString() => jsonEncode(toJson());

  factory ChatMessage.fromJsonString(String raw) => ChatMessage.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
