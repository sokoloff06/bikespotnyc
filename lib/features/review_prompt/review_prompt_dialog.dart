import 'dart:async';
import 'dart:ui' show SemanticsRole;

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:share_plus/share_plus.dart';

/// User choice recorded from [ReviewPromptDialog].
enum ReviewPromptAction {
  /// User tapped "Rate on App Store" or "Rate on Google Play".
  rate,

  /// User tapped "Share with a Cyclist".
  share,

  /// User tapped "Not now" or dismissed the prompt.
  dismiss,

  /// User tapped "Don't ask again".
  optOut,
}

/// Abstraction over [InAppReview] for unit and widget testing.
abstract interface class ReviewRequester {
  /// Returns whether the native OS in-app review flow is available.
  Future<bool> isAvailable();

  /// Triggers the native OS in-app review sheet.
  Future<void> requestReview();

  /// Opens the store listing fallback (`appStoreId` required on iOS/macOS).
  Future<void> openStoreListing({String? appStoreId});
}

/// Production [ReviewRequester] delegating to [InAppReview.instance].
class InAppReviewRequester implements ReviewRequester {
  /// Creates an [InAppReviewRequester].
  const InAppReviewRequester();

  @override
  Future<bool> isAvailable() => InAppReview.instance.isAvailable();

  @override
  Future<void> requestReview() => InAppReview.instance.requestReview();

  @override
  Future<void> openStoreListing({String? appStoreId}) {
    return InAppReview.instance.openStoreListing(appStoreId: appStoreId);
  }
}

/// Abstraction over [SharePlus] for unit and widget testing.
abstract interface class AppShareClient {
  /// Presents the native platform share sheet with [params].
  Future<ShareResult> share(ShareParams params);
}

/// Production [AppShareClient] delegating to [SharePlus.instance].
class SharePlusClient implements AppShareClient {
  /// Creates a [SharePlusClient].
  const SharePlusClient();

  @override
  Future<ShareResult> share(ShareParams params) {
    return SharePlus.instance.share(params);
  }
}

/// Platform-adaptive, accessible, non-gated indie developer review & share dialog.
class ReviewPromptDialog extends StatelessWidget {
  /// Apple App Store numeric app ID for BikeSpotNYC.
  static const String appStoreId = '6753570808';

  /// Direct App Store listing URL included when sharing with cyclists.
  static const String appStoreUrl = 'https://apps.apple.com/us/app/id6753570808';

  /// Direct Google Play listing URL included when sharing with cyclists.
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.visokolov.bikespotnyc';

  /// Dialog header title (non-gated, store-policy compliant).
  static const String dialogTitle = 'Support BikeSpot NYC';

  /// Non-gated indie developer message copy.
  static const String dialogBody =
      "Hi! I'm an individual developer maintaining BikeSpot NYC for free. "
      "If it's been useful on your rides, leaving a quick rating or sharing it "
      'with a fellow NYC cyclist really helps spread the word!';

  /// Dual-platform referral message containing both App Store and Google Play URLs.
  static const String shareMessage =
      'Find 36,800+ free NYC bike racks & bike corrals (works offline too) '
      'with BikeSpot NYC:\n'
      'iOS: $appStoreUrl\n'
      'Android: $playStoreUrl';

  /// Service managing review prompt persistence and cooldowns.
  final ReviewPromptService service;

  /// Analytics facade emitting `review_prompt_action`.
  final AnalyticsService analytics;

  /// Active experiment variant reported with analytics actions.
  final String variant;

  /// Active navigation count reported with analytics actions.
  final int navCount;

  /// Review API client (defaults to [InAppReviewRequester]).
  final ReviewRequester reviewRequester;

  /// Share sheet client (defaults to [SharePlusClient]).
  final AppShareClient shareClient;

  /// Optional hook allowing callers like [show] to await async action completion.
  final void Function(Future<void> actionFuture)? onActionFuture;

  /// Creates a [ReviewPromptDialog].
  const ReviewPromptDialog({
    super.key,
    required this.service,
    required this.analytics,
    required this.variant,
    required this.navCount,
    this.reviewRequester = const InAppReviewRequester(),
    this.shareClient = const SharePlusClient(),
    this.onActionFuture,
  });

  /// Presents the platform-adaptive [ReviewPromptDialog] and awaits completion.
  static Future<void> show(
    BuildContext context,
    ReviewPromptService service,
    AnalyticsService analytics, {
    required String variant,
    required int navCount,
    ReviewRequester reviewRequester = const InAppReviewRequester(),
    AppShareClient shareClient = const SharePlusClient(),
  }) async {
    Future<void>? pendingAction;
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;

    Widget buildDialog(BuildContext dialogContext) {
      return ReviewPromptDialog(
        service: service,
        analytics: analytics,
        variant: variant,
        navCount: navCount,
        reviewRequester: reviewRequester,
        shareClient: shareClient,
        onActionFuture: (future) => pendingAction = future,
      );
    }

    final result = await (isIOS
        ? showCupertinoDialog<ReviewPromptAction>(
            context: context,
            barrierDismissible: true,
            builder: buildDialog,
          )
        : showDialog<ReviewPromptAction>(
            context: context,
            barrierDismissible: true,
            builder: buildDialog,
          ));

    if (pendingAction != null) {
      await pendingAction;
    }

    if (result == null) {
      await Future.wait<void>(<Future<void>>[
        analytics.logReviewPromptAction(
          action: 'dismiss',
          variant: variant,
          navCount: navCount,
        ),
        service.recordNotNow(),
      ]);
    }
  }

  void _dispatchAction(
    BuildContext context,
    ReviewPromptAction result,
    Future<void> Function() work,
  ) {
    final future = work();
    onActionFuture?.call(future);
    unawaited(future);
    Navigator.of(context).maybePop(result);
  }

  Future<void> _performRate() async {
    await analytics.logReviewPromptAction(
      action: 'rate',
      variant: variant,
      navCount: navCount,
    );
    await service.recordCooldownIfUnset();
    try {
      if (await reviewRequester.isAvailable()) {
        await reviewRequester.requestReview();
      } else {
        await reviewRequester.openStoreListing(appStoreId: appStoreId);
      }
    } catch (error) {
      debugPrint('Review request skipped: $error');
    }
  }

  Future<void> _performShare(Rect? sharePositionOrigin) async {
    await analytics.logReviewPromptAction(
      action: 'share',
      variant: variant,
      navCount: navCount,
    );
    await service.recordCooldownIfUnset();
    try {
      await shareClient.share(
        ShareParams(
          text: shareMessage,
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
    } catch (error) {
      debugPrint('Share sheet skipped: $error');
    }
  }

  Future<void> _performNotNow() async {
    await analytics.logReviewPromptAction(
      action: 'dismiss',
      variant: variant,
      navCount: navCount,
    );
    await service.recordNotNow();
  }

  Future<void> _performOptOut() async {
    await analytics.logReviewPromptAction(
      action: 'opt_out',
      variant: variant,
      navCount: navCount,
    );
    await service.markOptedOut();
  }

  Rect? _resolveShareOrigin(BuildContext context) {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final rateLabel = isIOS ? 'Rate on App Store' : 'Rate on Google Play';

    if (isIOS) {
      return _buildCupertinoDialog(context, rateLabel);
    }
    return _buildMaterialDialog(context, rateLabel);
  }

  Widget _buildCupertinoDialog(BuildContext context, String rateLabel) {
    final cupertinoTheme = CupertinoTheme.of(context);
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final surfaceColor = isDark
        ? const Color(0xFF1C1C1E)
        : CupertinoColors.white;
    final titleColor = isDark ? CupertinoColors.white : CupertinoColors.black;
    final bodyColor = isDark
        ? const Color(0xFFE5E5EA)
        : const Color(0xFF1C1C1E);
    final accentColor = isDark
        ? const Color(0xFF8CC4FF)
        : const Color(0xFF0056B3);
    final subtleActionColor = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF3A3A3C);
    final filledFocusColor = isDark
        ? CupertinoColors.white
        : const Color(0xFF002B5B);
    final subtleFocusColor = accentColor;

    final titleStyle = cupertinoTheme.textTheme.navTitleTextStyle.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: titleColor,
    );
    final bodyStyle = cupertinoTheme.textTheme.textStyle.copyWith(
      fontSize: 15,
      height: 1.4,
      color: bodyColor,
    );

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: CupertinoPopupSurface(
              isSurfacePainted: false,
              child: Semantics(
                scopesRoute: true,
                explicitChildNodes: true,
                namesRoute: true,
                role: SemanticsRole.dialog,
                label: dialogTitle,
                child: ColoredBox(
                  color: surfaceColor,
                  child: _AdaptiveDialogScrollView(
                    isIOS: true,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Semantics(
                          header: true,
                          child: Text(
                            dialogTitle,
                            style: titleStyle,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          dialogBody,
                          style: bodyStyle,
                          textAlign: TextAlign.start,
                        ),
                        const SizedBox(height: 20),
                        CupertinoButton.filled(
                          color: isDark
                              ? const Color(0xFF8CC4FF)
                              : const Color(0xFF0056B3),
                          foregroundColor: isDark
                              ? const Color(0xFF002B5B)
                              : CupertinoColors.white,
                          focusColor: filledFocusColor,
                          minimumSize: const Size(double.infinity, 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          onPressed: () => _dispatchAction(
                            context,
                            ReviewPromptAction.rate,
                            _performRate,
                          ),
                          child: Text(rateLabel, textAlign: TextAlign.center),
                        ),
                        const SizedBox(height: 10),
                        Builder(
                          builder: (buttonContext) => DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(color: accentColor),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: CupertinoButton(
                              borderRadius: BorderRadius.circular(10),
                              focusColor: subtleFocusColor,
                              minimumSize: const Size(double.infinity, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              onPressed: () {
                                final origin = _resolveShareOrigin(
                                  buttonContext,
                                );
                                _dispatchAction(
                                  context,
                                  ReviewPromptAction.share,
                                  () => _performShare(origin),
                                );
                              },
                              child: Text(
                                'Share with a Cyclist',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: accentColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        CupertinoButton(
                          focusColor: subtleFocusColor,
                          minimumSize: const Size(double.infinity, 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          onPressed: () => _dispatchAction(
                            context,
                            ReviewPromptAction.dismiss,
                            _performNotNow,
                          ),
                          child: Text(
                            'Not now',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: accentColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        CupertinoButton(
                          focusColor: subtleFocusColor,
                          minimumSize: const Size(double.infinity, 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          onPressed: () => _dispatchAction(
                            context,
                            ReviewPromptAction.optOut,
                            _performOptOut,
                          ),
                          child: Text(
                            "Don't ask again",
                            textAlign: TextAlign.center,
                            style: TextStyle(color: subtleActionColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMaterialDialog(BuildContext context, String rateLabel) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final titleStyle = theme.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.bold,
      color: colorScheme.onSurface,
    );
    final bodyStyle = theme.textTheme.bodyMedium?.copyWith(
      height: 1.4,
      color: colorScheme.onSurfaceVariant,
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);
    const buttonMinSize = Size(double.infinity, 48);
    final focusedBorderSide = BorderSide(
      color: colorScheme.onSurface,
      width: 2.5,
      strokeAlign: BorderSide.strokeAlignOutside,
    );

    return SafeArea(
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          namesRoute: true,
          role: SemanticsRole.dialog,
          label: dialogTitle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: _AdaptiveDialogScrollView(
              isIOS: false,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Semantics(
                    header: true,
                    child: Text(
                      dialogTitle,
                      style: titleStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    dialogBody,
                    style: bodyStyle,
                    textAlign: TextAlign.start,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: buttonMinSize,
                      padding: buttonPadding,
                    ).copyWith(
                      side: WidgetStateProperty.resolveWith<BorderSide?>((
                        states,
                      ) {
                        if (states.contains(WidgetState.focused)) {
                          return focusedBorderSide;
                        }
                        return null;
                      }),
                    ),
                    onPressed: () => _dispatchAction(
                      context,
                      ReviewPromptAction.rate,
                      _performRate,
                    ),
                    child: Text(rateLabel, textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (buttonContext) => OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: buttonMinSize,
                        padding: buttonPadding,
                      ).copyWith(
                        side: WidgetStateProperty.resolveWith<BorderSide?>((
                          states,
                        ) {
                          if (states.contains(WidgetState.focused)) {
                            return BorderSide(
                              color: colorScheme.onSurface,
                              width: 2.5,
                            );
                          }
                          return BorderSide(color: colorScheme.outline);
                        }),
                      ),
                      onPressed: () {
                        final origin = _resolveShareOrigin(buttonContext);
                        _dispatchAction(
                          context,
                          ReviewPromptAction.share,
                          () => _performShare(origin),
                        );
                      },
                      child: const Text(
                        'Share with a Cyclist',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: buttonMinSize,
                      padding: buttonPadding,
                    ).copyWith(
                      side: WidgetStateProperty.resolveWith<BorderSide?>((
                        states,
                      ) {
                        if (states.contains(WidgetState.focused)) {
                          return BorderSide(
                            color: colorScheme.onSurface,
                            width: 2.5,
                          );
                        }
                        return null;
                      }),
                    ),
                    onPressed: () => _dispatchAction(
                      context,
                      ReviewPromptAction.dismiss,
                      _performNotNow,
                    ),
                    child: const Text('Not now', textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: buttonMinSize,
                      padding: buttonPadding,
                      foregroundColor: colorScheme.onSurfaceVariant,
                    ).copyWith(
                      side: WidgetStateProperty.resolveWith<BorderSide?>((
                        states,
                      ) {
                        if (states.contains(WidgetState.focused)) {
                          return BorderSide(
                            color: colorScheme.onSurface,
                            width: 2.5,
                          );
                        }
                        return null;
                      }),
                    ),
                    onPressed: () => _dispatchAction(
                      context,
                      ReviewPromptAction.optOut,
                      _performOptOut,
                    ),
                    child: const Text(
                      "Don't ask again",
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdaptiveDialogScrollView extends StatefulWidget {
  final bool isIOS;
  final EdgeInsetsGeometry padding;
  final Widget child;

  const _AdaptiveDialogScrollView({
    required this.isIOS,
    required this.padding,
    required this.child,
  });

  @override
  State<_AdaptiveDialogScrollView> createState() =>
      _AdaptiveDialogScrollViewState();
}

class _AdaptiveDialogScrollViewState extends State<_AdaptiveDialogScrollView> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scrollable = SingleChildScrollView(
      controller: _scrollController,
      padding: widget.padding,
      child: widget.child,
    );

    if (widget.isIOS) {
      return CupertinoScrollbar(
        controller: _scrollController,
        thumbVisibility: true,
        child: scrollable,
      );
    }

    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: scrollable,
    );
  }
}
