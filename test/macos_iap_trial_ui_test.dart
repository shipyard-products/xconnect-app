import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' as cui;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xconnect/l10n/app_localizations.dart';
import 'package:xconnect/screens/login_screen.dart';
import 'package:xconnect/services/account_usage_service.dart';
import 'package:xconnect/services/session/session_manager.dart';
import 'package:xconnect/services/subscription_guidance.dart';
import 'package:xconnect/utils/global_config.dart';
import 'package:xconnect/widgets/trial_countdown_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TrialCountdownCard.resetTrialNoticeCacheForTesting();
  });

  group('SubscriptionGuidance 5-platform matrix', () {
    test('resolves store channels accurately', () {
      expect(
        SubscriptionGuidance.resolveChannel(
          isIOS: true,
          isMacOS: false,
          isAndroid: false,
          isWindows: false,
        ),
        StoreChannel.appleAppStore,
      );
      expect(
        SubscriptionGuidance.resolveChannel(
          isIOS: false,
          isMacOS: true,
          isAndroid: false,
          isWindows: false,
          appleIapEnabled: true,
        ),
        StoreChannel.appleAppStore,
      );
      expect(
        SubscriptionGuidance.resolveChannel(
          isIOS: false,
          isMacOS: true,
          isAndroid: false,
          isWindows: false,
          appleIapEnabled: false,
        ),
        StoreChannel.directDownload,
      );
      expect(
        SubscriptionGuidance.resolveChannel(
          isIOS: false,
          isMacOS: false,
          isAndroid: true,
          isWindows: false,
          googlePlayBillingEnabled: true,
        ),
        StoreChannel.googlePlay,
      );
      expect(
        SubscriptionGuidance.resolveChannel(
          isIOS: false,
          isMacOS: false,
          isAndroid: false,
          isWindows: true,
          msStoreIapEnabled: true,
        ),
        StoreChannel.microsoftStore,
      );
    });

    test('blocks external billing links by default across all 5 platforms', () {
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
          externalBillingAllowed: false,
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
          googlePlayBillingEnabled: true,
          externalBillingAllowed: true,
        ),
        isFalse,
      );
      expect(
        SubscriptionGuidance.allowsExternalPanelLinkFor(
          isIOS: false,
          isMacOS: false,
          isAndroid: true,
          isWindows: false,
          googlePlayBillingEnabled: false,
          externalBillingAllowed: false,
        ),
        isFalse,
      );
      expect(
        SubscriptionGuidance.allowsExternalPanelLinkFor(
          isIOS: false,
          isMacOS: false,
          isAndroid: false,
          isWindows: true,
          msStoreIapEnabled: true,
          externalBillingAllowed: true,
        ),
        isFalse,
      );
      expect(
        SubscriptionGuidance.allowsExternalPanelLinkFor(
          isIOS: false,
          isMacOS: false,
          isAndroid: false,
          isWindows: true,
          msStoreIapEnabled: false,
          externalBillingAllowed: false,
        ),
        isFalse,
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
      // Linux fails closed by default and allows opt-in via externalBillingAllowed.
      expect(
        SubscriptionGuidance.allowsExternalPanelLinkFor(
          isIOS: false,
          isMacOS: false,
          isAndroid: false,
          isWindows: false,
        ),
        isFalse,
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
  });

  group('Quota formatting and countdown', () {
    test('uses decimal GB for sandbox trial and binary GiB otherwise', () {
      expect(formatQuotaBytes(5000000000, decimal: true), '5.00 GB');
      expect(formatQuotaBytes(1870000000, decimal: true), '1.87 GB');
      expect(formatQuotaBytes(5368709120, decimal: false), '5.00 GiB');
    });

    test('formats countdown across >24h, <24h, and expired', () {
      expect(
        formatCountdownLabel(const Duration(days: 5, hours: 3), zh: true),
        '剩余 5 天 3 小时',
      );
      expect(
        formatCountdownLabel(const Duration(hours: 4, minutes: 15), zh: true),
        '剩余 04:15',
      );
      expect(
        formatCountdownLabel(Duration.zero, zh: true),
        '已到期',
      );
    });
  });

  Widget wrap(Widget child, {Locale locale = const Locale('zh')}) {
    return MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        cui.GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en'), Locale('zh')],
      home: Scaffold(body: Center(child: child)),
    );
  }

  testWidgets('TrialCountdownCard renders active sandbox trial in decimal GB',
      (tester) async {
    final start = DateTime.utc(2026, 12, 24, 0, 0);
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-1',
      'usedBytes': 1870000000,
      'includedQuotaBytes': 5000000000,
      'billingProfile': {'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2'},
      'sandboxTrial': {
        'status': 'active',
        'startedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
        'quotaBytes': 5000000000,
        'usedBytes': 1870000000,
        'endReason': '',
      },
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: summary,
          usedBytes: 1870000000,
          nowOverride: start.add(const Duration(days: 1, hours: 5)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1.87 GB / 5.00 GB'), findsOneWidget);
    expect(find.text('剩余 1 天 19 小时'), findsOneWidget);
    expect(find.text('试用中'), findsOneWidget);
    expect(
      find.text(
        '3 天或 5.00 GB（十进制 5,000,000,000 bytes）任一达到即清零剩余流量并暂停托管配置，开通订阅后恢复（不影响自建配置）。',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'TrialCountdownCard renders expired quota_exceeded with free self-hosted note',
      (tester) async {
    final start = DateTime.utc(2026, 12, 24, 0, 0);
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-2',
      'usedBytes': 5000000000,
      'includedQuotaBytes': 5000000000,
      'billingProfile': {'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2'},
      'sandboxTrial': {
        'status': 'expired',
        'startedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
        'quotaBytes': 5000000000,
        'usedBytes': 5000000000,
        'endReason': 'quota_exceeded',
      },
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: summary,
          usedBytes: 5000000000,
          nowOverride: start.add(const Duration(days: 2)),
          onImportSelfHosted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('已结束'), findsOneWidget);
    expect(find.text('试用流量（5.00 GB）已用完，托管连接已暂停。'), findsOneWidget);
    expect(
      find.text('开通或续订方案后即可恢复托管节点与流量额度；自建配置不受影响，可继续免费使用。'),
      findsOneWidget,
    );
  });

  testWidgets(
      'LoginScreen omits long registration guide card and keeps self-hosted import clickable',
      (tester) async {
    var imported = false;
    await tester.pumpWidget(
      wrap(
        LoginScreen(onImport: () => imported = true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('前往网页注册工作区账号'), findsNothing);
    expect(find.textContaining('切勿绑定中国大陆区商店账号'), findsNothing);
    expect(find.textContaining('accounts.svc.plus 邮箱'), findsNothing);
    final importButton = find.widgetWithText(OutlinedButton, '导入自建配置');
    expect(importButton, findsOneWidget);
    await tester.ensureVisible(importButton);
    await tester.tap(importButton);
    expect(imported, isTrue);
  });

  testWidgets(
      'TrialCountdownCard renders live countdown for paid 60 GiB Pro plan',
      (tester) async {
    final now = DateTime.utc(2026, 12, 24, 9, 0);
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-pro',
      'usedBytes': (42.53 * 1024 * 1024 * 1024).round(),
      'includedQuotaBytes': 60 * 1024 * 1024 * 1024,
      'periodEnd':
          now.add(const Duration(days: 12, hours: 6)).toIso8601String(),
      'billingProfile': {'pricingRuleVersion': 'plan:PRO-MONTHLY-V2'},
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: summary,
          usedBytes: summary.usedBytes!,
          nowOverride: now,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('42.53 GiB / 60.00 GiB'), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.textContaining('本周期剩余 12 天 6 小时'), findsOneWidget);
  });

  testWidgets('TrialCountdownCard renders 3-day countdown for one-time trial',
      (tester) async {
    final start = DateTime.utc(2026, 12, 24, 0, 0);
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-trial',
      'usedBytes': 1024 * 1024 * 1024,
      'includedQuotaBytes': 5 * 1024 * 1024 * 1024,
      'isOneTimeTrial': true,
      'periodStart': start.toIso8601String(),
      'periodEnd': start.add(const Duration(days: 3)).toIso8601String(),
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: summary,
          usedBytes: summary.usedBytes!,
          nowOverride: start.add(const Duration(days: 1)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('试用中'), findsOneWidget);
    expect(find.text('剩余 2 天 0 小时'), findsOneWidget);
    expect(find.textContaining('3 天'), findsOneWidget);
    expect(find.textContaining('5,000,000,000 bytes'), findsOneWidget);
  });

  testWidgets(
      'TrialCountdownCard aligns expired one-time trial copy without external link on Store builds',
      (tester) async {
    final start = DateTime.utc(2026, 12, 24, 0, 0);
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-trial-exp',
      'usedBytes': 5 * 1024 * 1024 * 1024,
      'includedQuotaBytes': 5 * 1024 * 1024 * 1024,
      'isOneTimeTrial': true,
      'periodStart': start.toIso8601String(),
      'periodEnd': start.add(const Duration(days: 3)).toIso8601String(),
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: summary,
          usedBytes: summary.usedBytes!,
          nowOverride: start.add(const Duration(days: 1)),
          showExternalAction: false,
          onManageOrSubscribe: () {},
          onImportSelfHosted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('已结束'), findsOneWidget);
    expect(find.text('试用流量（5.00 GB）已用完，托管连接已暂停。'), findsOneWidget);
    expect(
      find.text('开通或续订方案后即可恢复托管节点与流量额度；自建配置不受影响，可继续免费使用。'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.open_in_new), findsNothing);
    expect(find.byIcon(Icons.add_link_rounded), findsOneWidget);
  });

  testWidgets('EN locale aligns trial copy with ToS', (tester) async {
    final start = DateTime.utc(2026, 12, 24, 0, 0);
    final activeSummary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-en-1',
      'usedBytes': 1000000000,
      'includedQuotaBytes': 5000000000,
      'billingProfile': {'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2'},
      'sandboxTrial': {
        'status': 'active',
        'startedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
        'quotaBytes': 5000000000,
        'usedBytes': 1000000000,
        'endReason': '',
      },
    });
    await tester.pumpWidget(
      wrap(
        locale: const Locale('en'),
        TrialCountdownCard(
          summary: activeSummary,
          usedBytes: 1000000000,
          nowOverride: start.add(const Duration(hours: 12)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        '3 days or 5.00 GB (5,000,000,000 bytes), whichever comes first — remaining traffic is cleared to zero and hosted configuration is paused; subscribing restores access; self-hosted configs are unaffected.',
      ),
      findsOneWidget,
    );

    final expiredSummary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-en-2',
      'usedBytes': 1000000000,
      'includedQuotaBytes': 5000000000,
      'billingProfile': {'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2'},
      'sandboxTrial': {
        'status': 'expired',
        'startedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
        'quotaBytes': 5000000000,
        'usedBytes': 1000000000,
        'endReason': 'time_expired',
      },
    });
    await tester.pumpWidget(
      wrap(
        locale: const Locale('en'),
        TrialCountdownCard(
          summary: expiredSummary,
          usedBytes: 1000000000,
          nowOverride: start.add(const Duration(days: 3)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Your 3-day trial has ended. Hosted connections are paused.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Subscribe or renew to restore hosted nodes and allowance. Self-hosted configurations remain free to use.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'TrialCountdownCard renders paused subscription cleanly without external link',
      (tester) async {
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-paused',
      'totalBytes': 1273598173,
      'usedBytes': 0,
      'includedQuotaBytes': 0,
      'networkAccessState': 'paused',
      'networkAccessReason': 'subscription_required',
      'currentPlan': {
        'planId': 'PAUSED',
        'unlimited': false,
      },
    });
    expect(summary.isSubscriptionPaused, isTrue);
    expect(summary.isQuotaPaused, isFalse);

    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: summary,
          usedBytes: 0,
          showExternalAction: false,
          onManageOrSubscribe: () {},
          onImportSelfHosted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已暂停'), findsOneWidget);
    expect(find.text('当前无生效订阅，托管流量已暂停'), findsOneWidget);
    expect(find.textContaining('历史累计用量:'), findsOneWidget);
    expect(
      find.text('开通或续订方案后即可恢复托管节点与流量额度；自建配置不受影响，可继续免费使用。'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.open_in_new), findsNothing);
    expect(find.byIcon(Icons.add_link_rounded), findsOneWidget);
  });

  testWidgets('TrialCountdownCard error state shows hint and invokes onRetry',
      (tester) async {
    var retried = 0;
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: null,
          usedBytes: 0,
          hasError: true,
          onRetry: () => retried++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('本月用量与额度暂时无法同步'), findsOneWidget);
    expect(
      find.text('可能是网络波动、登录会话已过期或当前订阅已暂停，本地自建配置不受影响。'),
      findsOneWidget,
    );
    final retryButton = find.text('重试获取');
    expect(retryButton, findsOneWidget);
    await tester.tap(retryButton);
    await tester.pump();
    expect(retried, 1);
  });

  testWidgets(
      'active sandbox trial uses trial.usedBytes and clamps numerator to quota',
      (tester) async {
    final start = DateTime.utc(2026, 12, 24, 0, 0);
    // Active trial with stale widget.usedBytes far larger than trial.usedBytes.
    final activeSummary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-clamp-active',
      'totalBytes': 2500000000,
      'usedBytes': 2500000000,
      'includedQuotaBytes': 5000000000,
      'billingProfile': {'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2'},
      'sandboxTrial': {
        'status': 'active',
        'startedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
        'quotaBytes': 5000000000,
        'usedBytes': 2500000000,
        'endReason': '',
      },
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: activeSummary,
          usedBytes: 45700000000,
          nowOverride: start.add(const Duration(days: 1)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('45.70 GB / 5.00 GB'), findsNothing);
    expect(find.text('2.50 GB / 5.00 GB'), findsOneWidget);

    // Trial with trial.usedBytes > cap clamps displayed numerator to 5.00 GB.
    final clampedSummary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-clamp-cap',
      'totalBytes': 5000000000,
      'usedBytes': 6200000000,
      'includedQuotaBytes': 5000000000,
      'billingProfile': {'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2'},
      'sandboxTrial': {
        'status': 'active',
        'startedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
        'quotaBytes': 5000000000,
        'usedBytes': 6200000000,
        'endReason': '',
      },
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          key: const ValueKey('clamped-cap'),
          summary: clampedSummary,
          usedBytes: 45700000000,
          nowOverride: start.add(const Duration(days: 1)),
          trialEndedNoticeAlreadySeen: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('45.70 GB / 5.00 GB'), findsNothing);
    expect(find.text('6.20 GB / 5.00 GB'), findsNothing);
    expect(find.text('5.00 GB / 5.00 GB'), findsOneWidget);
    expect(find.text('试用流量（5.00 GB）已用完，托管连接已暂停。'), findsOneWidget);
  });

  testWidgets(
      'returning user with lifetime usage > trial cap sees regular expired card',
      (tester) async {
    final start = DateTime.utc(2026, 12, 20, 0, 0);
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-returning',
      'totalBytes': 45700000000,
      'usedBytes': 45700000000,
      'includedQuotaBytes': 5000000000,
      'billingProfile': {'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2'},
      'sandboxTrial': {
        'status': 'expired',
        'startedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
        'quotaBytes': 5000000000,
        'usedBytes': 5000000000,
        'endReason': 'quota_exceeded',
      },
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: summary,
          usedBytes: 45700000000,
          nowOverride: start.add(const Duration(days: 5)),
          showExternalAction: true,
          onManageOrSubscribe: () {},
          onImportSelfHosted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('45.70 GB / 5.00 GB'), findsNothing);
    expect(find.text('试用流量（5.00 GB）已用完，托管连接已暂停。'), findsNothing);
    expect(find.text('订阅已到期'), findsOneWidget);
    expect(find.text('当前无生效订阅，托管流量已暂停'), findsOneWidget);
    expect(find.text('历史累计用量: 45.70 GB'), findsOneWidget);
    expect(find.byIcon(Icons.open_in_new), findsOneWidget);
    expect(find.byIcon(Icons.add_link_rounded), findsOneWidget);
  });

  testWidgets(
      'new user sees expired trial notice once, then regular expired card on reload',
      (tester) async {
    final start = DateTime.utc(2026, 12, 24, 0, 0);
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-once-trial',
      'totalBytes': 5000000000,
      'usedBytes': 5000000000,
      'includedQuotaBytes': 5000000000,
      'billingProfile': {'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2'},
      'sandboxTrial': {
        'status': 'expired',
        'startedAt': start.toIso8601String(),
        'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
        'quotaBytes': 5000000000,
        'usedBytes': 5000000000,
        'endReason': 'quota_exceeded',
      },
    });

    // First mount: shows the one-time trial-ended notice and persists seen=true.
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          key: const ValueKey('first-mount'),
          summary: summary,
          usedBytes: 5000000000,
          nowOverride: start.add(const Duration(days: 4)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('试用流量（5.00 GB）已用完，托管连接已暂停。'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getBool(
        '${AccountUsageSummary.trialEndedNoticePrefPrefix}u-once-trial',
      ),
      isTrue,
    );

    // Next mount / reload: shows regular subscription expired flow instead.
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          key: const ValueKey('second-mount'),
          summary: summary,
          usedBytes: 5000000000,
          nowOverride: start.add(const Duration(days: 4)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('试用流量（5.00 GB）已用完，托管连接已暂停。'), findsNothing);
    expect(find.text('订阅已到期'), findsOneWidget);
    expect(find.text('当前无生效订阅，托管流量已暂停'), findsOneWidget);
  });

  testWidgets(
      'LoginScreen renders single unified expired card without duplicate stacked renew banner',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'session.baseUrl': 'https://accounts.example',
      'session.token': 'test-token',
      'session.username': 'tester@example.com',
    });
    await SessionManager.instance.init();
    final prevUsageEnabled = GlobalState.usageSummaryEnabled.value;
    GlobalState.usageSummaryEnabled.value = true;
    addTearDown(() async {
      GlobalState.usageSummaryEnabled.value = prevUsageEnabled;
      SharedPreferences.setMockInitialValues({});
      await SessionManager.instance.init();
    });

    final start = DateTime.utc(2026, 12, 20, 0, 0);
    final usageService = AccountUsageService(
      httpClient: MockClient((req) async {
        return http.Response(
          jsonEncode({
            'accountUuid': 'u-login-exp',
            'totalBytes': 45700000000,
            'usedBytes': 45700000000,
            'includedQuotaBytes': 5000000000,
            'billingProfile': {
              'pricingRuleVersion': 'sandbox_trial:PRO-MONTHLY-V2',
            },
            'sandboxTrial': {
              'status': 'expired',
              'startedAt': start.toIso8601String(),
              'expiresAt': start.add(const Duration(days: 3)).toIso8601String(),
              'quotaBytes': 5000000000,
              'usedBytes': 5000000000,
              'endReason': 'quota_exceeded',
            },
          }),
          200,
        );
      }),
    );

    await tester.pumpWidget(
      wrap(
        SingleChildScrollView(
          child: LoginScreen(
            onImport: () {},
            usageService: usageService,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('45.70 GB / 5.00 GB'), findsNothing);
    expect(find.text('历史累计用量: 45.70 GB'), findsOneWidget);
    expect(find.text('订阅已到期，请续订'), findsNothing);
    expect(find.text('登录用户中心查看'), findsNothing);
    expect(find.text('前往续订'), findsNothing);
    expect(find.byType(TrialCountdownCard), findsOneWidget);
  });

  testWidgets(
      'regular paid plan with over-quota usage clamps numerator and respects Store link guard',
      (tester) async {
    final now = DateTime.utc(2026, 12, 24, 9, 0);
    final summary = AccountUsageSummary.fromJson({
      'accountUuid': 'u-paid-over',
      'usedBytes': 75 * 1024 * 1024 * 1024,
      'includedQuotaBytes': 60 * 1024 * 1024 * 1024,
      'periodEnd': now.add(const Duration(days: 5)).toIso8601String(),
      'billingProfile': {'pricingRuleVersion': 'plan:PRO-MONTHLY-V2'},
    });
    await tester.pumpWidget(
      wrap(
        TrialCountdownCard(
          summary: summary,
          usedBytes: summary.usedBytes!,
          nowOverride: now,
          showExternalAction: false,
          onManageOrSubscribe: () {},
          onImportSelfHosted: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('75.00 GiB / 60.00 GiB'), findsNothing);
    expect(find.text('60.00 GiB / 60.00 GiB'), findsOneWidget);
    expect(
      find.text('开通或续订方案后即可恢复托管节点与流量额度；自建配置不受影响，可继续免费使用。'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.open_in_new), findsNothing);
    expect(find.byIcon(Icons.add_link_rounded), findsOneWidget);
  });

  test('third-party OAuth buttons default to disabled experimental flag', () {
    expect(GlobalState.experimentalOAuthEnabled.value, isFalse);
  });
}
