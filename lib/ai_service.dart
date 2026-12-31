import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:ethio_tutor/utils/temp_file_cleanup.dart';
import 'services/addis_client.dart';

/// AIService is a thin wrapper around the Addis AI HTTP API.
///
/// Notes:
/// - This class is test-friendly: you may provide your own [http.Client]
///   and a custom [tempDirGetter] for TTS file placement.
class AIService {
  /// Maximum time to wait for a single HTTP call before giving up, so a hung
  /// connection can never leave the UI spinning indefinitely.
  static const Duration _requestTimeout = Duration(seconds: 30);

  final String apiKey;
  final String baseUrl;
  final http.Client client;
  final Future<Directory> Function() tempDirGetter;

  /// Optional runtime key provider (e.g. a key the user entered and stored in
  /// SharedPreferences). When it returns a non-empty value it takes precedence
  /// over [apiKey], which comes from the bundled `.env`.
  final Future<String?> Function()? apiKeyProvider;

  /// Optional runtime base-URL provider. When it returns a non-empty value it
  /// takes precedence over [baseUrl], which comes from the bundled `.env`.
  final Future<String?> Function()? baseUrlProvider;

  /// Single typed client every Addis request flows through.
  late final AddisClient _addis = AddisClient(
    baseUrlResolver: _effectiveBaseUrl,
    apiKeyProvider: _effectiveApiKey,
    client: client,
    timeout: _requestTimeout,
  );

  AIService({
    required this.apiKey,
    this.baseUrl = 'https://api.addisassistant.com/api/v1',
    http.Client? client,
    Future<Directory> Function()? tempDirGetter,
    this.apiKeyProvider,
    this.baseUrlProvider,
  })  : client = client ?? http.Client(),
        tempDirGetter = tempDirGetter ?? getTemporaryDirectory;

  /// Resolve the API key to use for a request: a user-configured key first,
  /// falling back to the value loaded from the environment.
  Future<String> _effectiveApiKey() async {
    final runtimeKey = await apiKeyProvider?.call();
    if (runtimeKey != null && runtimeKey.trim().isNotEmpty) {
      return runtimeKey.trim();
    }
    return apiKey;
  }

  /// Resolve the base URL to use for a request: a user-configured value first,
  /// falling back to the value loaded from the environment. Trailing slashes
  /// are stripped so request paths never contain a double slash.
  Future<String> _effectiveBaseUrl() async {
    final runtimeUrl = await baseUrlProvider?.call();
    final raw = (runtimeUrl != null && runtimeUrl.trim().isNotEmpty)
        ? runtimeUrl.trim()
        : baseUrl;
    return raw.replaceAll(RegExp(r'/+$'), '');
  }

  // 1. Send text or voice to AI and get a text response
  Future<String> getAIResponse(String text, String lang) async {
    final response = await _addis.postJson('chat_generate', {
      'prompt': 'You are a language tutor. Correct my mistakes. $text',
      'target_language': lang,
    });

    if (response.statusCode == 200) {
      try {
        final body = jsonDecode(response.body);
        if (body is Map && body.containsKey('response')) {
          return body['response'] ?? 'Sorry, no response received';
        }
        // Fallback: if API returns a plain string or different shape
        return body.toString();
      } catch (e) {
        // Not JSON — return raw body
        return response.body;
      }
    } else {
      // Include body in exception for easier debugging during development
      throw Exception(
          'Failed to get AI response: ${response.statusCode} ${response.body}');
    }
  }

  // 1.5. Speech-to-Text: Convert recorded audio to text
  Future<String> speechToText(String audioPath, String lang) async {
    final file = File(audioPath);

    if (!await file.exists()) {
      throw Exception('Audio file not found: $audioPath');
    }

    final request = await _addis.multipartRequest('stt');
    request.fields['language'] = lang;
    request.files.add(await http.MultipartFile.fromPath('audio', audioPath));

    final response = await _addis.sendMultipart(request);

    if (response.statusCode == 200) {
      try {
        final body = jsonDecode(response.body);
        if (body is Map && body.containsKey('transcription')) {
          return body['transcription'] ?? 'Could not transcribe audio';
        }
        // Alternative field names the API might use
        if (body is Map && body.containsKey('text')) {
          return body['text'] ?? 'Could not transcribe audio';
        }
        return body.toString();
      } catch (e) {
        // Not JSON — return raw body
        return response.body;
      }
    } else {
      throw Exception(
          'Failed to transcribe audio: ${response.statusCode} ${response.body}');
    }
  }

  // 2. Convert AI Text response to Audio (TTS)
  Future<File> textToSpeech(String text, String lang) async {
    final response =
        await _addis.postJson('audio', {'text': text, 'language': lang});

    if (response.statusCode == 200) {
      final bytes = response.bodyBytes;
      final directory = await tempDirGetter();
      final extension = _audioExtensionFor(response.headers['content-type']);
      final file = File(
        '${directory.path}/ai_voice_${DateTime.now().millisecondsSinceEpoch}.$extension',
      );
      final savedFile = await file.writeAsBytes(bytes);
      // Fire-and-forget: clean old temp files to avoid accumulation.
      Future.microtask(() => cleanOldTempFiles(directory));
      return savedFile;
    } else {
      throw Exception(
          'Failed to convert text to speech: ${response.statusCode} ${response.body}');
    }
  }

  /// Pick a file extension matching the audio content type returned by the API.
  static String _audioExtensionFor(String? contentType) {
    final type = (contentType ?? '').toLowerCase();
    if (type.contains('wav')) return 'wav';
    if (type.contains('ogg')) return 'ogg';
    if (type.contains('aac')) return 'aac';
    return 'mp3';
  }
}
