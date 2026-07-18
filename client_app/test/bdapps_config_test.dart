import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_app/config/bdapps_config.dart';

void main() {
  group('BdAppsConfig.isConfigured', () {
    test('accepts the production backend URL', () {
      final cfg = BdAppsConfig.forTesting('https://api.skillproof.top/');
      expect(cfg.isConfigured, isTrue);
      expect(cfg.baseUrl, 'https://api.skillproof.top/');
    });

    test('accepts production URL without trailing slash', () {
      final cfg = BdAppsConfig.forTesting('https://api.skillproof.top');
      expect(cfg.baseUrl, 'https://api.skillproof.top/');
      expect(cfg.isConfigured, isTrue);
    });

    test('rejects empty URL', () {
      final cfg = BdAppsConfig.forTesting('');
      expect(cfg.isConfigured, isFalse);
    });

    test('rejects placeholder hosts', () {
      const placeholders = [
        'https://YOUR-DOMAIN.com/quizapi/',
        'https://api.yourdomain.com/',
        'https://yourdomain.com/',
        'https://YOUR/',
      ];
      for (final p in placeholders) {
        final cfg = BdAppsConfig.forTesting(p);
        expect(cfg.isConfigured, isFalse, reason: 'placeholder rejected: $p');
      }
    });

    test('rejects non-https schemes', () {
      final cfg = BdAppsConfig.forTesting('http://api.skillproof.top/');
      expect(cfg.isConfigured, isFalse);
    });
  });
}
