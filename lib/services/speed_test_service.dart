import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Result of a single active network throughput and ping latency probe (`PB15`).
class SpeedTestResult {
  /// Measured HTTP download throughput in Mbps (`0.0` if offline or timed out).
  final double downloadMbps;

  /// Measured HTTP round-trip ping latency in milliseconds (`null` if offline or timed out).
  final int? latencyMs;

  /// Whether the probe timed out or encountered an offline network state.
  final bool timedOut;

  const SpeedTestResult({
    required this.downloadMbps,
    this.latencyMs,
    this.timedOut = false,
  });

  factory SpeedTestResult.offline() {
    return const SpeedTestResult(
      downloadMbps: 0.0,
      latencyMs: null,
      timedOut: true,
    );
  }

  @override
  String toString() =>
      'SpeedTestResult(download: ${downloadMbps.toStringAsFixed(2)} Mbps, '
      'ping: ${latencyMs ?? "-"} ms, timedOut: $timedOut)';
}

/// Service that measures active internet throughput (`downloadMbps`) and
/// round-trip ping latency (`latencyMs`) during a room telemetry scan (`PB15`).
///
/// Strictly adheres to the Offline-First architecture rule:
/// - Enforces a strict 3-second timeout so dead-zone scans never hang.
/// - Never throws an unhandled exception when offline; gracefully returns
///   `downloadMbps: 0.0` and `latencyMs: null` so SQLite caching proceeds.
class SpeedTestService {
  static const String _pingUrl = 'https://speed.cloudflare.com/__down?bytes=0';
  static const String _downloadUrl =
      'https://speed.cloudflare.com/__down?bytes=500000';

  static const Duration _pingTimeout = Duration(seconds: 2);
  static const Duration _downloadTimeout = Duration(seconds: 3);

  /// Executes a combined ping + 500 KB HTTP download probe.
  Future<SpeedTestResult> runSpeedProbe() async {
    final client = HttpClient()..connectionTimeout = _pingTimeout;

    try {
      // 1. Measure round-trip HTTP ping latency (ms)
      final int? latencyMs = await _measurePingMs(client);
      if (latencyMs == null) {
        return SpeedTestResult.offline();
      }

      // 2. Measure HTTP download speed (Mbps) over a ~500 KB payload
      final double downloadMbps = await _measureDownloadMbps(client);

      return SpeedTestResult(
        downloadMbps: double.parse(downloadMbps.toStringAsFixed(2)),
        latencyMs: latencyMs,
        timedOut: downloadMbps <= 0.0,
      );
    } catch (e) {
      debugPrint('SpeedTestService: probe fallback to offline (0 Mbps) – $e');
      return SpeedTestResult.offline();
    } finally {
      client.close(force: true);
    }
  }

  Future<int?> _measurePingMs(HttpClient client) async {
    final stopwatch = Stopwatch()..start();
    try {
      final request = await client
          .getUrl(Uri.parse(_pingUrl))
          .timeout(_pingTimeout);
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(_pingTimeout);
      await response.drain<void>().timeout(_pingTimeout);
      stopwatch.stop();

      if (response.statusCode >= 200 && response.statusCode < 400) {
        return stopwatch.elapsedMilliseconds;
      }
      return null;
    } catch (_) {
      stopwatch.stop();
      return null;
    }
  }

  Future<double> _measureDownloadMbps(HttpClient client) async {
    int bytesReceived = 0;
    final stopwatch = Stopwatch()..start();

    try {
      final request = await client
          .getUrl(Uri.parse(_downloadUrl))
          .timeout(_downloadTimeout);
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(_downloadTimeout);

      if (response.statusCode < 200 || response.statusCode >= 400) {
        return 0.0;
      }

      final completer = Completer<void>();
      final sub = response.listen(
        (chunk) {
          bytesReceived += chunk.length;
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete();
        },
        onError: (Object err) {
          if (!completer.isCompleted) completer.completeError(err);
        },
        cancelOnError: true,
      );

      try {
        await completer.future.timeout(_downloadTimeout);
      } on TimeoutException {
        await sub.cancel();
      }
    } catch (_) {
      // If interrupted after partial bytes arrived, still compute throughput below
    } finally {
      stopwatch.stop();
    }

    final elapsedSeconds = stopwatch.elapsedMicroseconds / 1000000.0;
    if (bytesReceived <= 0 || elapsedSeconds <= 0.0) {
      return 0.0;
    }

    // downloadMbps = (bytes * 8) / (elapsedSeconds * 1,000,000)
    return (bytesReceived * 8.0) / (elapsedSeconds * 1000000.0);
  }
}
