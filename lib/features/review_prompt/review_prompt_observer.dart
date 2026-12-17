import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_dialog.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_service.dart';
import 'package:flutter/widgets.dart';

/// Signature for presenting the review & share prompt UI.
typedef ReviewPromptPresenter =
    Future<void> Function(
      BuildContext context,
      ReviewPromptService service,
      AnalyticsService analytics, {
      required String variant,
      required int navCount,
    });

/// Observes app lifecycle transitions and navigator readiness to present
/// [ReviewPromptDialog] cleanly on [AppLifecycleState.resumed].
class ReviewPromptObserver extends NavigatorObserver
    with WidgetsBindingObserver {
  final ReviewPromptService _service;
  final AnalyticsService _analytics;
  final GlobalKey<NavigatorState> _navigatorKey;
  final ReviewPromptPresenter _dialogPresenter;

  /// Creates a [ReviewPromptObserver].
  ReviewPromptObserver({
    required ReviewPromptService service,
    required AnalyticsService analytics,
    required GlobalKey<NavigatorState> navigatorKey,
    ReviewPromptPresenter? dialogPresenter,
  }) : _service = service,
       _analytics = analytics,
       _navigatorKey = navigatorKey,
       _dialogPresenter = dialogPresenter ?? ReviewPromptDialog.show;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(maybeShowPrompt());
    }
  }

  /// Evaluates eligibility and presents the review prompt if permitted.
  ///
  /// Returns `true` when the prompt was presented.
  Future<bool> maybeShowPrompt() async {
    if (!_service.tryBeginPromptPresentation()) {
      return false;
    }

    try {
      final eligibility = await _service.evaluateEligibility(
        ignoreActiveLock: true,
      );
      if (!eligibility.shouldShow) {
        return false;
      }

      final navContext = _navigatorKey.currentContext;
      final overlayContext = _navigatorKey.currentState?.overlay?.context;
      if (navContext == null ||
          !navContext.mounted ||
          overlayContext == null ||
          !overlayContext.mounted) {
        return false;
      }

      await _service.markShown();
      if (!navContext.mounted || !overlayContext.mounted) {
        return false;
      }

      unawaited(
        _analytics.logReviewPromptShown(
          variant: eligibility.variant,
          navCount: eligibility.navCount,
        ),
      );

      await _dialogPresenter(
        overlayContext,
        _service,
        _analytics,
        variant: eligibility.variant,
        navCount: eligibility.navCount,
      );
      return true;
    } finally {
      _service.endPromptPresentation();
    }
  }
}
