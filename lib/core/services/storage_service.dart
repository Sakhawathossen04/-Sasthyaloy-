import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../features/auth/domain/models/user_profile_model.dart';
import '../../features/voice_ai/domain/models/symptom_triage_model.dart';

/// Multi-user persistent database layer isolating accounts, authentication credentials,
/// OTP recovery tokens, chat history, health records, and appointments per phone account.
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  static const String _keyOnboardingCompleted = 'sasthyaloy_onboarding_completed';
  static const String _keyActiveAccountPhone = 'sasthyaloy_active_account_phone';
  static const String _keyAccountsRegistry = 'sasthyaloy_accounts_registry';
  static const String _keyUserBuckets = 'sasthyaloy_user_buckets';
  static const String _keyOtpChallenges = 'sasthyaloy_otp_challenges';

  static final Map<String, dynamic> _memoryCache = {};
  static File? _storageFile;

  static bool get _isTestEnv {
    if (kIsWeb) return false;
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  static Future<void> init() async {
    if (kIsWeb || _isTestEnv) return;
    try {
      _storageFile = _resolveStorageFile();
      if (_storageFile != null && _storageFile!.existsSync()) {
        final content = _storageFile!.readAsStringSync();
        if (content.isNotEmpty) {
          final Map<String, dynamic> data = jsonDecode(content);
          _memoryCache
            ..clear()
            ..addAll(data);
        }
      }
    } catch (e) {
      debugPrint('StorageService init error: $e');
    }
  }

  static File? _resolveStorageFile() {
    if (kIsWeb || _isTestEnv) return null;

    try {
      if (Platform.isAndroid) {
        final candidatePaths = [
          '/data/user/0/com.sasthyaloy.sasthyaloy/files',
          '/data/data/com.sasthyaloy.sasthyaloy/files',
          '/data/user/0/com.sasthyaloy.app/files',
          '/data/data/com.sasthyaloy.app/files',
          '/data/user/0/com.sasthyaloy/files',
          '/data/data/com.sasthyaloy/files',
        ];

        for (final path in candidatePaths) {
          try {
            final dir = Directory(path);
            if (!dir.existsSync()) {
              dir.createSync(recursive: true);
            }
            final testFile = File('${dir.path}/.test_storage');
            testFile.writeAsStringSync('1');
            testFile.deleteSync();
            return File('${dir.path}/sasthyaloy_storage.json');
          } catch (_) {}
        }
      }

      final tempDir = Directory.systemTemp;
      return File('${tempDir.path}/sasthyaloy_storage.json');
    } catch (_) {
      return null;
    }
  }

  static void _persistToFile() {
    if (kIsWeb || _isTestEnv) return;
    try {
      _storageFile ??= _resolveStorageFile();
      _storageFile?.writeAsStringSync(jsonEncode(_memoryCache));
    } catch (e) {
      debugPrint('StorageService write error: $e');
    }
  }

  // --- Onboarding & Active Session Pointer ---

  static bool hasCompletedOnboarding() {
    return _memoryCache[_keyOnboardingCompleted] as bool? ?? false;
  }

  static Future<void> setCompletedOnboarding(bool completed) async {
    _memoryCache[_keyOnboardingCompleted] = completed;
    _persistToFile();
  }

  static String? getActiveAccountPhone() {
    final val = _memoryCache[_keyActiveAccountPhone] as String?;
    return (val != null && val.isNotEmpty) ? val : null;
  }

  static Future<void> setActiveAccountPhone(String? canonicalPhone) async {
    if (canonicalPhone == null || canonicalPhone.isEmpty) {
      _memoryCache.remove(_keyActiveAccountPhone);
    } else {
      _memoryCache[_keyActiveAccountPhone] = canonicalPhone;
    }
    _persistToFile();
  }

  static bool getIsLoggedIn() {
    final phone = getActiveAccountPhone();
    return phone != null && getAccountRecord(phone) != null;
  }

  // --- Multi-User Accounts Registry ---

  static Map<String, dynamic> _getRegistry() {
    final raw = _memoryCache[_keyAccountsRegistry];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return {};
  }

  static void _saveRegistry(Map<String, dynamic> registry) {
    _memoryCache[_keyAccountsRegistry] = registry;
    _persistToFile();
  }

  static bool accountExists(String canonicalPhone) {
    if (canonicalPhone.isEmpty) return false;
    return _getRegistry().containsKey(canonicalPhone);
  }

  static Map<String, dynamic>? getAccountRecord(String canonicalPhone) {
    if (canonicalPhone.isEmpty) return null;
    final raw = _getRegistry()[canonicalPhone];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  static List<String> getAllRegisteredPhones() {
    return _getRegistry().keys.toList();
  }

  static Future<void> saveAccountRecord({
    required String canonicalPhone,
    required String passwordHash,
    required UserProfileModel profile,
    String? createdAt,
  }) async {
    final registry = _getRegistry();
    final existing = registry[canonicalPhone];
    final now = DateTime.now().toIso8601String();

    registry[canonicalPhone] = {
      'id': profile.id,
      'phone': canonicalPhone,
      'passwordHash': passwordHash,
      'profile': profile.toJson(),
      'createdAt': createdAt ??
          (existing is Map ? existing['createdAt'] as String? : null) ??
          now,
      'updatedAt': now,
    };
    _saveRegistry(registry);
  }

  static Future<bool> updateAccountPassword(
    String canonicalPhone,
    String newPasswordHash,
  ) async {
    final registry = _getRegistry();
    final existing = registry[canonicalPhone];
    if (existing is! Map) return false;
    final updated = Map<String, dynamic>.from(existing);
    updated['passwordHash'] = newPasswordHash;
    updated['updatedAt'] = DateTime.now().toIso8601String();
    registry[canonicalPhone] = updated;
    _saveRegistry(registry);
    return true;
  }

  static Future<void> saveUserProfile(UserProfileModel user) async {
    final key = user.phone.isNotEmpty ? user.phone : (getActiveAccountPhone() ?? '');
    if (key.isEmpty) return;

    await setActiveAccountPhone(user.isLoggedIn ? key : null);

    final registry = _getRegistry();
    final existing = registry[key];
    final now = DateTime.now().toIso8601String();
    final updatedEntry = (existing is Map)
        ? Map<String, dynamic>.from(existing)
        : <String, dynamic>{
            'id': user.id,
            'phone': key,
            'passwordHash': '',
            'createdAt': now,
          };
    updatedEntry['profile'] = user.toJson();
    updatedEntry['updatedAt'] = now;
    registry[key] = updatedEntry;
    _saveRegistry(registry);
  }

  static UserProfileModel? loadUserProfile([String? canonicalPhone]) {
    final key = canonicalPhone ?? getActiveAccountPhone();
    if (key == null || key.isEmpty) return null;
    try {
      final record = getAccountRecord(key);
      final profileRaw = record?['profile'];
      if (profileRaw is Map) {
        return UserProfileModel.fromJson(Map<String, dynamic>.from(profileRaw));
      }
    } catch (e) {
      debugPrint('Error loading user profile for $key: $e');
    }
    return null;
  }

  /// Log out the active session ONLY — never deletes any user's saved account,
  /// profile, health records, appointments, or chat history!
  static Future<void> clearAuthSession() async {
    await setActiveAccountPhone(null);
  }

  // --- Per-User Isolated Data Buckets (Health, Appointments, Chats) ---

  static Map<String, dynamic> _getAllBuckets() {
    final raw = _memoryCache[_keyUserBuckets];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return {};
  }

  static Map<String, dynamic> getUserBucket(String canonicalPhone) {
    if (canonicalPhone.isEmpty) return {};
    final all = _getAllBuckets();
    final raw = all[canonicalPhone];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return {};
  }

  static Future<void> updateUserBucketField(
    String canonicalPhone,
    String field,
    dynamic value,
  ) async {
    if (canonicalPhone.isEmpty) return;
    final all = _getAllBuckets();
    final bucket = (all[canonicalPhone] is Map)
        ? Map<String, dynamic>.from(all[canonicalPhone] as Map)
        : <String, dynamic>{};
    bucket[field] = value;
    all[canonicalPhone] = bucket;
    _memoryCache[_keyUserBuckets] = all;
    _persistToFile();
  }

  // --- Persistent Per-User Chat Session Storage ---

  static String _effectiveChatKey(String? accountPhone) {
    final phone = accountPhone ?? getActiveAccountPhone();
    return (phone != null && phone.isNotEmpty) ? phone : '__guest_temp__';
  }

  static List<ChatSessionModel> getChatSessions([String? accountPhone]) {
    final key = _effectiveChatKey(accountPhone);
    final bucket = getUserBucket(key);
    final raw = bucket['chatSessions'];
    if (raw == null) return [];
    try {
      if (raw is List) {
        return raw
            .map((e) => ChatSessionModel.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (e) {
      debugPrint('Error reading chat sessions for $key: $e');
    }
    return [];
  }

  static Future<void> saveChatSession(
    ChatSessionModel session, [
    String? accountPhone,
  ]) async {
    final key = _effectiveChatKey(accountPhone);
    final sessions = getChatSessions(key);
    final idx = sessions.indexWhere((s) => s.id == session.id);
    if (idx >= 0) {
      sessions[idx] = session;
    } else {
      sessions.insert(0, session);
    }
    await updateUserBucketField(
      key,
      'chatSessions',
      sessions.map((s) => s.toJson()).toList(),
    );
  }

  static Future<void> deleteChatSession(
    String sessionId, [
    String? accountPhone,
  ]) async {
    final key = _effectiveChatKey(accountPhone);
    final sessions = getChatSessions(key);
    sessions.removeWhere((s) => s.id == sessionId);
    await updateUserBucketField(
      key,
      'chatSessions',
      sessions.map((s) => s.toJson()).toList(),
    );
  }

  static Future<void> clearAllChatSessions([String? accountPhone]) async {
    final key = _effectiveChatKey(accountPhone);
    await updateUserBucketField(key, 'chatSessions', []);
  }

  // --- OTP Recovery Challenge Store ---

  static Map<String, dynamic> _getOtpStore() {
    final raw = _memoryCache[_keyOtpChallenges];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return {};
  }

  static Future<void> saveOtpChallenge(
    String canonicalPhone,
    Map<String, dynamic> challenge,
  ) async {
    final store = _getOtpStore();
    store[canonicalPhone] = challenge;
    _memoryCache[_keyOtpChallenges] = store;
    _persistToFile();
  }

  static Map<String, dynamic>? getOtpChallenge(String canonicalPhone) {
    final raw = _getOtpStore()[canonicalPhone];
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  static Future<void> clearOtpChallenge(String canonicalPhone) async {
    final store = _getOtpStore();
    store.remove(canonicalPhone);
    _memoryCache[_keyOtpChallenges] = store;
    _persistToFile();
  }

  @visibleForTesting
  static void clearAllForTesting() {
    _memoryCache.clear();
  }
}
