import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/platform_utils.dart';
import '../../../../core/utils/security_utils.dart';
import '../../../appointments/domain/models/appointment_model.dart';
import '../../../my_health/domain/controllers/health_record_controller.dart';
import '../models/user_profile_model.dart';

class AuthResult {
  final bool success;
  final String messageBn;
  final String messageEn;
  final String? dispatchedOtp;

  const AuthResult({
    required this.success,
    required this.messageBn,
    required this.messageEn,
    this.dispatchedOtp,
  });
}

class AuthController {
  AuthController._();
  static final AuthController instance = AuthController._();

  static const String _backendBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );

  final ValueNotifier<UserProfileModel> userNotifier =
      ValueNotifier<UserProfileModel>(UserProfileModel.blankGuest);

  bool get isLoggedIn => userNotifier.value.isLoggedIn;
  UserProfileModel get currentUser => userNotifier.value;

  Future<void> init() async {
    final activePhone = StorageService.getActiveAccountPhone();
    final savedUser =
        activePhone != null ? StorageService.loadUserProfile(activePhone) : null;
    if (savedUser != null && savedUser.isLoggedIn) {
      userNotifier.value = savedUser;
      HealthRecordController.instance.loadForAccount(savedUser.phone);
      AppointmentStore.instance.loadForAccount(savedUser.phone);
    } else {
      userNotifier.value = UserProfileModel.blankGuest;
    }
  }

  /// Register a brand-new user account in ONE step (NO 2-step OTP).
  /// Strictly requires a valid 11-digit BD mobile/account number + password.
  /// Every account receives completely isolated profile, health, appointment, and chat buckets.
  Future<AuthResult> registerAccount({
    required String rawPhone,
    required String password,
    required String fullName,
    String bloodGroup = 'B+',
    String genderBn = 'পুরুষ',
    String genderEn = 'Male',
  }) async {
    final canonicalPhone = SecurityUtils.normalizeBdPhone(rawPhone);
    if (canonicalPhone.isEmpty) {
      return const AuthResult(
        success: false,
        messageBn:
            'অ্যাকাউন্ট খুলতে সঠিক ১১ সংখ্যার মোবাইল নম্বর দিন (যেমন: 017XXXXXXXX)। নম্বর ছাড়া অ্যাকাউন্ট খোলা সম্ভব নয়।',
        messageEn:
            'A valid 11-digit mobile/account number (e.g., 017XXXXXXXX) is strictly required to create an account.',
      );
    }

    final trimmedName = fullName.trim();
    if (trimmedName.isEmpty) {
      return const AuthResult(
        success: false,
        messageBn: 'অনুগ্রহ করে আপনার পূর্ণ নাম লিখুন।',
        messageEn: 'Please enter your full name.',
      );
    }

    if (password.length < 6) {
      return const AuthResult(
        success: false,
        messageBn: 'পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে।',
        messageEn: 'Password must be at least 6 characters long.',
      );
    }

    if (StorageService.accountExists(canonicalPhone)) {
      return const AuthResult(
        success: false,
        messageBn:
            'এই মোবাইল নম্বরে ইতোমধ্যে একটি অ্যাকাউন্ট রয়েছে। অনুগ্রহ করে লগইন করুন।',
        messageEn:
            'An account with this mobile number already exists. Please sign in instead.',
      );
    }

    final uniqueNum = 10000 + (DateTime.now().millisecondsSinceEpoch % 90000);
    final newProfile = UserProfileModel(
      id: 'PT-$uniqueNum',
      nameBn: trimmedName,
      nameEn: trimmedName,
      phone: canonicalPhone,
      email: '',
      age: 0,
      genderBn: genderBn,
      genderEn: genderEn,
      bloodGroup: bloodGroup,
      emergencyContact: '',
      addressBn: '',
      addressEn: '',
      isLoggedIn: true,
      familyMembers: const [],
      activeMemberId: 'self',
      avatarId: 'avatar_1',
    );

    final pwdHash = SecurityUtils.hashPassword(password);
    await StorageService.saveAccountRecord(
      canonicalPhone: canonicalPhone,
      passwordHash: pwdHash,
      profile: newProfile,
    );
    await StorageService.setActiveAccountPhone(canonicalPhone);
    await StorageService.setCompletedOnboarding(true);

    // Activate isolated per-user stores
    userNotifier.value = newProfile;
    HealthRecordController.instance.loadForAccount(canonicalPhone);
    AppointmentStore.instance.loadForAccount(canonicalPhone);

    // Non-blocking backend sync if server is running
    _syncBackendAuth('/api/v1/auth/register', {
      'phoneNumber': canonicalPhone,
      'fullName': trimmedName,
      'password': password,
      'bloodGroup': bloodGroup,
    });

    return const AuthResult(
      success: true,
      messageBn: 'অ্যাকাউন্ট সফলভাবে তৈরি হয়েছে! স্বাগতম স্বাস্থ্যালয়ে।',
      messageEn: 'Account created successfully! Welcome to Sasthyaloy.',
    );
  }

  /// Authenticate directly with Account Phone Number + Password (NO 2FA).
  /// Restores that specific user's saved profile, health records, appointments, and AI chat history.
  Future<AuthResult> loginWithPassword({
    required String rawPhone,
    required String password,
  }) async {
    final canonicalPhone = SecurityUtils.normalizeBdPhone(rawPhone);
    if (canonicalPhone.isEmpty) {
      return const AuthResult(
        success: false,
        messageBn: 'সঠিক ১১ সংখ্যার মোবাইল নম্বর দিন (যেমন: 017XXXXXXXX)।',
        messageEn: 'Please enter a valid 11-digit mobile number (e.g., 017XXXXXXXX).',
      );
    }

    if (password.isEmpty) {
      return const AuthResult(
        success: false,
        messageBn: 'আপনার অ্যাকাউন্টের পাসওয়ার্ড লিখুন।',
        messageEn: 'Please enter your account password.',
      );
    }

    final record = StorageService.getAccountRecord(canonicalPhone);
    if (record == null) {
      return const AuthResult(
        success: false,
        messageBn:
            'এই নম্বরে কোনো অ্যাকাউন্ট খুঁজে পাওয়া যায়নি। নতুন অ্যাকাউন্ট তৈরি করুন।',
        messageEn: 'No account found with this mobile number. Please sign up first.',
      );
    }

    final storedHash = record['passwordHash'] as String? ?? '';
    if (!SecurityUtils.verifyPassword(password, storedHash)) {
      return const AuthResult(
        success: false,
        messageBn:
            'ভুল পাসওয়ার্ড! সঠিক পাসওয়ার্ড দিন অথবা নিচে "পাসওয়ার্ড ভুলে গেছেন?" ব্যবহার করুন।',
        messageEn:
            'Incorrect password! Please try again or use "Forgot Password?" below.',
      );
    }

    final profileRaw = record['profile'];
    final loaded = (profileRaw is Map)
        ? UserProfileModel.fromJson(Map<String, dynamic>.from(profileRaw))
            .copyWith(isLoggedIn: true, phone: canonicalPhone)
        : UserProfileModel.blankGuest
            .copyWith(phone: canonicalPhone, isLoggedIn: true);

    await StorageService.setActiveAccountPhone(canonicalPhone);
    await StorageService.saveUserProfile(loaded);
    await StorageService.setCompletedOnboarding(true);

    // Load THIS user's isolated health records, appointments & chat data
    userNotifier.value = loaded;
    HealthRecordController.instance.loadForAccount(canonicalPhone);
    AppointmentStore.instance.loadForAccount(canonicalPhone);

    _syncBackendAuth('/api/v1/auth/login', {
      'phoneNumber': canonicalPhone,
      'password': password,
    });

    return const AuthResult(
      success: true,
      messageBn: 'লগইন সফল! আপনার পূর্ববর্তী সকল স্বাস্থ্য তথ্য লোড করা হয়েছে।',
      messageEn: 'Login successful! Your personal health data has been restored.',
    );
  }

  /// Password Recovery Step 1: Verify account exists, generate dynamic 6-digit OTP,
  /// store cryptographic challenge in DB (3-min TTL, 5 attempts), and return OTP for dispatch.
  Future<AuthResult> requestPasswordResetOtp(String rawPhone) async {
    final canonicalPhone = SecurityUtils.normalizeBdPhone(rawPhone);
    if (canonicalPhone.isEmpty) {
      return const AuthResult(
        success: false,
        messageBn: 'সঠিক ১১ সংখ্যার মোবাইল নম্বর দিন (যেমন: 017XXXXXXXX)।',
        messageEn: 'Please enter a valid 11-digit mobile number.',
      );
    }

    if (!StorageService.accountExists(canonicalPhone)) {
      return const AuthResult(
        success: false,
        messageBn: 'এই মোবাইল নম্বরে কোনো নিবন্ধিত অ্যাকাউন্ট নেই!',
        messageEn: 'No registered account exists for this mobile number!',
      );
    }

    final otp = SecurityUtils.generateOtpCode();
    final nonce = SecurityUtils.generateSalt();
    final otpHash = SecurityUtils.hashOtp(canonicalPhone, otp, nonce);
    final expiresAt = DateTime.now().add(const Duration(minutes: 3)).toIso8601String();

    await StorageService.saveOtpChallenge(canonicalPhone, {
      'otpHash': otpHash,
      'nonce': nonce,
      'expiresAt': expiresAt,
      'attemptsRemaining': 5,
      'verified': false,
    });

    _syncBackendAuth('/api/v1/auth/forgot-password/request-otp', {
      'phoneNumber': canonicalPhone,
      'otp': otp,
    });

    return AuthResult(
      success: true,
      messageBn:
          '${SecurityUtils.formatPhoneDisplay(canonicalPhone)} নম্বরে ৬-ডিজিটের রিসেট ওটিপি পাঠানো হয়েছে।',
      messageEn:
          'A 6-digit reset OTP has been sent to ${SecurityUtils.formatPhoneDisplay(canonicalPhone)}.',
      dispatchedOtp: otp,
    );
  }

  /// Password Recovery Step 2: Cross-check user-entered OTP against hashed challenge,
  /// validate expiration and remaining retry attempts.
  Future<AuthResult> verifyPasswordResetOtp({
    required String rawPhone,
    required String enteredOtp,
  }) async {
    final canonicalPhone = SecurityUtils.normalizeBdPhone(rawPhone);
    if (canonicalPhone.isEmpty) {
      return const AuthResult(
        success: false,
        messageBn: 'অবৈধ মোবাইল নম্বর।',
        messageEn: 'Invalid mobile number.',
      );
    }

    final otpClean = enteredOtp.trim();
    if (otpClean.length != 6 || !RegExp(r'^[0-9]{6}$').hasMatch(otpClean)) {
      return const AuthResult(
        success: false,
        messageBn: 'সম্পূর্ণ ৬-ডিজিটের সংখ্যায় ওটিপি কোড দিন।',
        messageEn: 'Please enter a complete 6-digit numeric OTP.',
      );
    }

    final challenge = StorageService.getOtpChallenge(canonicalPhone);
    if (challenge == null) {
      return const AuthResult(
        success: false,
        messageBn: 'কোনো সক্রিয় ওটিপি পাওয়া যায়নি। নতুন করে ওটিপি পাঠান।',
        messageEn: 'No active OTP request found. Please request a new OTP.',
      );
    }

    final expiresStr = challenge['expiresAt'] as String? ?? '';
    final expiresAt = DateTime.tryParse(expiresStr);
    if (expiresAt == null || DateTime.now().isAfter(expiresAt)) {
      await StorageService.clearOtpChallenge(canonicalPhone);
      return const AuthResult(
        success: false,
        messageBn: 'ওটিপি কোডের মেয়াদ (৩ মিনিট) শেষ হয়েছে। নতুন কোড পাঠান।',
        messageEn: 'OTP code expired (3 min TTL). Please request a new code.',
      );
    }

    final attemptsLeft = (challenge['attemptsRemaining'] as num?)?.toInt() ?? 0;
    if (attemptsLeft <= 0) {
      await StorageService.clearOtpChallenge(canonicalPhone);
      return const AuthResult(
        success: false,
        messageBn: 'অতিরিক্ত ভুল চেষ্টার কারণে কোড বাতিল করা হয়েছে।',
        messageEn: 'Too many failed attempts. Please request a new OTP.',
      );
    }

    final nonce = challenge['nonce'] as String? ?? '';
    final expectedHash = challenge['otpHash'] as String? ?? '';
    final enteredHash = SecurityUtils.hashOtp(canonicalPhone, otpClean, nonce);

    if (enteredHash != expectedHash) {
      final updatedLeft = attemptsLeft - 1;
      if (updatedLeft <= 0) {
        await StorageService.clearOtpChallenge(canonicalPhone);
        return const AuthResult(
          success: false,
          messageBn: 'ভুল কোড! সর্বোচ্চ চেষ্টা শেষ, পুনরায় ওটিপি পাঠান।',
          messageEn: 'Incorrect OTP! Maximum retries exceeded, request a new OTP.',
        );
      }
      challenge['attemptsRemaining'] = updatedLeft;
      await StorageService.saveOtpChallenge(canonicalPhone, challenge);
      return AuthResult(
        success: false,
        messageBn: 'ভুল ওটিপি কোড! আর $updatedLeft বার চেষ্টা করা যাবে।',
        messageEn: 'Incorrect OTP code! $updatedLeft attempts remaining.',
      );
    }

    challenge['verified'] = true;
    await StorageService.saveOtpChallenge(canonicalPhone, challenge);

    return const AuthResult(
      success: true,
      messageBn: 'ওটিপি ক্রস-চেক সফল! এখন আপনার নতুন পাসওয়ার্ড সেট করুন।',
      messageEn: 'OTP verified! Please set your new password now.',
    );
  }

  /// Password Recovery Step 3: Commit new hashed password to database if OTP verified.
  Future<AuthResult> resetPasswordWithVerifiedOtp({
    required String rawPhone,
    required String newPassword,
  }) async {
    final canonicalPhone = SecurityUtils.normalizeBdPhone(rawPhone);
    if (canonicalPhone.isEmpty) {
      return const AuthResult(
        success: false,
        messageBn: 'অবৈধ মোবাইল নম্বর।',
        messageEn: 'Invalid mobile number.',
      );
    }

    if (newPassword.length < 6) {
      return const AuthResult(
        success: false,
        messageBn: 'নতুন পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে।',
        messageEn: 'New password must be at least 6 characters long.',
      );
    }

    final challenge = StorageService.getOtpChallenge(canonicalPhone);
    final expiresAt = DateTime.tryParse(challenge?['expiresAt'] as String? ?? '');
    if (challenge == null ||
        challenge['verified'] != true ||
        expiresAt == null ||
        DateTime.now().isAfter(expiresAt)) {
      return const AuthResult(
        success: false,
        messageBn: 'ওটিপি যাচাইকরণ সম্পন্ন নয় বা মেয়াদ শেষ। আবার ওটিপি যাচাই করুন।',
        messageEn: 'OTP verification missing or expired. Please verify OTP again.',
      );
    }

    final newHash = SecurityUtils.hashPassword(newPassword);
    final updated = await StorageService.updateAccountPassword(canonicalPhone, newHash);
    if (!updated) {
      return const AuthResult(
        success: false,
        messageBn: 'অ্যাকাউন্ট আপডেট করতে সমস্যা হয়েছে।',
        messageEn: 'Unable to update account password.',
      );
    }

    await StorageService.clearOtpChallenge(canonicalPhone);

    _syncBackendAuth('/api/v1/auth/forgot-password/reset', {
      'phoneNumber': canonicalPhone,
      'newPassword': newPassword,
    });

    return const AuthResult(
      success: true,
      messageBn: 'পাসওয়ার্ড সফলভাবে আপডেট হয়েছে! নতুন পাসওয়ার্ড দিয়ে লগইন করুন।',
      messageEn: 'Password updated successfully! Please sign in with your new password.',
    );
  }

  /// Legacy compatibility helper (creates/loads phone account in unit tests)
  void signInWithPhone(String phone, {String? nameBn, String? nameEn}) {
    final norm = SecurityUtils.normalizeBdPhone(phone);
    final key = norm.isNotEmpty ? norm : phone.trim();
    final existing = StorageService.loadUserProfile(key);
    if (existing != null) {
      final restored = existing.copyWith(
        isLoggedIn: true,
        nameBn: (nameBn != null && nameBn.isNotEmpty) ? nameBn : existing.nameBn,
        nameEn: (nameEn != null && nameEn.isNotEmpty) ? nameEn : existing.nameEn,
      );
      userNotifier.value = restored;
      StorageService.setActiveAccountPhone(key);
      StorageService.saveUserProfile(restored);
      HealthRecordController.instance.loadForAccount(key);
      AppointmentStore.instance.loadForAccount(key);
      return;
    }

    final created = UserProfileModel.blankGuest.copyWith(
      phone: key,
      nameBn: nameBn ?? '',
      nameEn: nameEn ?? '',
      isLoggedIn: true,
      id: 'PT-${(DateTime.now().millisecondsSinceEpoch % 90000) + 10000}',
    );
    userNotifier.value = created;
    StorageService.saveAccountRecord(
      canonicalPhone: key,
      passwordHash: SecurityUtils.hashPassword('sasthyaloy_default'),
      profile: created,
    );
    StorageService.setActiveAccountPhone(key);
    StorageService.setCompletedOnboarding(true);
    HealthRecordController.instance.loadForAccount(key);
    AppointmentStore.instance.loadForAccount(key);
  }

  void updateProfile({
    required String nameBn,
    required String nameEn,
    String? phone,
    required String email,
    required int age,
    required String genderBn,
    required String genderEn,
    required String bloodGroup,
    required String emergencyContact,
    required String addressBn,
    required String addressEn,
    String? avatarId,
    String? customImagePath,
    bool clearCustomImage = false,
  }) {
    final current = userNotifier.value;
    final resolvedPhone = (phone != null && phone.isNotEmpty) ? phone : current.phone;
    final normPhone = SecurityUtils.normalizeBdPhone(resolvedPhone);
    final accountPhone = normPhone.isNotEmpty ? normPhone : resolvedPhone;

    final updated = UserProfileModel(
      id: (current.id.isEmpty || current.id == 'GUEST-00')
          ? 'PT-${(DateTime.now().millisecondsSinceEpoch % 90000) + 10000}'
          : current.id,
      nameBn: nameBn,
      nameEn: nameEn,
      phone: accountPhone,
      email: email,
      age: age,
      genderBn: genderBn,
      genderEn: genderEn,
      bloodGroup: bloodGroup,
      emergencyContact: emergencyContact,
      addressBn: addressBn,
      addressEn: addressEn,
      isLoggedIn: true,
      familyMembers: current.familyMembers,
      activeMemberId: current.activeMemberId,
      avatarId: avatarId ?? current.avatarId,
      customImagePath: clearCustomImage ? null : (customImagePath ?? current.customImagePath),
    );
    userNotifier.value = updated;
    StorageService.saveUserProfile(updated);
    StorageService.setCompletedOnboarding(true);
  }

  void addFamilyMember(FamilyMember member) {
    final current = userNotifier.value;
    final updatedList = List<FamilyMember>.from(current.familyMembers)..add(member);
    final updated = current.copyWith(
      familyMembers: updatedList,
      activeMemberId: current.activeMemberId.isEmpty ? member.id : current.activeMemberId,
    );
    userNotifier.value = updated;
    StorageService.saveUserProfile(updated);
  }

  void removeFamilyMember(String memberId) {
    final current = userNotifier.value;
    final updatedList = current.familyMembers.where((m) => m.id != memberId).toList();
    final activeId = current.activeMemberId == memberId
        ? (updatedList.isNotEmpty ? updatedList.first.id : 'self')
        : current.activeMemberId;
    final updated = current.copyWith(
      familyMembers: updatedList,
      activeMemberId: activeId,
    );
    userNotifier.value = updated;
    StorageService.saveUserProfile(updated);
  }

  void switchFamilyMember(String memberId) {
    final updated = userNotifier.value.copyWith(activeMemberId: memberId);
    userNotifier.value = updated;
    StorageService.saveUserProfile(updated);
  }

  void signOut() {
    userNotifier.value = UserProfileModel.blankGuest;
    StorageService.clearAuthSession();
    HealthRecordController.instance.loadForAccount(null);
    AppointmentStore.instance.loadForAccount(null);
  }

  void _syncBackendAuth(String path, Map<String, dynamic> body) {
    if (kIsWeb || PlatformUtils.isFlutterTest) return;
    Future(() async {
      try {
        await http
            .post(
              Uri.parse('$_backendBaseUrl$path'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        // Standalone mobile APK functions completely from persistent local DB if backend URL is offline
      }
    });
  }
}
