import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xconnect/l10n/app_localizations.dart';
import 'package:xconnect/services/subscription_guidance.dart';

void main() {
  test('SubscriptionGuidance exposes canonical panel URI', () {
    expect(
      SubscriptionGuidance.panelUri.toString(),
      'https://xconnect.svc.plus/panel',
    );
    expect(
      SubscriptionGuidance.panelUrl,
      'https://xconnect.svc.plus/panel',
    );
  });

  test(
      'SubscriptionGuidance fails closed on all 5 platforms by default and enables Apple IAP on iOS/macOS',
      () {
    const appleIapEnabled = bool.fromEnvironment(
      'XCONNECT_APPLE_IAP_ENABLED',
      defaultValue: true,
    );
    const externalBillingAllowed = bool.fromEnvironment(
      'XCONNECT_EXTERNAL_BILLING_ALLOWED',
    );
    if (Platform.isIOS) {
      expect(SubscriptionGuidance.allowsExternalPanelLink, isFalse);
      expect(SubscriptionGuidance.usesAppleIap, isTrue);
    } else if (Platform.isMacOS) {
      expect(SubscriptionGuidance.usesAppleIap, appleIapEnabled);
      expect(
        SubscriptionGuidance.allowsExternalPanelLink,
        !appleIapEnabled && externalBillingAllowed,
      );
    } else {
      expect(
        SubscriptionGuidance.allowsExternalPanelLink,
        externalBillingAllowed,
      );
    }

    for (final platform in const [
      (ios: true, macos: false, android: false, windows: false),
      (ios: false, macos: true, android: false, windows: false),
      (ios: false, macos: false, android: true, windows: false),
      (ios: false, macos: false, android: false, windows: true),
      (ios: false, macos: false, android: false, windows: false),
    ]) {
      expect(
        SubscriptionGuidance.allowsExternalPanelLinkFor(
          isIOS: platform.ios,
          isMacOS: platform.macos,
          isAndroid: platform.android,
          isWindows: platform.windows,
        ),
        isFalse,
      );
    }

    expect(
      SubscriptionGuidance.allowsExternalPanelLinkFor(
        isIOS: true,
        isMacOS: false,
        isAndroid: false,
        isWindows: false,
        externalBillingAllowed: true,
      ),
      isFalse,
    );
    expect(
      SubscriptionGuidance.allowsExternalPanelLinkFor(
        isIOS: false,
        isMacOS: true,
        isAndroid: false,
        isWindows: false,
        appleIapEnabled: true,
        externalBillingAllowed: true,
      ),
      isFalse,
    );
    expect(
      SubscriptionGuidance.allowsExternalPanelLinkFor(
        isIOS: false,
        isMacOS: true,
        isAndroid: false,
        isWindows: false,
        appleIapEnabled: false,
        externalBillingAllowed: true,
      ),
      isTrue,
    );
    expect(
      SubscriptionGuidance.allowsExternalPanelLinkFor(
        isIOS: false,
        isMacOS: false,
        isAndroid: true,
        isWindows: false,
        googlePlayBillingEnabled: false,
        externalBillingAllowed: true,
      ),
      isTrue,
    );
    expect(
      SubscriptionGuidance.allowsExternalPanelLinkFor(
        isIOS: false,
        isMacOS: false,
        isAndroid: false,
        isWindows: true,
        msStoreIapEnabled: false,
        externalBillingAllowed: true,
      ),
      isTrue,
    );
    expect(
      SubscriptionGuidance.allowsExternalPanelLinkFor(
        isIOS: false,
        isMacOS: false,
        isAndroid: false,
        isWindows: false,
        externalBillingAllowed: true,
      ),
      isTrue,
    );
  });

  test('non-external-link l10n fallbacks omit web subscription URL', () {
    const keys = [
      'accountUnavailableInfoDesc',
      'syncUnavailableBrowserHint',
      'renewBrowser',
    ];
    for (final locale in const [Locale('en'), Locale('zh')]) {
      final l10n = AppLocalizations(locale);
      for (final key in keys) {
        final value = l10n.get(key);
        expect(value, isNotEmpty, reason: '${locale.languageCode}.$key');
        expect(
          value,
          isNot(contains('/panel/subscription')),
          reason:
              '${locale.languageCode}.$key must not contain /panel/subscription',
        );
        expect(
          value,
          isNot(contains('xconnect.svc.plus/panel')),
          reason: '${locale.languageCode}.$key must not contain web panel URL',
        );
        expect(
          value,
          isNot(contains('Apple')),
          reason:
              '${locale.languageCode}.$key must not assume subscription came from Apple',
        );
      }
      final deletionNotice = l10n.get('accountDeletionAppleSubscriptionNotice');
      expect(
        deletionNotice,
        isNotEmpty,
        reason: '${locale.languageCode}.accountDeletionAppleSubscriptionNotice',
      );
      expect(
        deletionNotice,
        isNot('accountDeletionAppleSubscriptionNotice'),
        reason: '${locale.languageCode} must define deletion notice',
      );
    }
  });
}
