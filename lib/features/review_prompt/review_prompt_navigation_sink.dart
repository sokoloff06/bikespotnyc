import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_service.dart';

/// [AnalyticsSink] that listens for `'navigation'` events and updates
/// [ReviewPromptService] navigation milestones without modifying details UI.
class ReviewPromptNavigationSink implements AnalyticsSink {
  /// Creates a [ReviewPromptNavigationSink].
  const ReviewPromptNavigationSink(this._reviewPromptService);

  final ReviewPromptService _reviewPromptService;

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    if (name != 'navigation') {
      return;
    }
    await _reviewPromptService.recordNavigation();
  }
}
