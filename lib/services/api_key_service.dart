import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

/// Simple service to manage Addis AI API key
class ApiKeyService {
  static const String _apiKeyKey = 'addis_ai_api_key';
  static const String _baseUrlKey = 'addis_ai_base_url';
  static const String _defaultBaseUrl = 'https://api.addisassistant.com/api/v1';

  /// Check if API key is configured
  static Future<bool> hasApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getString(_apiKeyKey);
    return key != null && key.isNotEmpty;
  }

  /// Get stored API key
  static Future<String?> getApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_apiKeyKey);
  }

  /// Get base URL
  static Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_baseUrlKey) ?? _defaultBaseUrl;
  }

  /// Save API key
  static Future<void> saveApiKey(String apiKey, {String? baseUrl}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_apiKeyKey, apiKey.trim());
    if (baseUrl != null && baseUrl.isNotEmpty) {
      await prefs.setString(_baseUrlKey, baseUrl.trim());
    }
  }

  /// Remove API key
  static Future<void> removeApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_apiKeyKey);
  }

  /// Validate API key by making a test request
  static Future<ApiKeyValidationResult> validateApiKey(
    String apiKey, {
    String? baseUrl,
  }) async {
    final url = baseUrl ?? _defaultBaseUrl;
    
    if (apiKey.trim().isEmpty) {
      return ApiKeyValidationResult(
        isValid: false,
        message: 'Please enter an API key',
      );
    }
    
    if (apiKey.trim().length < 20) {
      return ApiKeyValidationResult(
        isValid: false,
        message: 'API key seems too short. Please check and try again.',
      );
    }
    
    try {
      // Test with a simple chat request
      final uri = Uri.parse('$url/chat_generate');
      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'X-API-Key': apiKey.trim(),
        },
        body: jsonEncode({
          'prompt': 'Test',
          'target_language': 'am',
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return ApiKeyValidationResult(
          isValid: true,
          message: 'API key is valid and working!',
        );
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        return ApiKeyValidationResult(
          isValid: false,
          message: 'Invalid API key. Please check your key at addisassistant.com and try again.',
        );
      } else if (response.statusCode == 429) {
        return ApiKeyValidationResult(
          isValid: false,
          message: 'API rate limit exceeded. Please try again in a few minutes.',
        );
      } else {
        return ApiKeyValidationResult(
          isValid: false,
          message: 'API error (${response.statusCode}). Please try again later.',
        );
      }
    } on http.ClientException catch (_) {
      return ApiKeyValidationResult(
        isValid: false,
        message: 'No internet connection. Please check your network and try again.',
      );
    } catch (e) {
      if (e.toString().contains('TimeoutException')) {
        return ApiKeyValidationResult(
          isValid: false,
          message: 'Connection timeout. Please check your internet and try again.',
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
