import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'addis_client.dart';

/// Manages the Addis AI API key and Base URL.
///
/// The API key is a secret, so it is kept in OS-level secure storage
/// (Android Keystore / iOS Keychain / WebCrypto) instead of plaintext
/// `SharedPreferences`. The non-secret Base URL override stays in preferences.
class ApiKeyService {
  /// Storage key for the API key. Used in secure storage and, for
  /// pre-migration installs, in preferences.
  static const String apiKeyKey = 'addis_ai_api_key';

  /// Storage key for the Base URL override in preferences.
  static const String baseUrlKey = 'addis_ai_base_url';

  static const String defaultBaseUrl = 'https://api.addisassistant.com/api/v1';

  static const FlutterSecureStorage _secure = FlutterSecureStorage();

  /// Check if API key is configured
  static Future<bool> hasApiKey() async {
    final key = await getApiKey();
    return key != null && key.isNotEmpty;
  }

  /// Get the stored API key, migrating a legacy plaintext value on first read.
  static Future<String?> getApiKey() async {
    final secureValue = await _secure.read(key: apiKeyKey);
    if (secureValue != null && secureValue.isNotEmpty) {
      return secureValue;
    }

    // One-time migration: earlier versions stored the key in plaintext prefs.
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(apiKeyKey);
    if (legacy != null && legacy.isNotEmpty) {
      await _secure.write(key: apiKeyKey, value: legacy);
      await prefs.remove(apiKeyKey);
      return legacy;
    }
    return secureValue;
  }

  /// Get base URL
  static Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(baseUrlKey) ?? defaultBaseUrl;
  }

  /// Validate a user-supplied Base URL.
  ///
  /// Returns `null` when [url] is acceptable, otherwise a user-facing error
  /// message. In release builds only `https` is accepted so the API key is
  /// never sent over cleartext; [allowInsecure] (defaults to [kDebugMode])
  /// permits a plain `http` endpoint during local development.
  static String? validateBaseUrl(String url, {bool allowInsecure = kDebugMode}) {
    final v = url.trim();
    if (v.isEmpty) return null;
    final uri = Uri.tryParse(v);
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return 'Enter a valid http(s) URL';
    }
    if (uri.scheme != 'https' && !allowInsecure) {
      return 'Only https:// URLs are allowed';
    }
    return null;
  }

  /// Save API key (into secure storage) and optionally a Base URL override.
  static Future<void> saveApiKey(String apiKey, {String? baseUrl}) async {
    await _secure.write(key: apiKeyKey, value: apiKey.trim());

    // Ensure no stale plaintext copy lingers in preferences.
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(apiKeyKey);

    if (baseUrl != null && baseUrl.trim().isNotEmpty) {
      await prefs.setString(baseUrlKey, baseUrl.trim());
    }
  }

  /// Remove API key and any stored base URL override
  static Future<void> removeApiKey() async {
    await _secure.delete(key: apiKeyKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(apiKeyKey);
    await prefs.remove(baseUrlKey);
  }

  /// Validate API key by making a test request.
  ///
  /// The request flows through [AddisClient]; both the transport ([client]) and
  /// the deadline ([timeout]) are injectable, which keeps the
  /// success/401/429/timeout branches testable with `MockClient`.
  static Future<ApiKeyValidationResult> validateApiKey(
    String apiKey, {
    String? baseUrl,
    http.Client? client,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final trimmed = apiKey.trim();

    if (trimmed.isEmpty) {
      return ApiKeyValidationResult(
        isValid: false,
        message: 'Please enter an API key',
      );
    }

    if (trimmed.length < 20) {
      return ApiKeyValidationResult(
        isValid: false,
        message: 'API key seems too short. Please check and try again.',
      );
    }

    final addis = AddisClient(
      baseUrlResolver: () async => baseUrl ?? defaultBaseUrl,
      apiKeyProvider: () async => trimmed,
      client: client,
      timeout: timeout,
    );

    try {
      // Test with a simple chat request
      final response = await addis.postJson('chat_generate', {
        'prompt': 'Test',
        'target_language': 'am',
      });

      if (response.statusCode == 200) {
        return ApiKeyValidationResult(
          isValid: true,
          message: 'API key is valid and working!',
        );
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        return ApiKeyValidationResult(
          isValid: false,
          message:
              'Invalid API key. Please check your key at addisassistant.com and try again.',
        );
      } else if (response.statusCode == 429) {
        return ApiKeyValidationResult(
          isValid: false,
          message:
              'API rate limit exceeded. Please try again in a few minutes.',
        );
      } else {
        return ApiKeyValidationResult(
          isValid: false,
          message:
              'API error (${response.statusCode}). Please try again later.',
        );
      }
    } on http.ClientException catch (_) {
      return ApiKeyValidationResult(
        isValid: false,
        message:
            'No internet connection. Please check your network and try again.',
      );
    } catch (e) {
      if (e.toString().contains('TimeoutException')) {
        return ApiKeyValidationResult(
          isValid: false,
          message:
              'Connection timeout. Please check your internet and try again.',
        );
      }
      return ApiKeyValidationResult(
        isValid: false,
        message: 'Connection error. Please check your internet and try again.',
      );
    }
  }
}

class ApiKeyValidationResult {
  final bool isValid;
  final String message;

  ApiKeyValidationResult({
    required this.isValid,
    required this.message,
  });
}
