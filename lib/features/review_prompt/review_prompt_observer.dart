import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/features/att/att_prompt_service.dart';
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
  final AttPromptService? _attPromptService;
  final List<Route<dynamic>> _routeStack = <Route<dynamic>>[];

  /// Creates a [ReviewPromptObserver].
  ReviewPromptObserver({
    required ReviewPromptService service,
    required AnalyticsService analytics,
    required GlobalKey<NavigatorState> navigatorKey,
    ReviewPromptPresenter? dialogPresenter,
    AttPromptService? attPromptService,
  }) : _service = service,
       _analytics = analytics,
       _navigatorKey = navigatorKey,
       _dialogPresenter = dialogPresenter ?? ReviewPromptDialog.show,
       _attPromptService = attPromptService;

  /// Whether a modal [PopupRoute] is currently active on the observed navigator.
  bool get hasActivePopupRoute =>
      _routeStack.any((route) => route is PopupRoute);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routeStack.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routeStack.remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routeStack.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) {
      final index = _routeStack.indexOf(oldRoute);
      if (index != -1) {
        if (newRoute != null) {
          _routeStack[index] = newRoute;
        } else {
          _routeStack.removeAt(index);
        }
        return;
      }
    }
    if (newRoute != null) {
      _routeStack.add(newRoute);
    }
  }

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
    if (hasActivePopupRoute || !_service.tryBeginPromptPresentation()) {
      return false;
    }

    try {
      final attService = _attPromptService;
      if (attService != null) {
        final navCount = await _service.getNavCount();
        final requestedAtt = await attService.maybeRequestOnResume(
          navCount: navCount,
        );
        if (requestedAtt) {
          // Never stack ReviewPromptDialog on the same resume transition as ATT.
          return false;
        }
      }

      final eligibility = await _service.evaluateEligibility(
        ignoreActiveLock: true,
      );
      if (!eligibility.shouldShow || hasActivePopupRoute) {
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
