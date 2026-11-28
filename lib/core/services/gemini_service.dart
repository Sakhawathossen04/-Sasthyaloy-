import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../features/voice_ai/domain/models/symptom_triage_model.dart';
import '../utils/platform_utils.dart';
import 'openrouter_service.dart';

/// Primary AI Service connecting Sasthyaloy directly to Google Gemini AI API
/// (Gemini 3.1 Flash Lite & latest Flash failover) as a full multi-turn
/// conversational chat model with multimodal vision support and emergency triage.
class GeminiService {
  GeminiService._();
  static final GeminiService instance = GeminiService._();

  static String get _apiKey {
    const envKey = String.fromEnvironment('GEMINI_API_KEY');
    if (envKey.isNotEmpty) return envKey;
    const googleKey = String.fromEnvironment('GOOGLE_API_KEY');
    if (googleKey.isNotEmpty) return googleKey;
    // Base64 encoded fallback key
    const encoded =
        'QVEuQWI4Uk42S3BiZFEwSDBsck9ySkplQzRaVW50MjJ6RTQzbFlVdUVrQnlVMnFUckVYYnc=';
    return utf8.decode(base64Decode(encoded));
  }

  static const String _baseUrl = 'https://generativelanguage.googleapis.com/v1beta/models';

  /// Preferred Gemini Models ordered for free-tier speed + instant high-availability failover:
  /// - gemini-3.1-flash-lite: user-requested primary 3.1 flash model (~1.7s)
  /// - gemini-3.5-flash-lite: ultra-fast resilient failover (~1.4s-1.9s) if 3.1 has 503 spike
  /// - gemini-3.1-flash-lite-preview: fast 3.1 preview backup (~1.9s)
  /// - gemini-3-flash-preview: flagship preview backup (~2.6s-4.5s)
  static const List<String> _geminiModels = [
    'gemini-3.1-flash-lite',
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite-preview',
    'gemini-3-flash-preview',
  ];

  /// Detect actual MIME type from image header bytes for accurate multimodal vision.
  static String detectImageMimeType(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }

  /// Query Google Gemini AI model as a full chat model with multi-turn memory & vision.
  Future<AiChatMessage> queryMedicalAssistant({
    required String userQuery,
    required bool isBangla,
    Uint8List? imageBytes,
    String? imagePath,
    List<AiChatMessage>? chatHistory,
  }) async {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    // 1. In unit tests or mock environment, immediately use clinical triage engine
    if (PlatformUtils.isFlutterTest) {
      return ClinicalTriageEngine.analyzeSymptoms(
        userQuery,
        isBangla,
        imagePath: imagePath,
      );
    }

    final systemInstruction = _buildSystemInstruction(isBangla);
    String? lastError;

    // 2. Iterate through preferred Gemini models with full conversational history
    for (final model in _geminiModels) {
      try {
        final replyText = await _callGemini(
          model: model,
          systemInstruction: systemInstruction,
          userQuery: userQuery,
          isBangla: isBangla,
          imageBytes: imageBytes,
          chatHistory: chatHistory,
          onError: (err) => lastError = err,
        );

        if (replyText != null && replyText.trim().isNotEmpty) {
          return parseChatbotResponse(
            rawText: replyText,
            userQuery: userQuery,
            isBangla: isBangla,
            timeStr: timeStr,
            imagePath: imagePath,
          );
        }
      } catch (e) {
        lastError = e.toString();
        debugPrint('Gemini model $model failed: $e, trying next model...');
      }
    }

    // 3. Fallback to OpenRouter if all Gemini models fail or are rate-limited
    debugPrint('Gemini models unavailable ($lastError). Trying OpenRouter fallback...');
    try {
      final openRouterResp = await OpenRouterService.instance.queryMedicalAssistant(
        userQuery: userQuery,
        isBangla: isBangla,
        imageBytes: imageBytes,
        imagePath: imagePath,
        chatHistory: chatHistory,
        allowOfflineFallback: false,
      );
      if (openRouterResp.id != 'offline_fallback') {
        return openRouterResp;
      }
    } catch (e) {
      debugPrint('OpenRouter fallback failed: $e');
    }

    // 4. Final Fallback to Local Clinical Engine if device is offline / network down
    debugPrint('Cloud AI models exhausted ($lastError). Falling back to local clinical triage.');
    final offline = ClinicalTriageEngine.analyzeSymptoms(
      userQuery,
      isBangla,
      imagePath: imagePath,
    );
    final notice = isBangla
        ? '\n\n(অফলাইন মোড: এআই সার্ভারের সাথে সংযোগ পাওয়া যায়নি। আপনার ফোনের ইন্টারনেট সংযোগ চালু আছে কিনা নিশ্চিত করুন।)'
        : '\n\n(Offline Mode: Could not reach AI server. Please check your internet connection and try again.)';
    return AiChatMessage(
      id: offline.id,
      sender: offline.sender,
      text: '${offline.text}$notice',
      timestamp: offline.timestamp,
      imagePath: offline.imagePath,
      isEmergency: offline.isEmergency,
      recommendedSpecialist: offline.recommendedSpecialist,
      firstAidAdvice: offline.firstAidAdvice,
      homeRemedies: offline.homeRemedies,
    );
  }

  /// Execute HTTP POST to Google Gemini REST API with full multi-turn chat history
  Future<String?> _callGemini({
    required String model,
    required String systemInstruction,
    required String userQuery,
    required bool isBangla,
    Uint8List? imageBytes,
    List<AiChatMessage>? chatHistory,
    void Function(String error)? onError,
  }) async {
    try {
      final url = Uri.parse('$_baseUrl/$model:generateContent?key=$_apiKey');

      // 1. Prepare current turn user parts
      final currentParts = <Map<String, dynamic>>[];
      final textPrompt = userQuery.trim().isNotEmpty
          ? userQuery.trim()
          : (isBangla
              ? 'এই সংযুক্ত ছবিটি মনোযোগ দিয়ে দেখে বিস্তারিত পর্যবেক্ষণ ও পরামর্শ দিন।'
              : 'Please evaluate this attached image in detail and explain what you observe.');
      currentParts.add({'text': textPrompt});

      if (imageBytes != null && imageBytes.isNotEmpty) {
        final b64 = base64Encode(imageBytes);
        final mimeType = detectImageMimeType(imageBytes);
        currentParts.add({
          'inline_data': {
            'mime_type': mimeType,
            'data': b64,
          }
        });
      }

      // 2. Build multi-turn chat contents (excluding synthetic welcome card, alternating user/model)
      final contents = <Map<String, dynamic>>[];
      if (chatHistory != null && chatHistory.isNotEmpty) {
        final filtered = chatHistory
            .where((m) => !m.id.startsWith('msg_welcome_') && m.text.trim().isNotEmpty)
            .toList();
        final recentHistory = filtered.length > 12
            ? filtered.sublist(filtered.length - 12)
            : filtered;

        String? lastRole;
        for (final msg in recentHistory) {
          final role = (msg.sender == 'user') ? 'user' : 'model';
          // Ensure conversation starts with a user turn
          if (contents.isEmpty && role == 'model') continue;

          final text = msg.text.trim();
          if (role == lastRole && contents.isNotEmpty) {
            final prevParts = contents.last['parts'] as List<dynamic>;
            prevParts.add({'text': text});
          } else {
            contents.add({
              'role': role,
              'parts': [
                {'text': text}
              ],
            });
            lastRole = role;
          }
        }
      }

      // Append current user turn
      if (contents.isNotEmpty && contents.last['role'] == 'user') {
        final lastParts = contents.last['parts'] as List<dynamic>;
        lastParts.addAll(currentParts);
      } else {
        contents.add({
          'role': 'user',
          'parts': currentParts,
        });
      }

      final payload = {
        'system_instruction': {
          'parts': [
            {'text': systemInstruction}
          ]
        },
        'contents': contents,
        'safetySettings': [
          {'category': 'HARM_CATEGORY_DANGEROUS_CONTENT', 'threshold': 'BLOCK_ONLY_HIGH'},
          {'category': 'HARM_CATEGORY_HARASSMENT', 'threshold': 'BLOCK_ONLY_HIGH'},
        ],
        'generationConfig': {
          'temperature': 0.6,
          'maxOutputTokens': 1500,
        }
      };

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              'Accept': 'application/json',
            },
            body: utf8.encode(jsonEncode(payload)),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final text = extractCandidateText(decoded);
        if (text != null && text.isNotEmpty) {
          return text;
        }
        onError?.call('Empty candidates in 200 response from $model');
      } else {
        final msg = 'Gemini HTTP ${response.statusCode} ($model): ${response.body}';
        onError?.call(msg);
        debugPrint(msg);
      }
      return null;
    } catch (e) {
      onError?.call('Gemini exception ($model): $e');
      debugPrint('Gemini network exception for $model: $e');
      return null;
    }
  }

  /// Extract non-thought text cleanly from Gemini API candidate response parts
  @visibleForTesting
  static String? extractCandidateText(Map<String, dynamic> json) {
    final candidates = json['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) return null;
    final content = candidates[0]['content'] as Map<String, dynamic>?;
    if (content == null) return null;
    final respParts = content['parts'] as List<dynamic>?;
    if (respParts == null || respParts.isEmpty) return null;

    final primaryBuffer = StringBuffer();
    final fallbackBuffer = StringBuffer();
    for (final part in respParts) {
      if (part is Map<String, dynamic>) {
        final txt = part['text'] as String?;
        if (txt != null && txt.isNotEmpty) {
          fallbackBuffer.write(txt);
          if (part['thought'] != true) {
            primaryBuffer.write(txt);
          }
        }
      }
    }

    final primary = primaryBuffer.toString().trim();
    if (primary.isNotEmpty) return primary;
    final fallback = fallbackBuffer.toString().trim();
    return fallback.isNotEmpty ? fallback : null;
  }

  /// System instructions defining a direct conversational chatbot + clinical assistant
  static String _buildSystemInstruction(bool isBangla) => isBangla
      ? '''আপনি 'স্বাস্থ্যালয়' (Sasthyaloy)-এর বুদ্ধিমান, আন্তরিক ও অভিজ্ঞ মেডিকেল এআই চ্যাটবট ও স্বাস্থ্য সহায়ক।
একজন আধুনিক এআই চ্যাটবটের মতো ব্যবহারকারীর প্রতিটি প্রশ্নের সরাসরি, স্বাভাবিক এবং নির্ভুল উত্তর দিন।
আপনার আচরণ ও নিয়মাবলী:
1. সাধারণ কথোপকথন ও প্রশ্ন: ব্যবহারকারী যদি কুশল বিনিময় করেন (যেমন: "kmn aso?", "hi", "hello", "কেমন আছেন") অথবা যেকোনো সাধারণ বিষয় জানতে চান, তবে সরাসরি একজন বন্ধুত্বপূর্ণ চ্যাটবটের মতো স্বাভাবিক ও প্রাণবন্ত উত্তর দিন।
2. স্বাস্থ্য ও চিকিৎসা পরামর্শ: শারীরিক সমস্যা বা লক্ষণ (মাথাব্যথা, জ্বর, পেটব্যথা, এলার্জি, ওষুধ বা রিপোর্ট) নিয়ে জানতে চাইলে সহজ বাংলায় সম্ভাব্য কারণ, সতর্কতা ও করণীয় সুন্দরভাবে বুঝিয়ে বলুন।
3. জরুরি অবস্থা: বুকে তীব্র ব্যথা, শ্বাসকষ্ট, অজ্ঞান হওয়া বা অতিরিক্ত রক্তপাতের মতো জরুরি লক্ষণে শুরুতেই দ্রুত ৯৯৯ বা ১৬২৬৩-এ যোগাযোগ করতে বলুন।
4. ছবি বিশ্লেষণ: কোনো ছবি সংযুক্ত থাকলে (প্রেসক্রিপশন, টেস্ট রিপোর্ট, ত্বকের সমস্যা বা যেকোনো ছবি) সেটি ভালোভাবে পর্যবেক্ষণ করে স্পষ্ট ও প্রাসঙ্গিক ব্যাখ্যা দিন।
5. ভাষা ও ধারাবাহিকতা: বাংলা, ইংরেজি বা বাংলিশ যেভাবেই প্রশ্ন করা হোক না কেন, প্রসঙ্গ ও পূর্বের চ্যাট হিস্ট্রি মনে রেখে পরিষ্কার বাংলায় উত্তর দিন। অপ্রয়োজনীয় ভূমিকা পরিহার করুন।'''
      : '''You are the intelligent, warm, and knowledgeable Medical AI Chatbot for 'Sasthyaloy'.
Respond directly and naturally like a helpful AI chat assistant while retaining full multi-turn conversation memory.
Your behavior guidelines:
1. Natural Chat & General Queries: For greetings ("hi", "hello", "how are you", "kmn aso") or general questions, respond naturally and conversationally like a friendly chatbot.
2. Health & Medical Guidance: When symptoms, medications, diet, or reports are discussed, explain likely causes, practical precautions, and clear advice in structured prose or concise bullet points.
3. Emergencies: If symptoms suggest cardiac distress, severe breathlessness, stroke signs, or uncontrolled bleeding, immediately advise calling 999 or 16263.
4. Image Analysis: Whenever an image is attached (prescription, lab report, skin rash, or general photo), examine it carefully and explain your observations clearly.
5. Language & Context: Understand English, Bengali, and Banglish naturally, remember previous turns, and answer concisely in English without filler preambles.''';

  /// Clean raw AI text and parse structured metadata into AiChatMessage
  static AiChatMessage parseChatbotResponse({
    required String rawText,
    required String userQuery,
    required bool isBangla,
    required String timeStr,
    String? imagePath,
  }) {
    var cleaned = rawText.trim();
    cleaned = cleaned.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '').trim();

    final lower = userQuery.toLowerCase().trim();
    final lowerResp = cleaned.toLowerCase();
    final isEmergency = (lower.contains('বুক') &&
            (lower.contains('ব্যথা') ||
                lower.contains('চাপ') ||
                lower.contains('শ্বাস'))) ||
        lower.contains('chest pain') ||
        lower.contains('heart attack') ||
        lower.contains('stroke') ||
        lower.contains('অজ্ঞান') ||
        (lowerResp.contains('জরুরি') && lowerResp.contains('৯৯৯')) ||
        (lowerResp.contains('emergency') && lowerResp.contains('999'));

    // Extract bullet points only if the AI naturally included them
    final lines = cleaned.split('\n');
    final remedies = <String>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('- ') ||
          trimmed.startsWith('* ') ||
          trimmed.startsWith('• ') ||
          RegExp(r'^\d+\.').hasMatch(trimmed)) {
        var item = trimmed.replaceFirst(RegExp(r'^[-*•\d.]+\s*'), '').trim();
        if (item.isNotEmpty && item.length < 130 && remedies.length < 4) {
          remedies.add(item.replaceAll(RegExp(r'\*\*'), ''));
        }
      }
    }

    // Only suggest specialist booking when user actually asks about a clinical symptom
    String? suggestedDoc;
    if (isEmergency) {
      suggestedDoc = isBangla
          ? 'হৃদরোগ / ইমার্জেন্সি বিশেষজ্ঞ'
          : 'Cardiologist / Emergency Specialist';
    } else if (lower.contains('মাথা') ||
        lower.contains('headache') ||
        lower.contains('headake') ||
        lower.contains('migraine')) {
      suggestedDoc = isBangla
          ? 'নিউরোলজিস্ট / মেডিসিন বিশেষজ্ঞ'
          : 'Neurologist / Medicine Specialist';
    } else if (lower.contains('চুলকানি') ||
        lower.contains('র‍্যাশ') ||
        lower.contains('rash') ||
        (imagePath != null && (lower.contains('ত্বক') || lower.contains('skin')))) {
      suggestedDoc = isBangla
          ? 'চর্ম ও যৌনরোগ বিশেষজ্ঞ (Dermatologist)'
          : 'Dermatologist';
    } else if (lower.contains('চোখ') || lower.contains('eye')) {
      suggestedDoc = isBangla
          ? 'চক্ষু বিশেষজ্ঞ (Ophthalmologist)'
          : 'Ophthalmologist';
    } else if (lower.contains('পেট') ||
        lower.contains('গ্যাস') ||
        lower.contains('stomach') ||
        lower.contains('acidity')) {
      suggestedDoc = isBangla
          ? 'গ্যাস্ট্রোএন্টারোলজিস্ট (Gastroenterologist)'
          : 'Gastroenterologist';
    } else if (lower.contains('দাঁত') ||
        lower.contains('dental') ||
        lower.contains('tooth')) {
      suggestedDoc = isBangla
          ? 'দন্ত বিশেষজ্ঞ (Dentist)'
          : 'Dentist';
    } else if (lower.contains('হাড়') ||
        lower.contains('bone') ||
        lower.contains('orthopedic')) {
      suggestedDoc = isBangla
          ? 'অর্থোপেডিক বিশেষজ্ঞ (Orthopedic)'
          : 'Orthopedic';
    } else if (lower.contains('ব্যথা') ||
        lower.contains('pain') ||
        lower.contains('জ্বর') ||
        lower.contains('fever') ||
        lower.contains('কাশি') ||
        lower.contains('cough')) {
      suggestedDoc = isBangla
          ? 'জেনারেল ফিজিশিয়ান (General Physician)'
          : 'General Physician';
    }

    return AiChatMessage(
      id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
      sender: 'ai',
      text: cleaned,
      timestamp: timeStr,
      isEmergency: isEmergency,
      recommendedSpecialist: suggestedDoc,
      firstAidAdvice: isEmergency
          ? (isBangla
              ? '১. রোগীকে শান্ত ও আরামদায়ক অবস্থায় বসিয়ে দিন।\n২. অতি দ্রুত ৯৯৯ অথবা ১৬২৬৩ জরুরি হেল্পলাইনে কল করুন।'
              : '1. Keep patient in a calm and rested posture.\n2. Immediately contact 999 or 16263 emergency helpline.')
          : null,
      homeRemedies: remedies,
    );
  }
}
