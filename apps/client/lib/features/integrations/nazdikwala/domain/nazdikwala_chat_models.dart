import 'dart:typed_data';

String _text(Object? value) => value?.toString().trim() ?? '';

/// Chat days and times follow India, as the Nazdik Wala apps do.
const _indiaOffset = Duration(hours: 5, minutes: 30);

DateTime nazdikwalaChatTime(DateTime instant) =>
    instant.toUtc().add(_indiaOffset);

/// "4:05 pm", matching the labels Nazdik Wala sends.
String nazdikwalaChatTimeLabel(DateTime instant) {
  final at = nazdikwalaChatTime(instant);
  final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final minute = at.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${at.hour < 12 ? 'am' : 'pm'}';
}

/// "Today", "Yesterday" or "5 March".
String nazdikwalaChatDayLabel(DateTime instant, {DateTime? now}) {
  final at = nazdikwalaChatTime(instant);
  final today = nazdikwalaChatTime(now ?? DateTime.now());
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${at.day} ${months[at.month - 1]}';
}

bool isSameNazdikwalaChatDay(DateTime a, DateTime b) {
  final x = nazdikwalaChatTime(a);
  final y = nazdikwalaChatTime(b);
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// The customer on the other side of a chat.
class NazdikwalaChatCustomer {
  const NazdikwalaChatCustomer({
    required this.name,
    required this.initials,
    this.imageUrl = '',
    this.orderNumber = '',
    this.isOnline = false,
  });

  factory NazdikwalaChatCustomer.fromJson(Map<String, dynamic> json) {
    final name = _text(json['customerName']);
    final initials = _text(json['customerInitials']);
    return NazdikwalaChatCustomer(
      name: name.isEmpty ? 'Customer' : name,
      initials: initials.isEmpty ? 'C' : initials,
      imageUrl: _text(json['customerImageUrl']),
      orderNumber: _text(json['orderNumber']),
      isOnline: json['peerIsOnline'] == true,
    );
  }

  final String name;
  final String initials;
  final String imageUrl;
  final String orderNumber;
  final bool isOnline;
}

class NazdikwalaConversation {
  const NazdikwalaConversation({
    required this.id,
    required this.customer,
    this.lastMessagePreview = '',
    this.timeLabel = '',
    this.unreadCount = 0,
  });

  factory NazdikwalaConversation.fromJson(Map<String, dynamic> json) {
    return NazdikwalaConversation(
      id: json['id'] as String,
      customer: NazdikwalaChatCustomer.fromJson(json),
      lastMessagePreview: _text(json['lastMessagePreview']),
      timeLabel: _text(json['timeLabel']),
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final NazdikwalaChatCustomer customer;
  final String lastMessagePreview;
  final String timeLabel;
  final int unreadCount;

  NazdikwalaConversation copyWith({
    int? unreadCount,
    String? lastMessagePreview,
  }) {
    return NazdikwalaConversation(
      id: id,
      customer: customer,
      lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
      timeLabel: timeLabel,
      unreadCount: unreadCount ?? this.unreadCount,
    );
  }
}

class NazdikwalaChatMessage {
  const NazdikwalaChatMessage({
    required this.id,
    required this.isFromShop,
    required this.body,
    required this.createdAt,
    required this.timeLabel,
    this.isRead = false,
    this.imageAssetId,
    this.pendingImage,
  });

  factory NazdikwalaChatMessage.fromJson(Map<String, dynamic> json) {
    final createdAt =
        DateTime.tryParse(_text(json['createdAt'])) ?? DateTime.now();
    final label = _text(json['timeLabel']);
    final asset = _text(json['mediaAssetId']);
    return NazdikwalaChatMessage(
      id: json['id'] as String,
      isFromShop: json['senderRole'] == 'VENDOR',
      body: json['body']?.toString() ?? '',
      createdAt: createdAt,
      timeLabel: label.isEmpty ? nazdikwalaChatTimeLabel(createdAt) : label,
      isRead: json['isRead'] == true,
      imageAssetId: asset.isEmpty ? null : asset,
    );
  }

  final String id;
  final bool isFromShop;
  final String body;
  final DateTime createdAt;
  final String timeLabel;

  /// For the shop's own messages: the customer has seen it.
  final bool isRead;
  final String? imageAssetId;

  /// An image still being sent.
  final Uint8List? pendingImage;
}

/// An entry of the shop's Nazdik Wala notification inbox.
class NazdikwalaVendorNotification {
  const NazdikwalaVendorNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.data = const {},
  });

  factory NazdikwalaVendorNotification.fromJson(Map<String, dynamic> json) {
    final data = json['data'];
    return NazdikwalaVendorNotification(
      id: json['id'] as String,
      title: _text(json['title']),
      body: _text(json['body']),
      createdAt:
          DateTime.tryParse(_text(json['created_at']))?.toLocal() ??
          DateTime.now(),
      data: data is Map ? Map<String, dynamic>.from(data) : const {},
    );
  }

  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  final Map<String, dynamic> data;

  /// New order requests are already announced from the synced order itself.
  bool get isNewOrderRequest => data['type'] == 'new_order';

  String? get conversationId => data['type'] == 'vendor_message'
      ? _nonEmpty(data['conversationId'])
      : null;

  String? get orderId => _nonEmpty(data['orderId']);

  static String? _nonEmpty(Object? value) {
    final text = _text(value);
    return text.isEmpty ? null : text;
  }
}
