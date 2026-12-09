import 'dart:convert';

import 'package:billing_baba/features/parties/application/google_contacts_oauth.dart';
import 'package:billing_baba/features/parties/models/contact_import_row.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Fetches Google contacts after OAuth and maps them for party import.
class GoogleContactsImportService {
  static const _connectionsUrl =
      'https://people.googleapis.com/v1/people/me/connections';
  static const _personFields = 'names,phoneNumbers,emailAddresses,addresses';

  Future<List<ContactImportRow>> fetchContactsAfterSignIn({
    GoogleSignInCancelToken? cancelToken,
  }) async {
    final accessToken = await GoogleContactsOAuth.signInAndGetAccessToken(
      cancelToken: cancelToken,
    );
    return fetchConnections(accessToken);
  }

  Future<List<ContactImportRow>> fetchConnections(String accessToken) async {
    final rows = <ContactImportRow>[];
    String? pageToken;

    do {
      final uri = Uri.parse(_connectionsUrl).replace(
        queryParameters: {
          'personFields': _personFields,
          'pageSize': '1000',
          if (pageToken != null) 'pageToken': pageToken,
        },
      );

      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw GoogleContactsImportException(
          'Google denied access to contacts. Enable People API and grant '
          'contacts permission on the OAuth consent screen.',
        );
      }
      if (response.statusCode != 200) {
        throw GoogleContactsImportException(
          'Could not load Google contacts (${response.statusCode}).',
        );
      }

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final connections = body['connections'];
      if (connections is List) {
        for (final entry in connections) {
          if (entry is! Map<String, dynamic>) continue;
          final mapped = _mapPerson(entry);
          if (mapped != null) rows.add(mapped);
        }
      }

      pageToken = body['nextPageToken'] as String?;
    } while (pageToken != null && pageToken.isNotEmpty);

    rows.sort(
      (a, b) => a.displayName.toLowerCase().compareTo(
        b.displayName.toLowerCase(),
      ),
    );
    return rows;
  }

  ContactImportRow? _mapPerson(Map<String, dynamic> person) {
    final displayName = _displayName(person);
    final phones = _normalizePhones(_phoneNumbers(person));
    final primaryPhone = phones.isNotEmpty ? phones.first : '';
    final email = _primaryEmail(person);
    final address = _primaryAddress(person);

    if (displayName.isEmpty && phones.isEmpty) return null;

    return ContactImportRow(
      displayName: displayName.isNotEmpty ? displayName : primaryPhone,
      primaryPhone: primaryPhone,
      phones: phones,
      email: email,
      address: address,
    );
  }

  String _displayName(Map<String, dynamic> person) {
    final names = person['names'];
    if (names is! List || names.isEmpty) return '';

    for (final entry in names) {
      if (entry is! Map<String, dynamic>) continue;
      final display = (entry['displayName'] as String?)?.trim();
      if (display != null && display.isNotEmpty) return display;
    }

    final first = names.first;
    if (first is Map<String, dynamic>) {
      final given = (first['givenName'] as String?)?.trim() ?? '';
      final family = (first['familyName'] as String?)?.trim() ?? '';
      return '$given $family'.trim();
    }
    return '';
  }

  Iterable<String> _phoneNumbers(Map<String, dynamic> person) {
    final phones = person['phoneNumbers'];
    if (phones is! List) return const [];
    return phones.map((entry) {
      if (entry is Map<String, dynamic>) {
        return (entry['value'] as String?) ?? '';
      }
      return '';
    });
  }

  List<String> _normalizePhones(Iterable<String> rawPhones) {
    final seen = <String>{};
    final normalized = <String>[];
    for (final raw in rawPhones) {
      final digits = PartyModel.normalizePhone(raw);
      if (digits.length != 10 || seen.contains(digits)) continue;
      seen.add(digits);
      normalized.add(digits);
    }
    return normalized;
  }

  String? _primaryEmail(Map<String, dynamic> person) {
    final emails = person['emailAddresses'];
    if (emails is! List) return null;
    for (final entry in emails) {
      if (entry is! Map<String, dynamic>) continue;
      final value = (entry['value'] as String?)?.trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  String? _primaryAddress(Map<String, dynamic> person) {
    final addresses = person['addresses'];
    if (addresses is! List || addresses.isEmpty) return null;

    for (final entry in addresses) {
      if (entry is! Map<String, dynamic>) continue;
      final formatted = (entry['formattedValue'] as String?)?.trim();
      if (formatted != null && formatted.isNotEmpty) return formatted;

      final parts = <String>[
        if ((entry['streetAddress'] as String?)?.trim().isNotEmpty ?? false)
          (entry['streetAddress'] as String).trim(),
        if ((entry['city'] as String?)?.trim().isNotEmpty ?? false)
          (entry['city'] as String).trim(),
        if ((entry['region'] as String?)?.trim().isNotEmpty ?? false)
          (entry['region'] as String).trim(),
        if ((entry['postalCode'] as String?)?.trim().isNotEmpty ?? false)
          (entry['postalCode'] as String).trim(),
      ];
      if (parts.isNotEmpty) return parts.join(', ');
    }
    return null;
  }
}

final googleContactsImportServiceProvider =
    Provider<GoogleContactsImportService>(
      (ref) => GoogleContactsImportService(),
    );
