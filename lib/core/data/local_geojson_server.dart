import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Serves local GeoJSON files over an offline loopback HTTP endpoint for Android.
///
/// Mapbox Maps SDK for Android routes GeoJSON source URLs through OkHttp, which
/// does not support `file://` URIs cleanly, whereas inline multi-megabyte
/// GeoJSON payloads exceed the Android MethodChannel binder limit. Binding an
/// ephemeral `127.0.0.1` server allows Mapbox on Android to fetch cached local
/// GeoJSON files (100% offline in Airplane Mode) while keeping iOS and tests
/// untouched.
class LocalGeoJsonServer {
  final Map<String, String> _allowedFiles = <String, String>{};
  Future<HttpServer>? _serverFuture;
  HttpServer? _server;
  bool _disposed = false;

  /// Resolves [fileUri] into an HTTP loopback URL when needed.
  ///
  /// Non-`file://` URIs are returned unchanged. When [forceLoopback] is
  /// `false`, non-Android platforms return [fileUri] untouched.
  Future<String> resolveFileUri(
    String fileUri, {
    bool forceLoopback = false,
  }) async {
    final parsed = Uri.tryParse(fileUri);
    if (parsed == null || parsed.scheme != 'file') {
      return fileUri;
    }
    if (!forceLoopback && defaultTargetPlatform != TargetPlatform.android) {
      return fileUri;
    }
    if (_disposed) {
      throw StateError('LocalGeoJsonServer has been disposed');
    }

    final file = File.fromUri(parsed);
    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.notFound) {
      throw FileSystemException('GeoJSON file not found', file.path);
    }

    final fileName = file.uri.pathSegments.lastWhere(
      (segment) => segment.isNotEmpty,
      orElse: () => 'spots.geojson',
    );
    final key = Uri.encodeComponent(fileName);
    _allowedFiles[key] = file.path;

    final server = await _ensureServer();
    final version = '${stat.modified.millisecondsSinceEpoch}-${stat.size}';
    return 'http://127.0.0.1:${server.port}/$key?v=$version';
  }

  Future<HttpServer> _ensureServer() {
    final existing = _serverFuture;
    if (existing != null) {
      return existing;
    }

    final completer = Completer<HttpServer>();
    _serverFuture = completer.future;
    HttpServer.bind(InternetAddress.loopbackIPv4, 0).then(
      (server) {
        if (_disposed) {
          unawaited(server.close(force: true));
          completer.completeError(
            StateError('LocalGeoJsonServer disposed during startup'),
          );
          return;
        }
        _server = server;
        server.listen(
          (request) => unawaited(_handleRequest(request)),
          onError: (Object error, StackTrace stackTrace) {
            debugPrint('LocalGeoJsonServer stream error: $error');
          },
        );
        completer.complete(server);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_serverFuture, completer.future)) {
          _serverFuture = null;
        }
        completer.completeError(error, stackTrace);
      },
    );
    return completer.future;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        request.response.statusCode = HttpStatus.methodNotAllowed;
        await request.response.close();
        return;
      }

      final segments = request.uri.pathSegments;
      final key = segments.length == 1 ? Uri.encodeComponent(segments.first) : '';
      final filePath = key.isEmpty ? null : _allowedFiles[key];
      if (filePath == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final file = File(filePath);
      if (!await file.exists()) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }

      final length = await file.length();
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/geo+json; charset=utf-8',
      );
      request.response.headers.set(
        HttpHeaders.cacheControlHeader,
        'no-store',
      );
      request.response.contentLength = length;

      if (request.method == 'GET') {
        await request.response.addStream(file.openRead());
      }
      await request.response.close();
    } catch (error) {
      debugPrint('LocalGeoJsonServer request error: $error');
      try {
        await request.response.close();
      } catch (_) {}
    }
  }

  /// Stops the loopback HTTP server and clears all registered files.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _allowedFiles.clear();

    final server = _server;
    _server = null;
    final future = _serverFuture;
    _serverFuture = null;

    if (server != null) {
      await server.close(force: true);
      return;
    }
    if (future != null) {
      try {
        final started = await future;
        await started.close(force: true);
      } catch (_) {}
    }
  }
}
