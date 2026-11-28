import 'package:billing_baba/core/config/app_config.dart';
import 'package:billing_baba/core/config/public_website_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig invite links', () {
    test('localhost website env resolves to public URL in invite path', () {
      expect(
        AppConfig.inviteLinkForWebsite('http://localhost:5173', 'tok123'),
        '${PublicWebsiteUrl.defaultUrl}/invite/tok123',
      );
    });

    test('trailing slash on website URL is handled', () {
      expect(
        AppConfig.inviteLinkForWebsite('https://billingbaba.com/', 'abc'),
        'https://billingbaba.com/invite/abc',
      );
    });
  });
}
