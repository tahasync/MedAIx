/// Thin HTTP wrapper over the MedAIx API.
///
/// Service health, report upload (Sprint 1), and simplification, report
/// history, and patient profile (Sprint 2).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../features/profile/data/profile_repository.dart';
import 'api_models.dart';

export 'api_models.dart';

/// Raised for any non-success response.
///
/// [message] is already user-safe plain language — callers must not surface
/// [error] (the raw cause) directly in the UI (§1, §5).
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.error});

  final String message;
  final int? statusCode;
  final Object? error;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiClient {
  ApiClient({
    required this.baseUrl,
    http.Client? client,
    this.accessToken,
    this.onOfflineChanged,
    this.onRetryingChanged,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  /// Current Firebase ID token, read at request time so a refresh is picked up.
  final String? Function()? accessToken;

  /// Reports logical request outcomes so the shell can show shared status.
  final void Function(bool offline)? onOfflineChanged;
  final void Function(bool retrying)? onRetryingChanged;

  void _requestSucceeded() {
    onOfflineChanged?.call(false);
    onRetryingChanged?.call(false);
  }

  void _requestFailed(ApiException error) {
    onRetryingChanged?.call(false);
    final message = error.message.toLowerCase();
    final transportCause =
        error.error is TimeoutException ||
        error.error is SocketException ||
        error.error is http.ClientException ||
        error.error is HttpException;
    final transportFailure =
        error.statusCode == null &&
        (transportCause ||
            message.contains('could not reach') ||
            message.contains('connection was interrupted') ||
            message.contains('too long to respond') ||
            message.contains('took too long'));
    if (transportFailure) onOfflineChanged?.call(true);
  }

  ApiException _transportError(String message, [Object? cause]) {
    final error = ApiException(message, error: cause);
    _requestFailed(error);
    return error;
  }

  Map<String, String> _authorized(Map<String, String> headers) {
    final token = accessToken?.call();
    if (token == null || token.isEmpty) return headers;
    return {...headers, 'Authorization': 'Bearer $token'};
  }

  /// Timeout for a single connectivity attempt.
  ///
  /// Overridable at build time:
  /// `flutter run --dart-define=API_HEALTH_TIMEOUT=30`
  ///
  /// The default is 30s rather than a tight budget because the API may be
  /// hosted on Render's free tier, which spins the instance down after ~15
  /// idle minutes. The first request after a wake has to boot Python and load
  /// FastAPI before it can answer, and a short timeout would report that
  /// perfectly healthy backend as unreachable. This is still bounded: a dead
  /// host fails fast on connection refused, and this deadline only governs how
  /// long we wait on a *slow* one.
  static const Duration _healthTimeout = Duration(
    seconds: int.fromEnvironment('API_HEALTH_TIMEOUT', defaultValue: 30),
  );

  /// Extra attempts after a transient failure.
  ///
  /// A cold Render instance answers with a slow/5xx response rather than a
  /// clean error, so a single failed probe says nothing about whether the
  /// backend is reachable. Retrying absorbs the wake-up without making the
  /// user press "Try again" by hand — which matters because the person who
  /// taps that button usually cannot tell a sleeping instance from a broken
  /// deployment.
  static const int _healthAttempts = int.fromEnvironment(
    'API_HEALTH_ATTEMPTS',
    defaultValue: 3,
  );

  /// Pause between attempts. Long enough not to hammer a booting instance,
  /// short enough that the total stays tolerable.
  static const Duration _retryDelay = Duration(seconds: 2);

  /// Status codes worth retrying: Render's edge returns 502/503 while an
  /// instance is booting. A 4xx is a real answer and is surfaced immediately.
  static bool _isRetryableStatus(int? statusCode) =>
      statusCode == null || statusCode >= 500;

  /// An upload is not safe to repeat after a timeout or connection reset: the
  /// server may have stored it before the response was lost. Only retry the
  /// gateway's explicit cold-start responses, which arrive before the API
  /// handles the request.
  static bool _isUploadRetryableStatus(int? statusCode) =>
      statusCode == 502 || statusCode == 503;

  /// Total attempts for `/upload-report`, delay between them.
  ///
  /// Mirrors [_healthAttempts]/[_retryDelay] so the report flow survives a cold
  /// Render instance the same way the connectivity probe does. Without this,
  /// the very first upload after the free-tier instance sleeps hits the edge's
  /// bare 502/503 (no FastAPI body) and fails permanently until the user taps
  /// "Try again" by hand — which they cannot distinguish from a broken deploy.
  ///
  /// Retrying a POST is safe here: that edge 5xx is returned *before* the
  /// endpoint runs, so a retry cannot create a duplicate report.
  static const int _uploadAttempts = int.fromEnvironment(
    'API_UPLOAD_ATTEMPTS',
    defaultValue: 3,
  );
  static const Duration _uploadRetryDelay = Duration(seconds: 3);

  /// `GET /health`. Returns true when the API answers `{"status":"ok"}`.
  ///
  /// Retries a transient failure (timeout, connection reset, 5xx) up to
  /// [_healthAttempts] times so a sleeping free-tier instance has a chance to
  /// wake, then throws [ApiException] with recoverable wording on network
  /// failure — the caller's Error state shows "Try again", never this string.
  ///
  /// A 4xx is not retried: the service answered, and it answered "no".
  Future<bool> checkHealth() async {
    for (var attempt = 1; ; attempt++) {
      try {
        final result = await _attemptHealth();
        _requestSucceeded();
        return result;
      } on ApiException catch (error) {
        final isLast = attempt >= _healthAttempts;
        if (isLast || !_isRetryableStatus(error.statusCode)) {
          _requestFailed(error);
          rethrow;
        }
        onRetryingChanged?.call(true);
        await Future<void>.delayed(_retryDelay);
      }
    }
  }

  /// One health request. Every failure mode maps to [ApiException] so callers
  /// need exactly one `catch`. The `http` package surfaces a refused/reset
  /// connection as [http.ClientException], not a raw [SocketException], and an
  /// expired deadline as [TimeoutException]; both must be handled or the
  /// Loading state never resolves.
  Future<bool> _attemptHealth() async {
    try {
      final response = await _client
          .get(Uri.parse('$baseUrl/health'))
          .timeout(_healthTimeout);

      if (response.statusCode != 200) {
        throw ApiException(
          'The health check did not succeed.',
          statusCode: response.statusCode,
        );
      }

      return response.body.contains('"ok"');
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('The MedAIx service took too long to respond.');
    } on SocketException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on http.ClientException catch (error) {
      // Covers connection refused/reset and TLS failures, which the client
      // wraps rather than delivering as SocketException.
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on HttpException catch (error) {
      throw ApiException(
        'The connection to MedAIx was interrupted.',
        error: error,
      );
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  void dispose() => _client.close();

  // ---- Sprint 1: report upload ----

  /// `POST /upload-report`. Returns the extracted text and Tesseract's
  /// confidence in that read.
  ///
  /// [timeout] is long by default: OCR runs synchronously on the server and a
  /// phone photo takes a few seconds to preprocess plus read. The API's own
  /// 30s health budget is not enough headroom for a cold Render instance
  /// booting *and* running OCR, so this gets its own, longer deadline.
  ///
  /// Errors are mapped to user-safe [ApiException]s. The server's `detail`
  /// strings are already written for display (see `main.py`), so they are
  /// surfaced as-is; only transport and format failures get generic wording,
  /// and the raw exception is never shown (§1, §5).
  Future<OcrUploadResult> uploadReport(
    String filePath, {
    String language = 'english',
    String? uploadId,
    Duration timeout = const Duration(seconds: 90),
  }) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final result = await _attemptUpload(
          filePath,
          language: language,
          uploadId: uploadId,
          timeout: timeout,
        );
        _requestSucceeded();
        return result;
      } on ApiException catch (error) {
        final isLast = attempt >= _uploadAttempts;
        if (isLast || !_isUploadRetryableStatus(error.statusCode)) {
          _requestFailed(error);
          rethrow;
        }
        onRetryingChanged?.call(true);
        await Future<void>.delayed(_uploadRetryDelay);
      }
    }
  }

  /// One upload attempt. A [http.MultipartRequest] body is a single-use
  /// stream, so this rebuilds the request (and re-reads the file) on every
  /// call — the retry loop in [uploadReport] cannot reuse the same object.
  Future<OcrUploadResult> _attemptUpload(
    String filePath, {
    required String language,
    String? uploadId,
    required Duration timeout,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/upload-report'),
    );
    request.fields['language'] = language;
    if (uploadId != null && uploadId.isNotEmpty) {
      request.fields['upload_id'] = uploadId;
    }
    request.headers.addAll(_authorized({}));

    final file = await File(filePath).readAsBytes();
    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        file,
        filename: filePath.split(RegExp(r'[/\\]')).last,
      ),
    );

    try {
      // Streamed rather than .send() so the deadline covers the whole exchange,
      // including the slow upload on a weak connection.
      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(
        streamed,
      ).timeout(timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return OcrUploadResult.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
      }

      throw ApiException(
        _detailFrom(response),
        statusCode: response.statusCode,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        'Reading your report took too long. Please try again — '
        'your file has not been lost.',
      );
    } on SocketException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on http.ClientException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on HttpException catch (error) {
      throw ApiException(
        'The connection to MedAIx was interrupted.',
        error: error,
      );
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  // ---- Sprint 2: simplify + report history ----

  /// `POST /simplify-report`. Returns the plain-language simplification of a
  /// stored report, plus how many medical terms were reworded.
  ///
  /// Retried on transport failures and 5xx like [uploadReport], so a sleeping
  /// free-tier instance does not surface as a permanent error. Safe because
  /// the endpoint is idempotent: a second call returns the stored text.
  ///
  /// Errors are mapped to user-safe [ApiException]s; the server's `detail`
  /// strings are already written for display.
  Future<SimplifyResult> simplifyReport(
    int reportId, {
    Duration timeout = const Duration(seconds: 30),
  }) => _withRetry(() => _attemptSimplify(reportId, timeout: timeout));

  /// Run [attempt] up to [_uploadAttempts] times, pausing [_uploadRetryDelay]
  /// between tries. 4xx answers are final and rethrown immediately.
  Future<T> _withRetry<T>(Future<T> Function() attempt) async {
    for (var tries = 1; ; tries++) {
      try {
        final result = await attempt();
        _requestSucceeded();
        return result;
      } on ApiException catch (error) {
        final isLast = tries >= _uploadAttempts;
        if (isLast || !_isRetryableStatus(error.statusCode)) {
          _requestFailed(error);
          rethrow;
        }
        onRetryingChanged?.call(true);
        await Future<void>.delayed(_uploadRetryDelay);
      }
    }
  }

  Future<SimplifyResult> _attemptSimplify(
    int reportId, {
    required Duration timeout,
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/simplify-report'),
            headers: _authorized({'Content-Type': 'application/json'}),
            body: jsonEncode({'report_id': reportId}),
          )
          .timeout(timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return SimplifyResult.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
      }

      throw ApiException(
        _detailFrom(response),
        statusCode: response.statusCode,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        'Simplifying your report took too long. Please try again — '
        'your file has not been lost.',
      );
    } on SocketException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on http.ClientException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on HttpException catch (error) {
      throw ApiException(
        'The connection to MedAIx was interrupted.',
        error: error,
      );
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  /// `GET /reports`. Lists stored reports newest first for the history screen.
  /// Retried like [simplifyReport]; a read has no side effects.
  Future<List<ReportSummary>> fetchReports({
    Duration timeout = const Duration(seconds: 30),
  }) => _withRetry(() => _attemptFetchReports(timeout: timeout));

  Future<List<ReportSummary>> _attemptFetchReports({
    required Duration timeout,
  }) async {
    try {
      final response = await _client
          .get(Uri.parse('$baseUrl/reports'), headers: _authorized({}))
          .timeout(timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final List<dynamic> body = jsonDecode(response.body) as List<dynamic>;
        return body
            .map((json) => ReportSummary.fromJson(json as Map<String, dynamic>))
            .toList();
      }

      throw ApiException(
        _detailFrom(response),
        statusCode: response.statusCode,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(
        'Loading your reports took too long. Please try again.',
      );
    } on SocketException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on http.ClientException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on HttpException catch (error) {
      throw ApiException(
        'The connection to MedAIx was interrupted.',
        error: error,
      );
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  /// Pull the server's `detail` out of an error body, falling back to a
  /// status-appropriate message when the body is not the expected shape.
  ///
  /// Never surfaces a raw status code: 422 means something different depending
  /// on why it failed, and "422" tells a user nothing actionable.
  String _detailFrom(
    http.Response response, {
    String fallback =
        'Something went wrong while reading your report. Please try again.',
  }) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic> && body['detail'] is String) {
        return body['detail'] as String;
      }
    } on FormatException {
      // Fall through to the generic message below.
    }

    return switch (response.statusCode) {
      413 =>
        'That file is too large to upload. Try a photo of just the report.',
      415 => 'That file type is not supported. Upload a JPEG, PNG, or PDF.',
      422 => 'We could not read that report. Try a clearer photo.',
      401 => 'Please sign in to continue.',
      503 => 'Report scanning is busy right now. Please try again shortly.',
      _ => fallback,
    };
  }

  // ---- Profile ----

  Future<PatientProfile> fetchProfile({
    Duration timeout = const Duration(seconds: 30),
  }) async {
    return _profileResult(
      () => _client
          .get(Uri.parse('$baseUrl/profile'), headers: _authorized({}))
          .timeout(timeout),
      fallback: 'Could not load your profile. Please try again.',
    );
  }

  Future<PatientProfile> saveProfile({
    required String name,
    required int age,
    required double weight,
    required double height,
    required String sex,
    required String conditions,
    required String medications,
    required String allergies,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    return _profileResult(
      () => _client
          .put(
            Uri.parse('$baseUrl/profile'),
            headers: _authorized({'Content-Type': 'application/json'}),
            body: jsonEncode({
              'name': name,
              'age': age,
              'weight': weight,
              'height': height,
              'sex': sex,
              'conditions': conditions,
              'medications': medications,
              'allergies': allergies,
            }),
          )
          .timeout(timeout),
      fallback: 'Could not save your profile. Please try again.',
    );
  }

  Future<void> deleteProfile({
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      final response = await _client
          .delete(Uri.parse('$baseUrl/profile'), headers: _authorized({}))
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        _requestSucceeded();
        return;
      }
      throw ApiException(
        _detailFrom(
          response,
          fallback: 'Could not delete your profile. Please try again.',
        ),
        statusCode: response.statusCode,
      );
    } on ApiException catch (error) {
      _requestFailed(error);
      rethrow;
    } on TimeoutException {
      throw _transportError(
        'Deleting your profile took too long. Please try again.',
      );
    } on SocketException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on http.ClientException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on HttpException catch (error) {
      throw _transportError('The connection to MedAIx was interrupted.', error);
    }
  }

  /// Deletes the signed-in user's API data and account row. The caller must
  /// reauthenticate with Firebase first, then delete the Firebase identity.
  Future<void> deleteAccount({
    Duration timeout = const Duration(seconds: 30),
  }) async {
    try {
      final response = await _client
          .delete(Uri.parse('$baseUrl/account'), headers: _authorized({}))
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        _requestSucceeded();
        return;
      }
      throw ApiException(
        _detailFrom(
          response,
          fallback: 'Could not delete your account. Please try again.',
        ),
        statusCode: response.statusCode,
      );
    } on ApiException catch (error) {
      _requestFailed(error);
      rethrow;
    } on TimeoutException {
      throw _transportError(
        'Deleting your account took too long. Please try again.',
      );
    } on SocketException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on http.ClientException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on HttpException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    }
  }

  Future<PatientProfile> _profileResult(
    Future<http.Response> Function() send, {
    required String fallback,
  }) async {
    try {
      final response = await send();
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final profile = PatientProfile.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>,
        );
        _requestSucceeded();
        return profile;
      }
      throw ApiException(
        _detailFrom(response, fallback: fallback),
        statusCode: response.statusCode,
      );
    } on ApiException catch (error) {
      _requestFailed(error);
      rethrow;
    } on TimeoutException {
      throw _transportError(fallback);
    } on SocketException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on http.ClientException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on HttpException catch (error) {
      throw _transportError('The connection to MedAIx was interrupted.', error);
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  // ---- Generic authenticated reads ----

  /// `GET <path>` returning a JSON object. Retried like the other reads.
  ///
  /// [fallback] is the message shown when the server gives no `detail` and
  /// on timeout; it must tell the user what did not load, not what failed.
  Future<Map<String, dynamic>> getJson(
    String path, {
    required String fallback,
    Duration timeout = const Duration(seconds: 30),
  }) => _withRetry(
    () => _attemptGetJson(path, fallback: fallback, timeout: timeout),
  );

  Future<Map<String, dynamic>> _attemptGetJson(
    String path, {
    required String fallback,
    required Duration timeout,
  }) async {
    try {
      final response = await _client
          .get(Uri.parse('$baseUrl$path'), headers: _authorized({}))
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) return body;
        throw const FormatException('Expected a JSON object.');
      }
      throw ApiException(
        _detailFrom(response, fallback: fallback),
        statusCode: response.statusCode,
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(fallback);
    } on SocketException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on http.ClientException catch (error) {
      throw ApiException('Could not reach the MedAIx service.', error: error);
    } on HttpException catch (error) {
      throw ApiException(
        'The connection to MedAIx was interrupted.',
        error: error,
      );
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  /// `GET /risk-trends`: the rule-based trend analysis across every stored
  /// report. The caller maps the JSON onto domain models.
  Future<Map<String, dynamic>> fetchRiskTrends({
    Duration timeout = const Duration(seconds: 30),
  }) => getJson(
    '/risk-trends',
    fallback: 'Could not load your trends. Please try again.',
    timeout: timeout,
  );

  /// `GET /wellness/log` for the phone's local calendar day.
  Future<Map<String, dynamic>> fetchWellnessDay({
    required DateTime day,
    required int timezoneOffsetMinutes,
    Duration timeout = const Duration(seconds: 30),
  }) {
    final String localDate =
        '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    return getJson(
      '/wellness/log?day=$localDate&timezone_offset_minutes=$timezoneOffsetMinutes',
      fallback: 'Could not load today’s habit log. Please try again.',
      timeout: timeout,
    );
  }

  /// `GET /wellness/week` for seven local calendar days, oldest first.
  Future<Map<String, dynamic>> fetchWellnessWeek({
    required DateTime end,
    required int timezoneOffsetMinutes,
    Duration timeout = const Duration(seconds: 30),
  }) {
    final String localDate =
        '${end.year.toString().padLeft(4, '0')}-'
        '${end.month.toString().padLeft(2, '0')}-'
        '${end.day.toString().padLeft(2, '0')}';
    return getJson(
      '/wellness/week?end=$localDate&timezone_offset_minutes=$timezoneOffsetMinutes',
      fallback: 'Could not load this week’s habit log. Please try again.',
      timeout: timeout,
    );
  }

  /// `POST /wellness/log`. Entries carry a client id so an offline replay is
  /// safe even if the server saved a request whose response was lost.
  Future<Map<String, dynamic>> createWellnessLog(
    Map<String, Object?> entry, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    const String fallback =
        'Could not save this habit entry. Please try again.';
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/wellness/log'),
            headers: _authorized({'Content-Type': 'application/json'}),
            body: jsonEncode(entry),
          )
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) {
          _requestSucceeded();
          return body;
        }
        throw const FormatException('Expected a JSON object.');
      }
      throw ApiException(
        _detailFrom(response, fallback: fallback),
        statusCode: response.statusCode,
      );
    } on ApiException catch (error) {
      _requestFailed(error);
      rethrow;
    } on TimeoutException {
      throw _transportError(fallback);
    } on SocketException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on http.ClientException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on HttpException catch (error) {
      throw _transportError('The connection to MedAIx was interrupted.', error);
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  /// `DELETE /wellness/log/{clientId}` removes one synced entry.
  Future<Map<String, dynamic>> deleteWellnessLog({
    required String clientId,
    required int timezoneOffsetMinutes,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    const String fallback =
        'Could not undo this habit entry. Please try again.';
    try {
      final response = await _client
          .delete(
            Uri.parse(
              '$baseUrl/wellness/log/${Uri.encodeComponent(clientId)}'
              '?timezone_offset_minutes=$timezoneOffsetMinutes',
            ),
            headers: _authorized({}),
          )
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) {
          _requestSucceeded();
          return body;
        }
        throw const FormatException('Expected a JSON object.');
      }
      throw ApiException(
        _detailFrom(response, fallback: fallback),
        statusCode: response.statusCode,
      );
    } on ApiException catch (error) {
      _requestFailed(error);
      rethrow;
    } on TimeoutException catch (error) {
      throw _transportError(fallback, error);
    } on SocketException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on http.ClientException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on HttpException catch (error) {
      throw _transportError('The connection to MedAIx was interrupted.', error);
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  /// Replaces the current signed-in user's imported total for one local day.
  Future<Map<String, dynamic>> replaceImportedSteps({
    required String day,
    required int steps,
    required int timezoneOffsetMinutes,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    const String fallback = 'Could not sync imported steps. Please try again.';
    try {
      final response = await _client
          .put(
            Uri.parse(
              '$baseUrl/wellness/imported-steps/${Uri.encodeComponent(day)}',
            ),
            headers: _authorized({'Content-Type': 'application/json'}),
            body: jsonEncode(<String, int>{
              'steps': steps,
              'timezone_offset_minutes': timezoneOffsetMinutes,
            }),
          )
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) {
          _requestSucceeded();
          return body;
        }
        throw const FormatException('Expected a JSON object.');
      }
      throw ApiException(
        _detailFrom(response, fallback: fallback),
        statusCode: response.statusCode,
      );
    } on ApiException catch (error) {
      _requestFailed(error);
      rethrow;
    } on TimeoutException catch (error) {
      throw _transportError(fallback, error);
    } on SocketException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on http.ClientException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on HttpException catch (error) {
      throw _transportError('The connection to MedAIx was interrupted.', error);
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  /// Replaces the imported Health Connect sleep total for one local day.
  Future<Map<String, dynamic>> replaceImportedSleep({
    required String day,
    required int minutes,
    required String? source,
    required int timezoneOffsetMinutes,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    const String fallback = 'Could not sync imported sleep. Please try again.';
    try {
      final response = await _client
          .put(
            Uri.parse(
              '$baseUrl/wellness/imported-sleep/${Uri.encodeComponent(day)}',
            ),
            headers: _authorized({'Content-Type': 'application/json'}),
            body: jsonEncode(<String, Object?>{
              'minutes': minutes,
              'source': source,
              'timezone_offset_minutes': timezoneOffsetMinutes,
            }),
          )
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) {
          _requestSucceeded();
          return body;
        }
        throw const FormatException('Expected a JSON object.');
      }
      throw ApiException(
        _detailFrom(response, fallback: fallback),
        statusCode: response.statusCode,
      );
    } on ApiException catch (error) {
      _requestFailed(error);
      rethrow;
    } on TimeoutException catch (error) {
      throw _transportError(fallback, error);
    } on SocketException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on http.ClientException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on HttpException catch (error) {
      throw _transportError('The connection to MedAIx was interrupted.', error);
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }

  /// Deletes this account's Health Connect imported wellness entries.
  Future<Map<String, dynamic>> deleteImportedHealth({
    Duration timeout = const Duration(seconds: 30),
  }) => _deleteImportedHealth(
    path: '/wellness/imported-health',
    timeout: timeout,
  );

  /// Backward-compatible alias for existing step settings and callers.
  Future<Map<String, dynamic>> deleteImportedSteps({
    Duration timeout = const Duration(seconds: 30),
  }) =>
      _deleteImportedHealth(path: '/wellness/imported-steps', timeout: timeout);

  Future<Map<String, dynamic>> _deleteImportedHealth({
    required String path,
    required Duration timeout,
  }) async {
    const String fallback =
        'Could not delete imported Health Connect data. Please try again.';
    try {
      final response = await _client
          .delete(Uri.parse('$baseUrl$path'), headers: _authorized({}))
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Object? body = jsonDecode(response.body);
        if (body is Map<String, dynamic>) {
          _requestSucceeded();
          return body;
        }
        throw const FormatException('Expected a JSON object.');
      }
      throw ApiException(
        _detailFrom(response, fallback: fallback),
        statusCode: response.statusCode,
      );
    } on ApiException catch (error) {
      _requestFailed(error);
      rethrow;
    } on TimeoutException catch (error) {
      throw _transportError(fallback, error);
    } on SocketException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on http.ClientException catch (error) {
      throw _transportError('Could not reach the MedAIx service.', error);
    } on HttpException catch (error) {
      throw _transportError('The connection to MedAIx was interrupted.', error);
    } on FormatException catch (error) {
      throw ApiException(
        'The service returned an unexpected response.',
        error: error,
      );
    }
  }
}
