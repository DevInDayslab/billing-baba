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
    this.lastEventAt,
    this.lastError,
    this.linkHealth,
  });

  factory NazdikwalaIntegrationStatus.fromJson(Map<String, dynamic> json) {
    return NazdikwalaIntegrationStatus(
      connected: json['connected'] as bool? ?? false,
      status: (json['status'] as String? ?? 'PENDING').toUpperCase(),
      integrationId: json['integration_id'] as String?,
      nazdikwalaVendorId: json['nazdikwala_vendor_id'] as String?,
      lastEventAt: json['last_event_at'] != null
          ? DateTime.tryParse(json['last_event_at'] as String)
          : null,
      lastError: json['last_error'] as String?,
      linkHealth: json['link_health'] as String?,
    );
  }

  final bool connected;
  final String status;
  final String? integrationId;
  final String? nazdikwalaVendorId;
  final DateTime? lastEventAt;
  final String? lastError;
  final String? linkHealth;
}
