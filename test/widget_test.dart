import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sasthyaloy/core/constants/app_strings.dart';
import 'package:sasthyaloy/core/services/storage_service.dart';
import 'package:sasthyaloy/core/utils/security_utils.dart';
import 'package:sasthyaloy/features/doctors/domain/models/doctor_model.dart';
import 'package:sasthyaloy/features/appointments/domain/models/appointment_model.dart';
import 'package:sasthyaloy/features/auth/domain/controllers/auth_controller.dart';
import 'package:sasthyaloy/features/auth/domain/models/user_profile_model.dart';
import 'package:sasthyaloy/features/auth/presentation/screens/phone_auth_screen.dart';
import 'package:sasthyaloy/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:sasthyaloy/features/my_health/domain/controllers/health_record_controller.dart';
import 'package:sasthyaloy/features/my_health/domain/models/health_record_model.dart';
import 'package:sasthyaloy/features/voice_ai/domain/models/symptom_triage_model.dart';
import 'package:sasthyaloy/features/teleconsultation/domain/models/payment_model.dart';
import 'package:sasthyaloy/features/teleconsultation/presentation/screens/payment_checkout_screen.dart';
import 'package:sasthyaloy/features/teleconsultation/presentation/screens/video_consultation_room_screen.dart';
import 'package:sasthyaloy/features/teleconsultation/presentation/screens/post_consultation_summary_screen.dart';
import 'package:sasthyaloy/features/navigation/presentation/screens/main_shell_screen.dart';
import 'package:sasthyaloy/features/onboarding/presentation/screens/language_selection_screen.dart';
import 'package:sasthyaloy/features/menu/presentation/screens/menu_screen.dart';
import 'package:sasthyaloy/features/auth/presentation/screens/edit_profile_screen.dart';
import 'package:sasthyaloy/features/auth/presentation/widgets/profile_avatar_widget.dart';
import 'package:sasthyaloy/core/services/emergency_call_service.dart';
import 'package:sasthyaloy/core/services/symptom_correction_service.dart';
import 'package:sasthyaloy/core/services/gemini_service.dart';
import 'package:sasthyaloy/core/services/openrouter_service.dart';
import 'package:sasthyaloy/core/services/tts_service.dart';
import 'package:sasthyaloy/core/services/speech_service.dart';
import 'package:sasthyaloy/features/voice_ai/presentation/screens/voice_ai_screen.dart';

void main() {
  test('Sasthyaloy brand identity test', () {
    expect(AppStrings.appNameBn, 'স্বাস্থ্যালয়');
    expect(AppStrings.appNameEn, 'Sasthyaloy');
  });

  test('Sasthyaloy doctor directory test', () {
    final doctors = DoctorModel.sampleDoctors;
    expect(doctors.isNotEmpty, true);
    expect(doctors.any((d) => d.id == 'doc_1'), true);
  });

  test('Sasthyaloy appointment store test', () {
    final initialCount = AppointmentStore.instance.appointments.value.length;
    const testApt = AppointmentModel(
      id: 'apt_test',
      doctorId: 'doc_1',
      doctorNameBn: 'ডা. টেস্ট',
      doctorNameEn: 'Dr. Test',
      specialityBn: 'টেস্ট',
      specialityEn: 'Test',
      date: 'Today',
      time: '10:00 AM',
      hospitalBn: 'টেস্ট হাসপাতাল',
      hospitalEn: 'Test Hospital',
      fee: 500,
      isVideo: false,
      statusBn: 'নিশ্চিতকৃত',
      statusEn: 'Confirmed',
      serialNumber: '#TEST-01',
    );
    AppointmentStore.instance.addAppointment(testApt);
    expect(AppointmentStore.instance.appointments.value.length, initialCount + 1);
  });

  test('Sasthyaloy auth controller initial blank state & dynamic profile test', () {
    final controller = AuthController.instance;

    // 1. Initial / Logged out state is blank
    controller.signOut();
    expect(controller.isLoggedIn, false);
    expect(controller.currentUser.nameEn, '');
    expect(controller.currentUser.familyMembers.isEmpty, true);

    // 2. Dynamic sign in / profile creation
    controller.signInWithPhone('+8801700000000', nameBn: 'শাখাওয়াত হোসেন', nameEn: 'Sakhawat Hossen');
    expect(controller.isLoggedIn, true);
    expect(controller.currentUser.phone, '+8801700000000');
    expect(controller.currentUser.nameEn, 'Sakhawat Hossen');

    // 3. Dynamic family member addition
    const member = FamilyMember(
      id: 'fam_test',
      nameBn: 'নুসরাত জাহান',
      nameEn: 'Nusrat Jahan',
      relationBn: 'স্ত্রী',
      relationEn: 'Spouse',
      age: 25,
      bloodGroup: 'O+',
    );
    controller.addFamilyMember(member);
    expect(controller.currentUser.familyMembers.length, 1);
    expect(controller.currentUser.familyMembers.first.nameEn, 'Nusrat Jahan');
  });

  test('Sasthyaloy storage service persistent session test', () {
    StorageService.setCompletedOnboarding(true);
    expect(StorageService.hasCompletedOnboarding(), true);
  });

  test('Sasthyaloy health records & vitals test', () {
    final controller = HealthRecordController.instance;
    controller.addVitalSign(
      const VitalSignRecord(
        id: 'vt_test',
        systolicBp: 122,
        diastolicBp: 82,
        bloodGlucose: 5.5,
        heartRate: 75,
        spO2: 99,
        temperature: 98.4,
        weightKg: 68.0,
        recordedDate: 'Today',
        recordedTime: '09:00 AM',
        notes: 'Normal',
      ),
    );
    expect(controller.vitalsNotifier.value.isNotEmpty, true);
  });

  test('Multi-user account registration, isolation & OTP password recovery test', () async {
    StorageService.clearAllForTesting();
    final auth = AuthController.instance;
    auth.signOut();

    // 1. Account number is strictly required (invalid/blank numbers rejected)
    expect(SecurityUtils.normalizeBdPhone('01712345678'), '+8801712345678');
    expect(SecurityUtils.normalizeBdPhone('12345'), '');
    final badReg = await auth.registerAccount(
      rawPhone: 'invalid-phone',
      password: 'password123',
      fullName: 'Test User',
    );
    expect(badReg.success, false);

    // 2. Register User A directly without 2-step OTP
    final regA = await auth.registerAccount(
      rawPhone: '01711111111',
      password: 'userAPass1',
      fullName: 'User Alpha',
    );
    expect(regA.success, true);
    expect(auth.currentUser.phone, '+8801711111111');

    // Add isolated data for User A (vitals, appointment, family member, chat history)
    HealthRecordController.instance.addVitalSign(
      const VitalSignRecord(
        id: 'vt_alpha',
        systolicBp: 138,
        diastolicBp: 88,
        bloodGlucose: 6.2,
        heartRate: 80,
        spO2: 98,
        temperature: 98.6,
        weightKg: 70.0,
        recordedDate: 'Today',
        recordedTime: '10:00 AM',
        notes: 'Alpha BP reading',
      ),
    );
    AppointmentStore.instance.addAppointment(
      const AppointmentModel(
        id: 'apt_alpha',
        doctorId: 'doc_1',
        doctorNameBn: 'ডা. আলফা',
        doctorNameEn: 'Dr. Alpha',
        specialityBn: 'কার্ডিওলজি',
        specialityEn: 'Cardiology',
        date: 'Today',
        time: '11:00 AM',
        hospitalBn: 'স্কয়ার',
        hospitalEn: 'Square',
        fee: 800,
        isVideo: true,
        statusBn: 'নিশ্চিতকৃত',
        statusEn: 'Confirmed',
        serialNumber: '#A-1',
      ),
    );
    await StorageService.saveChatSession(
      const ChatSessionModel(
        id: 'chat_alpha_1',
        title: 'Alpha Private Chat',
        createdAt: '2026-11-29T00:00:00Z',
        updatedAt: '2026-11-29T00:00:00Z',
        messages: [
          AiChatMessage(id: 'm1', sender: 'user', text: 'Alpha symptom', timestamp: '10:00'),
        ],
      ),
    );

    // 3. Sign out User A and Register User B -> must have completely clean separate database
    auth.signOut();
    expect(auth.isLoggedIn, false);

    final regB = await auth.registerAccount(
      rawPhone: '01822222222',
      password: 'userBPass1',
      fullName: 'User Beta',
    );
    expect(regB.success, true);
    expect(auth.currentUser.phone, '+8801822222222');
    expect(HealthRecordController.instance.vitalsNotifier.value.isEmpty, true);
    expect(AppointmentStore.instance.appointments.value.isEmpty, true);
    expect(StorageService.getChatSessions().isEmpty, true);

    // 4. Forgot Password + Auto-OTP + Cross-Check + New Password DB Update for User A
    auth.signOut();

    final unknownOtpReq = await auth.requestPasswordResetOtp('01999999999');
    expect(unknownOtpReq.success, false);

    final otpReq = await auth.requestPasswordResetOtp('01711111111');
    expect(otpReq.success, true);
    expect(otpReq.dispatchedOtp?.length, 6);

    final wrongOtpVerify = await auth.verifyPasswordResetOtp(
      rawPhone: '01711111111',
      enteredOtp: otpReq.dispatchedOtp == '000000' ? '111111' : '000000',
    );
    expect(wrongOtpVerify.success, false);

    final rightOtpVerify = await auth.verifyPasswordResetOtp(
      rawPhone: '01711111111',
      enteredOtp: otpReq.dispatchedOtp!,
    );
    expect(rightOtpVerify.success, true);

    final resetRes = await auth.resetPasswordWithVerifiedOtp(
      rawPhone: '01711111111',
      newPassword: 'newAlphaPass99',
    );
    expect(resetRes.success, true);

    // Old password fails; new password logs in & restores ALL User A data intact!
    final oldPassLogin = await auth.loginWithPassword(
      rawPhone: '01711111111',
      password: 'userAPass1',
    );
    expect(oldPassLogin.success, false);

    final newPassLogin = await auth.loginWithPassword(
      rawPhone: '01711111111',
      password: 'newAlphaPass99',
    );
    expect(newPassLogin.success, true);
    expect(auth.currentUser.nameEn, 'User Alpha');
    expect(HealthRecordController.instance.vitalsNotifier.value.any((v) => v.id == 'vt_alpha'), true);
    expect(AppointmentStore.instance.appointments.value.any((a) => a.id == 'apt_alpha'), true);
    expect(StorageService.getChatSessions().any((c) => c.id == 'chat_alpha_1'), true);

    const authWidget = PhoneAuthScreen();
    const forgotWidget = ForgotPasswordScreen();
    expect(authWidget.initialIsSignUp, false);
    expect(forgotWidget.initialPhone, null);
  });

  test('Sasthyaloy voice AI clinical triage test', () {
    final emergencyResult = ClinicalTriageEngine.analyzeSymptoms('আমার বুকে তীব্র ব্যথা ও শ্বাসকষ্ট', true);
    expect(emergencyResult.isEmergency, true);

    final routineResult = ClinicalTriageEngine.analyzeSymptoms('আমার হালকা জ্বর ও কাশি হচ্ছে', true);
    expect(routineResult.isEmergency, false);
  });

  test('Sasthyaloy payment & teleconsultation test', () {
    const receipt = TransactionReceipt(
      transactionId: 'TRX-BK948201',
      appointmentId: 'apt_101',
      doctorNameBn: 'অধ্যাপক ডা. তানভীর আহমেদ',
      doctorNameEn: 'Prof. Dr. Tanvir Ahmed',
      paymentMethod: 'bKash',
      doctorFee: 800,
      platformFee: 50,
      totalAmount: 850,
      date: 'Today',
      status: 'Success',
    );
    expect(receipt.totalAmount, 850);
    expect(receipt.paymentMethod, 'bKash');
  });

  testWidgets('Sasthyaloy teleconsultation screens instantiation test', (tester) async {
    const paymentScreen = PaymentCheckoutScreen(
      appointmentId: 'apt_101',
      doctorNameBn: 'ডা. টেস্ট',
      doctorNameEn: 'Dr. Test',
      specialityBn: 'কার্ডিওলজিস্ট',
      specialityEn: 'Cardiologist',
      fee: 800,
      isVideo: true,
    );
    expect(paymentScreen.fee, 800);

    const videoScreen = VideoConsultationRoomScreen(
      doctorNameBn: 'ডা. টেস্ট',
      doctorNameEn: 'Dr. Test',
      specialityBn: 'কার্ডিওলজিস্ট',
      specialityEn: 'Cardiologist',
    );
    expect(videoScreen.doctorNameBn, 'ডা. টেস্ট');

    const summaryScreen = PostConsultationSummaryScreen(
      doctorNameBn: 'ডা. টেস্ট',
      doctorNameEn: 'Dr. Test',
      specialityBn: 'কার্ডিওলজিস্ট',
      specialityEn: 'Cardiologist',
      callDuration: '12:35',
    );
    expect(summaryScreen.callDuration, '12:35');
  });

  testWidgets('Sasthyaloy back navigation & PopScope shell tests', (tester) async {
    const shellScreen = MainShellScreen(initialIndex: 0);
    expect(shellScreen.initialIndex, 0);

    const langScreenNormal = LanguageSelectionScreen();
    expect(langScreenNormal.isFromSettings, false);

    const langScreenSettings = LanguageSelectionScreen(isFromSettings: true);
    expect(langScreenSettings.isFromSettings, true);
  });

  testWidgets('Sasthyaloy menu, profile, and avatar widget sanity test', (tester) async {
    const menuScreen = MenuScreen();
    expect(menuScreen.key, null);

    const editProfileScreen = EditProfileScreen();
    expect(editProfileScreen.key, null);

    const avatarWidget = ProfileAvatarWidget(avatarId: 'avatar_1', size: 60, iconSize: 30);
    expect(avatarWidget.avatarId, 'avatar_1');
    expect(avatarWidget.size, 60);

    const customAvatar = ProfileAvatarWidget(avatarId: 'avatar_1', customImagePath: 'path/to/img.jpg', size: 60, iconSize: 30);
    expect(customAvatar.customImagePath, 'path/to/img.jpg');

    expect(ProfileAvatarInfo.all.length, 8);
    for (final avatar in ProfileAvatarInfo.all) {
      expect(avatar.id.isNotEmpty, true);
      expect(avatar.titleBn.isNotEmpty, true);
      expect(avatar.titleEn.isNotEmpty, true);
    }
  });

  test('Sasthyaloy emergency call phone cleaner test', () {
    expect(EmergencyCallService.cleanPhoneNumber('999'), '999');
    expect(EmergencyCallService.cleanPhoneNumber('16263'), '16263');
    expect(EmergencyCallService.cleanPhoneNumber('01811458524'), '01811458524');
    expect(EmergencyCallService.cleanPhoneNumber('02-55165088'), '0255165088');
    expect(EmergencyCallService.cleanPhoneNumber('+880 1819-876543'), '+8801819876543');
    expect(EmergencyCallService.cleanPhoneNumber(' (02) 5516-5088 '), '0255165088');
  });

  test('Sasthyaloy symptom auto-correction service test', () {
    final service = SymptomCorrectionService.instance;

    // 1. Banglish phonetic correction
    final banglishChest = service.correctSymptomText('buke betha', true);
    expect(banglishChest.contains('বুকে'), true);

    final banglishHead = service.correctSymptomText('matha betha', true);
    expect(banglishHead.contains('মাথাব্যথা'), true);

    // 2. English symptom normalization & typo correction
    final englishChest = service.correctSymptomText('chest pain', false);
    expect(englishChest.toLowerCase().contains('chest pain'), true);

    final englishHeadake = service.correctSymptomText('i have headake', true);
    expect(englishHeadake.toLowerCase().contains('headache'), true);

    // 3. Filler word removal
    final cleaned = service.correctSymptomText('um uh kashi', true);
    expect(cleaned.contains('um'), false);
    expect(cleaned.contains('কাশি'), true);
  });

  test('Sasthyaloy OpenRouter AI service test', () async {
    final aiService = OpenRouterService.instance;

    final emergencyResp = await aiService.queryMedicalAssistant(
      userQuery: 'আমার বুকে তীব্র ব্যথা ও চাপ লাগছে',
      isBangla: true,
    );
    expect(emergencyResp.isEmergency, true);

    final routineResp = await aiService.queryMedicalAssistant(
      userQuery: 'হালকা ঠান্ডা ও কাশি',
      isBangla: true,
    );
    expect(routineResp.isEmergency, false);
    expect(routineResp.homeRemedies.isNotEmpty, true);
  });

  test('Sasthyaloy Google Gemini AI service test', () async {
    final geminiService = GeminiService.instance;

    final emergencyResp = await geminiService.queryMedicalAssistant(
      userQuery: 'আমার বুকে তীব্র ব্যথা ও চাপ লাগছে',
      isBangla: true,
    );
    expect(emergencyResp.isEmergency, true);

    final routineResp = await geminiService.queryMedicalAssistant(
      userQuery: 'হালকা ঠান্ডা ও কাশি',
      isBangla: true,
    );
    expect(routineResp.isEmergency, false);
    expect(routineResp.homeRemedies.isNotEmpty, true);

    // Multi-turn chat model history test
    const chatHistory = [
      AiChatMessage(
        id: 'msg_hist_1',
        sender: 'user',
        text: 'আমার নাম শাফিন',
        timestamp: '10:00 AM',
      ),
      AiChatMessage(
        id: 'msg_hist_2',
        sender: 'ai',
        text: 'নমস্কার শাফিন। স্বাস্থ্যালয়ে স্বাগতম।',
        timestamp: '10:00 AM',
      ),
    ];
    final followUpResp = await geminiService.queryMedicalAssistant(
      userQuery: 'আমার পেটে ব্যথা করছে',
      isBangla: true,
      chatHistory: chatHistory,
    );
    expect(followUpResp.text.isNotEmpty, true);
  });

  test('Sasthyaloy TTS service text cleansing & state test', () async {
    final cleaned = TtsService.cleanTextForSpeech(
      '**জরুরি পরামর্শ:**\n- ১. পর্যাপ্ত পানি পান করুন\n• বিশ্রাম নিন',
    );
    expect(cleaned.contains('**'), false);
    expect(cleaned.contains('- '), false);
    expect(cleaned.contains('• '), false);

    await TtsService.instance.toggleSpeak(
      messageId: 'test_msg_101',
      text: 'হ্যালো স্বাস্থ্যালয়',
      isBangla: true,
    );
    expect(TtsService.instance.isPlaying, true);
    expect(TtsService.instance.currentSpeakingId, 'test_msg_101');

    await TtsService.instance.stop();
    expect(TtsService.instance.isPlaying, false);
    expect(TtsService.instance.currentSpeakingId, null);
  });

  test('Sasthyaloy Speech recognition service test', () async {
    final speechService = SpeechService.instance;
    final initSuccess = await speechService.initialize();
    expect(initSuccess, true);

    final started = await speechService.startListening(
      onResult: (text, isFinal) {},
      isBangla: true,
    );
    expect(started, true);
    expect(speechService.isListening, true);

    await speechService.stopListening();
    expect(speechService.isListening, false);
  });

  test('Sasthyaloy clinical triage headache vs fever vs greeting test', () {
    // 1. Headache should NEVER return fever or flu advice
    final headacheResult = ClinicalTriageEngine.analyzeSymptoms('আমার তীব্র মাথাব্যথা করছে', true);
    expect(headacheResult.isEmergency, false);
    expect(headacheResult.recommendedSpecialist?.contains('নিউরোলজিস্ট') ?? false, true);
    expect(headacheResult.text.contains('মাথাব্যথা'), true);
    expect(headacheResult.text.contains('১০১°F'), false);

    final headakeEngResult = ClinicalTriageEngine.analyzeSymptoms('i have headake', false);
    expect(headakeEngResult.isEmergency, false);
    expect(headakeEngResult.recommendedSpecialist?.contains('Neurologist') ?? false, true);
  });

  test('Sasthyaloy Gemini chatbot parsing, thought filtering & MIME detection test', () {
    // 1. Filters out internal thought parts and reads real Bengali answer
    final fakeApiJson = {
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': 'Thinking process: user greeted me...', 'thought': true},
              {'text': 'আমি ভালো আছি, ধন্যবাদ! আপনি কেমন আছেন?'},
            ]
          }
        }
      ]
    };
    final extracted = GeminiService.extractCandidateText(fakeApiJson);
    expect(extracted, 'আমি ভালো আছি, ধন্যবাদ! আপনি কেমন আছেন?');

    // 2. Casual greeting chatbot reply should NOT inject dummy doctor booking or dummy remedies
    final casualMsg = GeminiService.parseChatbotResponse(
      rawText: 'আমি ভালো আছি! আপনার শরীর কেমন?',
      userQuery: 'kmn aso?',
      isBangla: true,
      timeStr: '19:30',
    );
    expect(casualMsg.isEmergency, false);
    expect(casualMsg.recommendedSpecialist, null);
    expect(casualMsg.homeRemedies.isEmpty, true);

    // 3. Symptom query should still recommend specialist & parse bullet points
    final symptomMsg = GeminiService.parseChatbotResponse(
      rawText: 'মাথাব্যথার জন্য:\n- পর্যাপ্ত পানি পান করুন\n- বিশ্রাম নিন',
      userQuery: 'আমার মাথা ব্যথা করছে',
      isBangla: true,
      timeStr: '19:31',
    );
    expect(symptomMsg.recommendedSpecialist?.contains('নিউরোলজিস্ট') ?? false, true);
    expect(symptomMsg.homeRemedies.length, 2);

    // 4. Multimodal image MIME detection
    final pngHeader = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A]);
    final jpgHeader = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
    expect(GeminiService.detectImageMimeType(pngHeader), 'image/png');
    expect(GeminiService.detectImageMimeType(jpgHeader), 'image/jpeg');

    // 5. SymptomCorrectionService does NOT corrupt normal sentences containing 'like' or 'jor'
    final normalSentence = SymptomCorrectionService.instance
        .correctSymptomText('This is a major question like diet tips', false);
    expect(normalSentence.contains('major'), true);
    expect(normalSentence.contains('like'), true);
  });

  test('Sasthyaloy clinical triage greeting & image test', () {
    // 2. Greeting should return polite welcome
    final greetingResult = ClinicalTriageEngine.analyzeSymptoms('hi', true);
    expect(greetingResult.text.contains('স্বাগতম'), true);

    // 3. Image attachment triage
    final imageResult = ClinicalTriageEngine.analyzeSymptoms(
      'ত্বকে র‍্যাশ উঠেছে',
      true,
      imagePath: 'test_path.jpg',
    );
    expect(imageResult.recommendedSpecialist?.contains('চর্ম') ?? false, true);
  });

  test('Sasthyaloy persistent chat session storage test', () async {
    const session = ChatSessionModel(
      id: 'session_test_999',
      title: 'মাথাব্যথা পরামর্শ',
      createdAt: '2026-11-15T15:30:00Z',
      updatedAt: '2026-11-15T15:30:00Z',
      messages: [
        AiChatMessage(
          id: 'msg_1',
          sender: 'user',
          text: 'আমার তীব্র মাথাব্যথা',
          timestamp: '03:30 PM',
        ),
        AiChatMessage(
          id: 'msg_2',
          sender: 'ai',
          text: 'বিশ্রাম নিন ও পানি পান করুন',
          timestamp: '03:30 PM',
        ),
      ],
    );

    await StorageService.saveChatSession(session);
    final sessions = StorageService.getChatSessions();
    expect(sessions.any((s) => s.id == 'session_test_999'), true);

    final retrieved = sessions.firstWhere((s) => s.id == 'session_test_999');
    expect(retrieved.title, 'মাথাব্যথা পরামর্শ');
    expect(retrieved.messages.length, 2);

    await StorageService.deleteChatSession('session_test_999');
    final afterDelete = StorageService.getChatSessions();
    expect(afterDelete.any((s) => s.id == 'session_test_999'), false);
  });

  testWidgets('Sasthyaloy Voice AI screen instantiation test', (tester) async {
    const voiceScreen = VoiceAiScreen();
    expect(voiceScreen.key, null);
  });
}
