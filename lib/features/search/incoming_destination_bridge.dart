import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Listens for destination links or text shared into BikeSpot NYC from other
/// apps (Android Share Sheet / `geo:` intents, iOS `bikespotnyc://` / `geo:` URLs).
class IncomingDestinationBridge {
  /// Channel name shared with `MainActivity.kt` and `AppDelegate.swift`.
  static const String channelName =
      'com.visokolov.bikespotnyc/incoming_destination';

  final MethodChannel _channel;
  final ValueChanged<String> _onIncomingDestination;
  bool _started = false;

  /// Creates an [IncomingDestinationBridge].
  IncomingDestinationBridge({
    required ValueChanged<String> onIncomingDestination,
    MethodChannel channel = const MethodChannel(channelName),
  }) : _onIncomingDestination = onIncomingDestination,
       _channel = channel;

  /// Registers live callbacks and consumes any cold-start shared payload.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDestinationShared') {
        final payload = call.arguments?.toString().trim();
        if (payload != null && payload.isNotEmpty) {
          _onIncomingDestination(payload);
        }
      }
      return null;
    });

    try {
      final initial = await _channel.invokeMethod<String>(
        'consumeInitialDestination',
      );
      final trimmed = initial?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        _onIncomingDestination(trimmed);
      }
    } on MissingPluginException {
      // Expected in widget tests or platforms without native share handlers.
    } on PlatformException catch (error) {
      debugPrint('Failed to read initial shared destination: $error');
    }
  }

  /// Detaches the method call handler.
  void dispose() {
    if (!_started) return;
    _channel.setMethodCallHandler(null);
    _started = false;
  }
}
