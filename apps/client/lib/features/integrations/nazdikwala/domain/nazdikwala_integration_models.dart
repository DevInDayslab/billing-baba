class NazdikwalaLinkChallenge {
  const NazdikwalaLinkChallenge({
    required this.linkChallengeId,
    required this.challengeCode,
    required this.expiresAt,
    required this.qrPayload,
    this.integrationId,
  });

  factory NazdikwalaLinkChallenge.fromJson(Map<String, dynamic> json) {
    return NazdikwalaLinkChallenge(
      linkChallengeId: json['link_challenge_id'] as String,
      challengeCode: json['challenge_code'] as String,
      expiresAt: DateTime.parse(json['expires_at'] as String),
      qrPayload: json['qr_payload'] as String,
      integrationId: json['integration_id'] as String?,
    );
  }

  final String linkChallengeId;
  final String challengeCode;
  final DateTime expiresAt;
  final String qrPayload;
  final String? integrationId;
}

class NazdikwalaIntegrationStatus {
  const NazdikwalaIntegrationStatus({
    required this.connected,
    required this.status,
    this.integrationId,
    this.nazdikwalaVendorId,
    this.nazdikwalaShopId,
    this.nazdikwalaVendorName,
    this.nazdikwalaVendorCity,
    this.nazdikwalaVendorState,
    this.nazdikwalaVendorImageUrl,
    this.nazdikwalaVendorVerified = false,
    this.nazdikwalaBusinessType,
    this.connectedAt,
    this.lastEventAt,
    this.lastError,
    this.linkHealth,
    this.syncStatusMessage,
    this.orderPopupsEnabled = false,
  });

  factory NazdikwalaIntegrationStatus.fromJson(Map<String, dynamic> json) {
    return NazdikwalaIntegrationStatus(
      connected: json['connected'] as bool? ?? false,
      status: (json['status'] as String? ?? 'PENDING').toUpperCase(),
      integrationId: json['integration_id'] as String?,
      nazdikwalaVendorId: json['nazdikwala_vendor_id'] as String?,
      nazdikwalaShopId:
          json['nazdikwala_shop_id'] as String? ??
          json['nazdikwala_vendor_id'] as String?,
      nazdikwalaVendorName: json['nazdikwala_vendor_name'] as String?,
      nazdikwalaVendorCity: json['nazdikwala_vendor_city'] as String?,
      nazdikwalaVendorState: json['nazdikwala_vendor_state'] as String?,
      nazdikwalaVendorImageUrl: json['nazdikwala_vendor_image_url'] as String?,
      nazdikwalaVendorVerified: json['nazdikwala_vendor_verified'] == true,
      nazdikwalaBusinessType: json['nazdikwala_business_type'] as String?,
      connectedAt: json['connected_at'] != null
          ? DateTime.tryParse(json['connected_at'] as String)
          : null,
      lastEventAt: json['last_event_at'] != null
          ? DateTime.tryParse(json['last_event_at'] as String)
          : null,
      lastError: json['last_error'] as String?,
      linkHealth: json['link_health'] as String?,
      syncStatusMessage: json['sync_status_message'] as String?,
      orderPopupsEnabled: json['order_popups_enabled'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'connected': connected,
      'status': status,
      'integration_id': integrationId,
      'nazdikwala_vendor_id': nazdikwalaVendorId,
      'nazdikwala_shop_id': nazdikwalaShopId,
      'nazdikwala_vendor_name': nazdikwalaVendorName,
      'nazdikwala_vendor_city': nazdikwalaVendorCity,
      'nazdikwala_vendor_state': nazdikwalaVendorState,
      'nazdikwala_vendor_image_url': nazdikwalaVendorImageUrl,
      'nazdikwala_vendor_verified': nazdikwalaVendorVerified,
      'nazdikwala_business_type': nazdikwalaBusinessType,
      'connected_at': connectedAt?.toIso8601String(),
      'last_event_at': lastEventAt?.toIso8601String(),
      'last_error': lastError,
      'link_health': linkHealth,
      'sync_status_message': syncStatusMessage,
      'order_popups_enabled': orderPopupsEnabled,
    };
  }

  final bool connected;
  final String status;
  final String? integrationId;
  final String? nazdikwalaVendorId;
  final String? nazdikwalaShopId;
  final String? nazdikwalaVendorName;
  final String? nazdikwalaVendorCity;
  final String? nazdikwalaVendorState;
  final String? nazdikwalaVendorImageUrl;
  final bool nazdikwalaVendorVerified;
  final String? nazdikwalaBusinessType;
  final DateTime? connectedAt;
  final DateTime? lastEventAt;
  final String? lastError;
  final String? linkHealth;
  final String? syncStatusMessage;
  final bool orderPopupsEnabled;

  NazdikwalaIntegrationStatus copyWith({
    bool? connected,
    String? status,
    String? integrationId,
    String? nazdikwalaVendorId,
    String? nazdikwalaShopId,
    String? nazdikwalaVendorName,
    String? nazdikwalaVendorCity,
    String? nazdikwalaVendorState,
    String? nazdikwalaVendorImageUrl,
    bool? nazdikwalaVendorVerified,
    String? nazdikwalaBusinessType,
    DateTime? connectedAt,
    DateTime? lastEventAt,
    String? lastError,
    String? linkHealth,
    String? syncStatusMessage,
    bool? orderPopupsEnabled,
  }) {
    return NazdikwalaIntegrationStatus(
      connected: connected ?? this.connected,
      status: status ?? this.status,
      integrationId: integrationId ?? this.integrationId,
      nazdikwalaVendorId: nazdikwalaVendorId ?? this.nazdikwalaVendorId,
      nazdikwalaShopId: nazdikwalaShopId ?? this.nazdikwalaShopId,
      nazdikwalaVendorName: nazdikwalaVendorName ?? this.nazdikwalaVendorName,
      nazdikwalaVendorCity: nazdikwalaVendorCity ?? this.nazdikwalaVendorCity,
      nazdikwalaVendorState:
          nazdikwalaVendorState ?? this.nazdikwalaVendorState,
      nazdikwalaVendorImageUrl:
          nazdikwalaVendorImageUrl ?? this.nazdikwalaVendorImageUrl,
      nazdikwalaVendorVerified:
          nazdikwalaVendorVerified ?? this.nazdikwalaVendorVerified,
      nazdikwalaBusinessType:
          nazdikwalaBusinessType ?? this.nazdikwalaBusinessType,
      connectedAt: connectedAt ?? this.connectedAt,
      lastEventAt: lastEventAt ?? this.lastEventAt,
      lastError: lastError ?? this.lastError,
      linkHealth: linkHealth ?? this.linkHealth,
      syncStatusMessage: syncStatusMessage ?? this.syncStatusMessage,
      orderPopupsEnabled: orderPopupsEnabled ?? this.orderPopupsEnabled,
    );
  }

  static final _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  bool get _shopIdIsPublicCode {
    final id = nazdikwalaShopId?.trim();
    if (id == null || id.isEmpty) return false;
    return !_uuidPattern.hasMatch(id);
  }

  /// Human-facing shop code (e.g. NW-VN-9730), never the internal vendor UUID.
  String? get friendlyShopId =>
      _shopIdIsPublicCode ? nazdikwalaShopId!.trim() : null;

  String? get displayStoreName {
    final name = nazdikwalaVendorName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return null;
  }

  String? get displayLocation {
    final parts = <String>[
      if (nazdikwalaVendorCity != null &&
          nazdikwalaVendorCity!.trim().isNotEmpty)
        nazdikwalaVendorCity!.trim(),
      if (nazdikwalaVendorState != null &&
          nazdikwalaVendorState!.trim().isNotEmpty)
        nazdikwalaVendorState!.trim(),
    ];
    if (parts.isEmpty) return null;
    return '${parts.join(', ')}, India';
  }

  String? get resolvedVendorImageUrl {
    final url = nazdikwalaVendorImageUrl?.trim();
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    // ponytail: legacy cache rows may store /v1/media/… only; resync refreshes absolute URLs.
    return null;
  }

  String get displaySyncStatus {
    final message = syncStatusMessage?.trim();
    if (message != null && message.isNotEmpty) {
      if (message.toLowerCase() == 'linked') return 'In sync';
      return message;
    }
    return switch (linkHealth) {
      'ok' => 'In sync',
      'degraded' => 'Needs attention',
      'error' => 'Out of sync',
      _ => 'Unknown',
    };
  }
}
