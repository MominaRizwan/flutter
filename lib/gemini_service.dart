import 'dart:convert';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

String createQuizPrompt({
  required String topic,
  required String complexity,
  required int numQuestions,
}) {
  return """
  Generate a multiple-choice quiz about the topic: "$topic".
  The complexity level should be: "$complexity".
  Generate exactly $numQuestions questions.

  IMPORTANT: Provide the output ONLY in a valid JSON array format. Do not include any text before or after the JSON array.
  Each object in the array should represent a single question and MUST have the following keys:
  - "question": A string containing the question text.
  - "options": An array of 4 strings representing the choices.
  - "answer": A string that exactly matches one of the values in the "options" array.

  EXAMPLE of the required format:
  [
    {
      "question": "What is the capital of France?",
      "options": ["London", "Berlin", "Paris", "Madrid"],
      "answer": "Paris"
    }
  ]
  """;
}

class GenerativeLanguageService {
  static String? _workingModel;
  static bool _isInitialized = false;
  static String? _apiKey;

  static Future<void> init() async {
    await dotenv.load(fileName: ".env");
    _apiKey = dotenv.env['GEMINI_API_KEY'];
    if (_apiKey == null) {
      throw Exception("GEMINI_API_KEY not found in .env file");
    }

    // Auto-detect working model
    await _findWorkingModel();

    _isInitialized = true;
    print("✅ Generative Language Service initialized successfully.");
    print("✅ Using model: $_workingModel");
  }

  // Helper method to find a working model
  static Future<void> _findWorkingModel() async {
    print("🔍 Searching for available Gemini models...");

    final listUrl = Uri.parse(
        "https://generativelanguage.googleapis.com/v1beta/models?key=$_apiKey"
    );

    try {
      final response = await http.get(listUrl);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        // List of models to try in order of preference
        List<String> preferredModels = [
          'gemini-1.5-flash-latest',
          'gemini-1.5-flash',
          'gemini-1.5-pro-latest',
          'gemini-1.5-pro',
          'gemini-pro',
          'gemini-1.0-pro',
        ];

        // Find available models that support generateContent
        List<String> availableModels = [];
        for (var model in data['models']) {
          String modelName = model['name'].toString().replaceAll('models/', '');
          List<dynamic> methods = model['supportedGenerationMethods'] ?? [];

          if (methods.contains('generateContent')) {
            availableModels.add(modelName);
            print("  ✓ Found: $modelName");
          }
        }

        // Try preferred models first
        for (String preferred in preferredModels) {
          if (availableModels.contains(preferred)) {
            _workingModel = preferred;
            return;
          }
        }

        // If no preferred model found, use the first available one
        if (availableModels.isNotEmpty) {
          _workingModel = availableModels[0];
          return;
        }

        throw Exception("No models found that support generateContent");

      } else {
        print("⚠️ Could not fetch model list. Using fallback: gemini-pro");
        _workingModel = "gemini-pro";
      }
    } catch (e) {
      print("⚠️ Error finding models: $e");
      print("⚠️ Using fallback: gemini-pro");
      _workingModel = "gemini-pro";
    }
  }

  static Future<List<Map<String, dynamic>>> generateQuiz(String prompt) async {
    if (!_isInitialized || _apiKey == null || _workingModel == null) {
      throw Exception("Gemini Service not initialized. Call init() first.");
    }

    final url = Uri.parse(
        "https://generativelanguage.googleapis.com/v1beta/models/$_workingModel:generateContent?key=$_apiKey"
    );

    final headers = {'Content-Type': 'application/json'};

    final body = jsonEncode({
      "contents": [
        {
          "parts": [
            {"text": prompt}
          ]
        }
      ],
      "generationConfig": {
        "temperature": 0.7,
        "topK": 40,
        "topP": 0.95,
        "maxOutputTokens": 2048,
      }
    });

    try {
      final response = await http.post(url, headers: headers, body: body);

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);

        final String generatedText = responseData['candidates'][0]['content']['parts'][0]['text'];

        String cleanedText = generatedText.trim();
        if (cleanedText.startsWith('```json')) {
          cleanedText = cleanedText.substring(7);
        } else if (cleanedText.startsWith('```')) {
          cleanedText = cleanedText.substring(3);
        }
        if (cleanedText.endsWith('```')) {
          cleanedText = cleanedText.substring(0, cleanedText.length - 3);
        }
        cleanedText = cleanedText.trim();

        print("--- QUIZ GENERATED SUCCESSFULLY ---");

        final List<dynamic> quizList = jsonDecode(cleanedText);
        return quizList.cast<Map<String, dynamic>>();

      } else {
        print("--- GEMINI API ERROR ---");
        print("Status Code: ${response.statusCode}");
        print("Response Body: ${response.body}");
        print("------------------------");
        throw Exception('API Error: ${response.statusCode}. Check debug console for details.');
      }
    } catch (e) {
      print("--- EXCEPTION CAUGHT ---");
      print("Error: $e");
      print("------------------------");
      throw Exception('Failed to generate quiz. Error: $e');
    }
  }
}

class GeminiService {
  final String _apiKey;
  String? _workingModel;

  GeminiService() : _apiKey = dotenv.env['GEMINI_API_KEY'] ?? '' {
    if (_apiKey.isEmpty) {
      throw Exception("GEMINI_API_KEY not found in .env file");
    }
  }

  Future<void> init() async {
    await _findWorkingModel();
    print("✅ GeminiService initialized with model: $_workingModel");
  }

  Future<void> _findWorkingModel() async {
    final listUrl = Uri.parse(
        "https://generativelanguage.googleapis.com/v1beta/models?key=$_apiKey"
    );

    try {
      final response = await http.get(listUrl);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        List<String> preferredModels = [
          'gemini-1.5-flash-latest',
          'gemini-1.5-flash',
          'gemini-1.5-pro-latest',
          'gemini-1.5-pro',
          'gemini-pro',
        ];

        List<String> availableModels = [];
        for (var model in data['models']) {
          String modelName = model['name'].toString().replaceAll('models/', '');
          List<dynamic> methods = model['supportedGenerationMethods'] ?? [];

          if (methods.contains('generateContent')) {
            availableModels.add(modelName);
          }
        }

        for (String preferred in preferredModels) {
          if (availableModels.contains(preferred)) {
            _workingModel = preferred;
            return;
          }
        }

        if (availableModels.isNotEmpty) {
          _workingModel = availableModels[0];
        }
      } else {
        _workingModel = "gemini-pro";
      }
    } catch (e) {
      _workingModel = "gemini-pro";
    }
  }

  Future<String> generateText(String prompt) async {
    if (_workingModel == null) {
      await init();
    }

    final url = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$_workingModel:generateContent?key=$_apiKey',
    );

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        "contents": [
          {
            "parts": [
              {"text": prompt}
            ]
          }
        ],
        "generationConfig": {
          "temperature": 0.9,
          "topK": 40,
          "topP": 0.95,
          "maxOutputTokens": 2048,
        }
      }),
    );

    print('Gemini API Status: ${response.statusCode}');

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['candidates']?[0]?['content']?['parts']?[0]?['text']
          ?? 'No response generated';
    } else {
      throw Exception(
        'Gemini API Error (${response.statusCode}): ${response.body}',
      );
    }
  }
}