import 'dart:convert';
import 'package:http/http.dart' as http;

/// The single typed entry point for the Addis AI HTTP API.
///
/// Centralises base-URL/API-key resolution, the request headers, and the
/// timeout so every Addis request (AI chat, TTS, STT, key validation) flows
/// through one place. Transport is injectable via [http.Client], which keeps
/// the whole surface testable with `package:http/testing.dart`'s `MockClient`.
class AddisClient {
  static const String defaultBaseUrl = 'https://api.addisassistant.com/api/v1';
  static const Duration defaultTimeout = Duration(seconds: 30);

  final http.Client _client;
  final Future<String> Function() baseUrlResolver;
  final Future<String> Function() apiKeyProvider;
  final Duration timeout;

  AddisClient({
    required this.baseUrlResolver,
    required this.apiKeyProvider,
    http.Client? client,
    this.timeout = defaultTimeout,
  }) : _client = client ?? http.Client();

  /// Build the absolute URI for [path], normalising trailing slashes so the
  /// path never contains a double slash.
  Future<Uri> resolveUri(String path) async {
    final base = (await baseUrlResolver()).replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base/$path');
  }

  /// POST a JSON [body] to [path] and return the raw response.
  ///
  /// Callers map the status code: happy paths read the body, error paths shape
  /// a message. A hung connection is bounded by [timeout].
  Future<http.Response> postJson(
    String path,
    Map<String, dynamic> body, {
    Duration? timeout,
  }) async {
    final uri = await resolveUri(path);
    final key = await apiKeyProvider();
    return _client
        .post(
          uri,
          headers: {'Content-Type': 'application/json', 'X-API-Key': key},
          body: jsonEncode(body),
        )
        .timeout(timeout ?? this.timeout);
  }

  /// Build a multipart request targeting [path] with the API-key header set,
  /// so callers only add their fields/files before [sendMultipart].
  Future<http.MultipartRequest> multipartRequest(String path) async {
    final uri = await resolveUri(path);
    final request = http.MultipartRequest('POST', uri);
    request.headers['X-API-Key'] = await apiKeyProvider();
    return request;
  }

  /// Send a prepared multipart request (used for audio uploads).
  Future<http.Response> sendMultipart(
    http.MultipartRequest request, {
    Duration? timeout,
  }) async {
    final bound = timeout ?? this.timeout;
    final streamed = await _client.send(request).timeout(bound);
    return http.Response.fromStream(streamed).timeout(bound);
  }
}
