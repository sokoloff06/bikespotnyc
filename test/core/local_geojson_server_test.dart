import 'dart:convert';
import 'dart:io';

import 'package:bikespotnyc/core/data/local_geojson_server.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('local_geojson_server_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'serves registered file over 127.0.0.1 with GeoJSON headers and HEAD support',
    () async {
      final server = LocalGeoJsonServer();
      addTearDown(server.dispose);

      const payload = '{"type":"FeatureCollection","features":[]}';
      final file = File('${tempDir.path}/bike_spots.geojson');
      await file.writeAsString(payload, flush: true);

      final resolved = await server.resolveFileUri(
        file.uri.toString(),
        forceLoopback: true,
      );
      final resolvedUri = Uri.parse(resolved);
      expect(resolvedUri.scheme, 'http');
      expect(resolvedUri.host, '127.0.0.1');
      expect(resolvedUri.path, '/bike_spots.geojson');
      expect(resolvedUri.queryParameters['v'], isNotEmpty);

      final client = HttpClient();
      addTearDown(client.close);

      final getRequest = await client.getUrl(resolvedUri);
      final getResponse = await getRequest.close();
      expect(getResponse.statusCode, HttpStatus.ok);
      expect(
        getResponse.headers.value(HttpHeaders.contentTypeHeader),
        contains('application/geo+json'),
      );
      expect(
        getResponse.headers.value(HttpHeaders.cacheControlHeader),
        'no-store',
      );
      expect(await utf8.decodeStream(getResponse), payload);

      final headRequest = await client.headUrl(resolvedUri);
      final headResponse = await headRequest.close();
      expect(headResponse.statusCode, HttpStatus.ok);
      expect(headResponse.contentLength, utf8.encode(payload).length);
      expect(await utf8.decodeStream(headResponse), isEmpty);
    },
  );

  test(
    'updates version query token and serves fresh content after file update',
    () async {
      final server = LocalGeoJsonServer();
      addTearDown(server.dispose);

      final file = File('${tempDir.path}/bike_spots_corrals.geojson');
      await file.writeAsString('{"v":1}', flush: true);
      final first = await server.resolveFileUri(
        file.uri.toString(),
        forceLoopback: true,
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));
      await file.writeAsString('{"v":2,"extra":true}', flush: true);
      final second = await server.resolveFileUri(
        file.uri.toString(),
        forceLoopback: true,
      );

      expect(second, isNot(first));

      final client = HttpClient();
      addTearDown(client.close);
      final response = await (await client.getUrl(Uri.parse(second))).close();
      expect(response.statusCode, HttpStatus.ok);
      expect(await utf8.decodeStream(response), '{"v":2,"extra":true}');
    },
  );

  test(
    'rejects unregistered paths with 404 and unsupported methods with 405',
    () async {
      final server = LocalGeoJsonServer();
      addTearDown(server.dispose);

      final file = File('${tempDir.path}/bike_spots.geojson');
      await file.writeAsString('{}', flush: true);
      final resolvedUri = Uri.parse(
        await server.resolveFileUri(file.uri.toString(), forceLoopback: true),
      );

      final client = HttpClient();
      addTearDown(client.close);

      final missingResp = await (await client.getUrl(
        resolvedUri.replace(path: '/etc/passwd'),
      )).close();
      expect(missingResp.statusCode, HttpStatus.notFound);

      final postResp = await (await client.postUrl(resolvedUri)).close();
      expect(postResp.statusCode, HttpStatus.methodNotAllowed);
    },
  );

  test(
    'passes through non-file URIs and non-Android file URIs, and closes cleanly',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final server = LocalGeoJsonServer();
      try {
        expect(
          await server.resolveFileUri('https://example.com/spots.geojson'),
          'https://example.com/spots.geojson',
        );

        final file = File('${tempDir.path}/spots.geojson');
        await file.writeAsString('{}', flush: true);
        expect(
          await server.resolveFileUri(file.uri.toString()),
          file.uri.toString(),
        );

        final loopbackUrl = await server.resolveFileUri(
          file.uri.toString(),
          forceLoopback: true,
        );
        await server.dispose();

        final client = HttpClient();
        addTearDown(client.close);
        await expectLater(
          client.getUrl(Uri.parse(loopbackUrl)),
          throwsA(isA<SocketException>()),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
