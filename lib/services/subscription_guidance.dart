import 'dart:io';

import 'package:url_launcher/url_launcher.dart';

/// Build-time store channel flags for the 5-platform compliance matrix.
enum StoreChannel {
  appleAppStore,
  googlePlay,
  microsoftStore,
  directDownload,
}

/// Encapsulates compliant guidance to the workspace subscription portal and
/// native in-app store panels.
class SubscriptionGuidance {
  SubscriptionGuidance._();

  static final Uri panelUri =
      Uri.https('xconnect.svc.plus', '/panel/subscription');

  static const String panelUrl = 'https://xconnect.svc.plus/panel/subscription';

  static const bool _appleIapEnabled = bool.fromEnvironment(
    'XCONNECT_APPLE_IAP_ENABLED',
    defaultValue: true,
  );
  static const bool _googlePlayBillingEnabled =
      bool.fromEnvironment('XCONNECT_GOOGLE_PLAY_BILLING_ENABLED');
  static const bool _msStoreIapEnabled =
      bool.fromEnvironment('XCONNECT_MS_STORE_IAP_ENABLED');
  static const bool _externalBillingAllowed =
      bool.fromEnvironment('XCONNECT_EXTERNAL_BILLING_ALLOWED');

  static StoreChannel resolveChannel({
    required bool isIOS,
    required bool isMacOS,
    required bool isAndroid,
    required bool isWindows,
    bool appleIapEnabled = _appleIapEnabled,
    bool googlePlayBillingEnabled = _googlePlayBillingEnabled,
    bool msStoreIapEnabled = _msStoreIapEnabled,
  }) {
    if (isIOS || (isMacOS && appleIapEnabled)) {
      return StoreChannel.appleAppStore;
    }
    if (isAndroid && googlePlayBillingEnabled) {
      return StoreChannel.googlePlay;
    }
    if (isWindows && msStoreIapEnabled) {
      return StoreChannel.microsoftStore;
    }
    return StoreChannel.directDownload;
  }

  static StoreChannel get currentChannel => resolveChannel(
        isIOS: Platform.isIOS,
        isMacOS: Platform.isMacOS,
        isAndroid: Platform.isAndroid,
        isWindows: Platform.isWindows,
      );

  /// True when the native Apple StoreKit 2 panel should be shown (iOS App Store
  /// or macOS builds unless `XCONNECT_APPLE_IAP_ENABLED=false` is explicitly
  /// passed, e.g., for direct DMG builds).
  static bool get usesAppleIap =>
      Platform.isIOS || (Platform.isMacOS && _appleIapEnabled);

  /// App Store, Google Play, and Microsoft Store builds must not render
  /// clickable external links that steer users to web subscription/checkout pages.
  /// All 5 platforms fail closed (`false`) by default for store compliance;
  /// direct-download builds must explicitly opt in with
  /// `--dart-define=XCONNECT_EXTERNAL_BILLING_ALLOWED=true` (and disable the
  /// corresponding store IAP flag).
  static bool allowsExternalPanelLinkFor({
    required bool isIOS,
    required bool isMacOS,
    required bool isAndroid,
    required bool isWindows,
    bool appleIapEnabled = _appleIapEnabled,
    bool googlePlayBillingEnabled = _googlePlayBillingEnabled,
    bool msStoreIapEnabled = _msStoreIapEnabled,
    bool externalBillingAllowed = _externalBillingAllowed,
  }) {
    if (isIOS) return false;
    if (isMacOS) return !appleIapEnabled && externalBillingAllowed;
    if (isAndroid) return !googlePlayBillingEnabled && externalBillingAllowed;
    if (isWindows) return !msStoreIapEnabled && externalBillingAllowed;
    return externalBillingAllowed;
  }

  static bool get allowsExternalPanelLink => allowsExternalPanelLinkFor(
        isIOS: Platform.isIOS,
        isMacOS: Platform.isMacOS,
        isAndroid: Platform.isAndroid,
        isWindows: Platform.isWindows,
      );

  static Future<bool> openPanel() async {
    if (!allowsExternalPanelLink) return false;
    try {
      return await launchUrl(panelUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
