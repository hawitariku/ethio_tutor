import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_key_service.dart';
import '../theme/app_colors.dart';

class ApiKeySetupScreen extends StatefulWidget {
  final bool isOnboarding;
  final VoidCallback? onComplete;

  const ApiKeySetupScreen({
    super.key,
    this.isOnboarding = false,
    this.onComplete,
  });

  @override
  State<ApiKeySetupScreen> createState() => _ApiKeySetupScreenState();
}

class _ApiKeySetupScreenState extends State<ApiKeySetupScreen> {
  final _apiKeyController = TextEditingController();
  final _baseUrlController =
      TextEditingController(text: ApiKeyService.defaultBaseUrl);
  final _formKey = GlobalKey<FormState>();
  bool _isValidating = false;
  String? _errorMessage;
  bool _showApiKey = false;

  @override
  void initState() {
    super.initState();
    _loadExistingKey();
  }

  Future<void> _loadExistingKey() async {
    final existingKey = await ApiKeyService.getApiKey();
    final existingBaseUrl = await ApiKeyService.getBaseUrl();
    if (!mounted) return;
    setState(() {
      if (existingKey != null) {
        _apiKeyController.text = existingKey;
      }
      _baseUrlController.text = existingBaseUrl;
    });
  }

  Future<void> _validateAndSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isValidating = true;
      _errorMessage = null;
    });

    try {
      // Strip any trailing slash so request URLs never contain a double slash.
      final entered =
          _baseUrlController.text.trim().replaceAll(RegExp(r'/+$'), '');
      final baseUrl = entered.isEmpty ? ApiKeyService.defaultBaseUrl : entered;
      final result = await ApiKeyService.validateApiKey(
        _apiKeyController.text.trim(),
        baseUrl: baseUrl,
      );

      if (!mounted) return;

      if (result.isValid) {
        await ApiKeyService.saveApiKey(_apiKeyController.text.trim(),
            baseUrl: baseUrl);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✅ ${result.message}'),
              backgroundColor: Colors.green,
            ),
          );

          // Navigate back or complete onboarding
          if (widget.onComplete != null) {
            widget.onComplete!();
          } else {
            Navigator.of(context).pop(true);
          }
        }
      } else {
        setState(() {
          _errorMessage = result.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error: ${e.toString()}';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isValidating = false;
        });
      }
    }
  }

  Future<void> _skipForNow() async {
    if (widget.onComplete != null) {
      widget.onComplete!();
    } else {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _openAddisAI() async {
    final url = Uri.parse('https://addisassistant.com');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.isOnboarding
          ? AppBar(
              title: const Text('Setup API Key',
                  style: TextStyle(fontFamily: 'NotoSansEthiopic')),
              automaticallyImplyLeading:
                  false, // No back button during onboarding
              actions: [
                if (widget.onComplete != null)
                  TextButton(
                    onPressed: () {
                      // Skip API key setup
                      widget.onComplete!();
                    },
                    child: const Text(
                      'Skip',
                      style: TextStyle(
                          fontFamily: 'NotoSansEthiopic', color: Colors.white),
                    ),
                  ),
              ],
            )
          : AppBar(
              title: const Text('API Key Setup',
                  style: TextStyle(fontFamily: 'NotoSansEthiopic')),
            ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.isOnboarding) ...[
                  const SizedBox(height: 20),
                  Icon(
                    Icons.key,
                    size: 80,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 24),
                ],

                Text(
                  widget.isOnboarding
                      ? 'Unlock AI Features'
                      : 'Configure API Key',
                  style: const TextStyle(
                    fontFamily: 'NotoSansEthiopic',
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),

                Text(
                  'Enter your Addis AI API key to enable:\n'
                  '• AI conversation practice\n'
                  '• Speech recognition\n'
                  '• Voice feedback',
                  style: TextStyle(
                    fontFamily: 'NotoSansEthiopic',
                    fontSize: 16,
                    color: Colors.grey[700],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),

                // How to get API key section
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: AppColors.primary.withOpacity(0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.info_outline, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Text(
                            'How to get your API key',
                            style: const TextStyle(
                              fontFamily: 'NotoSansEthiopic',
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '1. Visit addisassistant.com\n'
                        '2. Create a free account\n'
                        '3. Go to API Settings\n'
                        '4. Generate your API key\n'
                        '5. Copy and paste it below',
                        style: TextStyle(
                            fontFamily: 'NotoSansEthiopic', fontSize: 14),
                      ),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: _openAddisAI,
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Open Addis AI Website'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // API Key Input
                TextFormField(
                  controller: _apiKeyController,
                  obscureText: !_showApiKey,
                  decoration: InputDecoration(
                    labelText: 'API Key',
                    hintText: 'Paste your Addis AI API key here',
                    prefixIcon: const Icon(Icons.vpn_key),
                    suffixIcon: IconButton(
                      icon: Icon(_showApiKey
                          ? Icons.visibility_off
                          : Icons.visibility),
                      tooltip: _showApiKey ? 'Hide API key' : 'Show API key',
                      onPressed: () {
                        setState(() {
                          _showApiKey = !_showApiKey;
                        });
                      },
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your API key';
                    }
                    if (value.trim().length < 20) {
                      return 'API key seems too short';
                    }
                    return null;
                  },
                  maxLines: 1,
                ),
                const SizedBox(height: 16),

                // API Base URL (advanced)
                TextFormField(
                  controller: _baseUrlController,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: 'API Base URL',
                    hintText: ApiKeyService.defaultBaseUrl,
                    helperText:
                        'Advanced: change only if instructed. Leave as default otherwise.',
                    prefixIcon: const Icon(Icons.link),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) return null;
                    final uri = Uri.tryParse(v);
                    final validScheme = uri != null &&
                        (uri.scheme == 'http' || uri.scheme == 'https');
                    if (!validScheme || uri.host.isEmpty) {
                      return 'Enter a valid http(s) URL';
                    }
                    return null;
                  },
                  maxLines: 1,
                ),
                const SizedBox(height: 16),

                // Error message
                if (_errorMessage != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 24),

                // Save button
                ElevatedButton(
                  onPressed: _isValidating ? null : _validateAndSave,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isValidating
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text(
                          'Validate & Save',
                          style: TextStyle(
                            fontFamily: 'NotoSansEthiopic',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                const SizedBox(height: 12),

                // Skip button (only in onboarding)
                if (widget.isOnboarding)
                  TextButton(
                    onPressed: _skipForNow,
                    child: Text(
                      'Skip for now (Use offline features only)',
                      style: TextStyle(
                        fontFamily: 'NotoSansEthiopic',
                        color: Colors.grey[600],
                      ),
                    ),
                  ),

                const SizedBox(height: 24),

                // Note about free features
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.check_circle, color: Colors.green, size: 32),
                      const SizedBox(height: 8),
                      const Text(
                        'Free Features Available Without API Key',
                        style: TextStyle(
                          fontFamily: 'NotoSansEthiopic',
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '✓ 100+ vocabulary flashcards\n'
                        '✓ Spaced repetition learning\n'
                        '✓ Progress tracking\n'
                        '✓ Daily challenges\n'
                        '✓ Achievement system',
                        style: TextStyle(
                            fontFamily: 'NotoSansEthiopic', fontSize: 14),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }
}
