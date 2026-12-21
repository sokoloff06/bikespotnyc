import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/config/remote_config_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRemoteConfigSource implements RemoteConfigSource {
  Map<String, Object>? lastDefaults;
  Duration? lastTimeout;
  Duration? lastMinInterval;
  bool shouldThrow = false;
  int initCalls = 0;
  final Map<String, String?> values = <String, String?>{};

  @override
  Future<void> initAndFetch({
    required Map<String, Object> defaults,
    required Duration fetchTimeout,
    required Duration minimumFetchInterval,
  }) async {
    initCalls++;
    lastDefaults = Map<String, Object>.from(defaults);
    lastTimeout = fetchTimeout;
    lastMinInterval = minimumFetchInterval;
    if (shouldThrow) {
      throw StateError('offline');
    }
  }

  @override
  String? getString(String key) => values[key];
}

class _RecordingPropertySink implements AnalyticsSink, UserPropertySink {
  final Map<String, String?> properties = <String, String?>{};

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {}

  @override
  Future<void> setUserProperty(String name, String? value) async {
    properties[name] = value;
  }
}

void main() {
  group('RemoteConfigService', () {
    test('registers unified defaults in a single call and shares init future', () async {
      final source = _FakeRemoteConfigSource();
      final service = RemoteConfigService(source: source);

      await Future.wait<void>(<Future<void>>[
        service.initAndFetch(),
        service.initAndFetch(),
      ]);

      expect(source.initCalls, 1);
      expect(source.lastDefaults, <String, Object>{
        'review_prompt_variant': 'after_2_navs',
        'att_prompt_variant': 'after_location',
      });
      expect(source.lastTimeout, RemoteConfigService.fetchTimeout);
      expect(service.reviewPromptVariant, 'after_2_navs');
      expect(service.attPromptVariant, 'after_location');
    });

    test('tolerates offline fetch errors and falls back to defaults', () async {
      final source = _FakeRemoteConfigSource()..shouldThrow = true;
      final service = RemoteConfigService(source: source);

      await expectLater(service.initAndFetch(), completes);
      expect(service.reviewPromptVariant, 'after_2_navs');
      expect(service.attPromptVariant, 'after_location');
    });

    test('normalizes unknown att_prompt_variant values and reads orthogonal arms', () {
      final source = _FakeRemoteConfigSource();
      final service = RemoteConfigService(source: source);

      source.values['review_prompt_variant'] = 'control';
      source.values['att_prompt_variant'] = 'after_first_spot';
      expect(service.reviewPromptVariant, 'control');
      expect(service.attPromptVariant, 'after_first_spot');

      source.values['att_prompt_variant'] = 'after_first_nav_resume';
      expect(service.attPromptVariant, 'after_first_nav_resume');

      source.values['att_prompt_variant'] = 'invalid_value';
      expect(service.attPromptVariant, 'after_location');
    });

    test('syncs rc_review_variant on Android and both user properties on iOS', () async {
      final propSink = _RecordingPropertySink();
      final analytics = AnalyticsService(sinks: <AnalyticsSink>[propSink]);

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await analytics.syncExperimentUserProperties(
          reviewVariant: 'control',
          attVariant: 'after_first_spot',
        );
        expect(propSink.properties, <String, String?>{
          'rc_review_variant': 'control',
        });
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await analytics.syncExperimentUserProperties(
          reviewVariant: 'after_2_navs',
          attVariant: 'after_first_nav_resume',
        );
        expect(propSink.properties, <String, String?>{
          'rc_review_variant': 'after_2_navs',
          'rc_att_variant': 'after_first_nav_resume',
        });
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
