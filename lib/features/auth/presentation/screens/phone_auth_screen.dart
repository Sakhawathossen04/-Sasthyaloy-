import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_locale_controller.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/security_utils.dart';
import '../../../navigation/presentation/screens/main_shell_screen.dart';
import '../../domain/controllers/auth_controller.dart';
import 'forgot_password_screen.dart';

/// Professional Single-Step Account Authentication Panel:
/// - No 2-Step Verification (direct Phone/Account Number + Password)
/// - Strictly requires valid Bangladesh mobile/account number for Sign Up & Sign In
/// - Integrated Forgot Password OTP recovery link
/// - Seamless multi-user account switching on the same device
class PhoneAuthScreen extends StatefulWidget {
  final bool initialIsSignUp;
  final bool allowBack;

  const PhoneAuthScreen({
    super.key,
    this.initialIsSignUp = false,
    this.allowBack = false,
  });

  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  late bool _isSignUpMode;

  // Login controllers
  final TextEditingController _loginPhoneController = TextEditingController();
  final TextEditingController _loginPasswordController = TextEditingController();

  // Signup controllers
  final TextEditingController _signupNameController = TextEditingController();
  final TextEditingController _signupPhoneController = TextEditingController();
  final TextEditingController _signupPasswordController = TextEditingController();
  final TextEditingController _signupConfirmPasswordController = TextEditingController();

  String _selectedBloodGroup = 'B+';
  String _selectedGenderBn = 'পুরুষ';
  String _selectedGenderEn = 'Male';

  bool _obscureLoginPass = true;
  bool _obscureSignupPass = true;
  bool _obscureConfirmPass = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _isSignUpMode = widget.initialIsSignUp;
    // If no accounts registered yet on device, default cleanly to Create Account!
    if (!widget.initialIsSignUp && StorageService.getAllRegisteredPhones().isEmpty) {
      _isSignUpMode = true;
    }
  }

  @override
  void dispose() {
    _loginPhoneController.dispose();
    _loginPasswordController.dispose();
    _signupNameController.dispose();
    _signupPhoneController.dispose();
    _signupPasswordController.dispose();
    _signupConfirmPasswordController.dispose();
    super.dispose();
  }

  String _getCarrierName(String raw) {
    final norm = SecurityUtils.normalizeBdPhone(raw);
    final check = norm.isNotEmpty
        ? norm.substring(4)
        : raw.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0'), '');
    if (check.length < 2) return '';
    final prefix = check.substring(0, 2);
    switch (prefix) {
      case '17':
      case '13':
        return 'Grameenphone';
      case '18':
        return 'Robi';
      case '19':
      case '14':
        return 'Banglalink';
      case '16':
        return 'Airtel';
      case '15':
        return 'Teletalk';
      default:
        return '';
    }
  }

  void _showToast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError ? AppColors.sosRed : AppColors.emeraldGreen,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _enterMainApp() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const MainShellScreen()),
      (route) => false,
    );
  }

  Future<void> _handleLogin(bool isBn) async {
    setState(() => _isLoading = true);
    final res = await AuthController.instance.loginWithPassword(
      rawPhone: _loginPhoneController.text.trim(),
      password: _loginPasswordController.text,
    );
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (!res.success) {
      _showToast(isBn ? res.messageBn : res.messageEn, isError: true);
      return;
    }

    _showToast(isBn ? res.messageBn : res.messageEn);
    _enterMainApp();
  }

  Future<void> _handleSignUp(bool isBn) async {
    final pass = _signupPasswordController.text;
    final confirm = _signupConfirmPasswordController.text;

    if (pass != confirm) {
      _showToast(
        isBn
            ? 'পাসওয়ার্ড এবং কনফার্ম পাসওয়ার্ড একরকম নয়।'
            : 'Password and confirm password do not match.',
        isError: true,
      );
      return;
    }

    setState(() => _isLoading = true);
    final res = await AuthController.instance.registerAccount(
      rawPhone: _signupPhoneController.text.trim(),
      password: pass,
      fullName: _signupNameController.text.trim(),
      bloodGroup: _selectedBloodGroup,
      genderBn: _selectedGenderBn,
      genderEn: _selectedGenderEn,
    );
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (!res.success) {
      _showToast(isBn ? res.messageBn : res.messageEn, isError: true);
      return;
    }

    _showToast(isBn ? res.messageBn : res.messageEn);
    _enterMainApp();
  }

  Future<void> _openForgotPassword() async {
    final resetPhone = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ForgotPasswordScreen(
          initialPhone: _loginPhoneController.text.trim(),
        ),
      ),
    );

    if (resetPhone != null && resetPhone.isNotEmpty && mounted) {
      final norm = SecurityUtils.normalizeBdPhone(resetPhone);
      setState(() {
        _isSignUpMode = false;
        _loginPhoneController.text =
            norm.isNotEmpty ? '0${norm.substring(4)}' : resetPhone;
        _loginPasswordController.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = AppLocaleController.instance.isBangla;
    final savedPhones = StorageService.getAllRegisteredPhones();

    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Professional Brand Header Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                decoration: const BoxDecoration(
                  gradient: AppColors.splashGradient,
                  borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (widget.allowBack && Navigator.of(context).canPop())
                          IconButton(
                            icon: const Icon(Icons.arrow_back, color: Colors.white),
                            onPressed: () => Navigator.of(context).pop(),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.verified_user_rounded,
                                    color: AppColors.brandCyan, size: 15),
                                const SizedBox(width: 6),
                                Text(
                                  isBn ? 'নিরাপদ স্বাস্থ্য অ্যাকাউন্ট' : 'Encrypted Health ID',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        InkWell(
                          onTap: () {
                            setState(() {
                              AppLocaleController.instance.toggleLanguage();
                            });
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white.withOpacity(0.25)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.language, color: Colors.white, size: 15),
                                const SizedBox(width: 5),
                                Text(
                                  isBn ? 'English' : 'বাংলা',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.asset(
                            'assets/icon/app_logo.png',
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.16),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(Icons.local_hospital_rounded,
                                  color: Colors.white, size: 28),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isBn ? 'স্বাস্থ্যালয় (Sasthyaloy)' : 'Sasthyaloy Healthcare',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                isBn
                                    ? 'আপনার ব্যক্তিগত স্বাস্থ্য রেকর্ড ও চ্যাট হিস্ট্রি সুরক্ষিত রাখুন'
                                    : 'Isolated multi-user health portal powered by mobile ID',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.white.withOpacity(0.85),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Main Card Content
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
                child: Column(
                  children: [
                    // Login vs Create Account Segmented Tabs
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.borderLight),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildModeTab(
                              title: isBn ? 'লগইন করুন' : 'Sign In',
                              isSelected: !_isSignUpMode,
                              onTap: () => setState(() => _isSignUpMode = false),
                            ),
                          ),
                          Expanded(
                            child: _buildModeTab(
                              title: isBn ? 'নতুন অ্যাকাউন্ট' : 'Create Account',
                              isSelected: _isSignUpMode,
                              onTap: () => setState(() => _isSignUpMode = true),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Card Body
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.borderLight),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: _isSignUpMode
                          ? _buildSignUpForm(isBn)
                          : _buildLoginForm(isBn, savedPhones),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeTab({
    required String title,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryNavy : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneInputField({
    required TextEditingController controller,
    required bool isBn,
    required String label,
  }) {
    final carrier = _getCarrierName(controller.text);
    final isValid = SecurityUtils.normalizeBdPhone(controller.text).isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            prefixIcon: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Text('🇧🇩', style: TextStyle(fontSize: 18)),
                  SizedBox(width: 6),
                  Text(
                    '+880',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryNavy,
                    ),
                  ),
                ],
              ),
            ),
            suffixIcon: controller.text.isEmpty
                ? null
                : Icon(
                    isValid ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                    color: isValid ? AppColors.emeraldGreen : AppColors.warningOrange,
                    size: 20,
                  ),
            hintText: '017XXXXXXXX',
            filled: true,
            fillColor: AppColors.backgroundLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (carrier.isNotEmpty) ...[
          const SizedBox(height: 5),
          Row(
            children: [
              Icon(
                Icons.signal_cellular_alt_rounded,
                size: 13,
                color: isValid ? AppColors.emeraldGreen : AppColors.textMuted,
              ),
              const SizedBox(width: 5),
              Text(
                '$carrier • ${isValid ? (isBn ? "বৈধ অ্যাকাউন্ট নম্বর" : "Valid mobile ID") : (isBn ? "১১ সংখ্যা পূর্ণ করুন" : "Enter full 11 digits")}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isValid ? AppColors.emeraldGreen : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildLoginForm(bool isBn, List<String> savedPhones) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isBn ? 'অ্যাকাউন্টে লগইন করুন' : 'Welcome Back',
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          isBn
              ? 'আপনার মোবাইল নম্বর ও পাসওয়ার্ড দিয়ে সরাসরি প্রবেশ করুন (২-ধাপ ভেরিফিকেশন ছাড়াই)।'
              : 'Sign in directly using your registered mobile number and password.',
          style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 18),

        // Quick-select chips if saved accounts exist on this device
        if (savedPhones.isNotEmpty) ...[
          Text(
            isBn ? 'সংরক্ষিত অ্যাকাউন্ট (ট্যাপ করে নম্বর বসান):' : 'Saved Accounts on Device:',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: savedPhones.map((phone) {
                final rec = StorageService.loadUserProfile(phone);
                final name = (rec?.nameBn.isNotEmpty ?? false)
                    ? rec!.nameBn
                    : SecurityUtils.formatPhoneDisplay(phone);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    backgroundColor: AppColors.chipBackground,
                    avatar: const Icon(Icons.person_outline, size: 15, color: AppColors.primaryNavy),
                    label: Text(
                      '$name (0${phone.substring(4)})',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    onPressed: () {
                      setState(() {
                        _loginPhoneController.text = '0${phone.substring(4)}';
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
        ],

        _buildPhoneInputField(
          controller: _loginPhoneController,
          isBn: isBn,
          label: isBn ? 'মোবাইল / অ্যাকাউন্ট নম্বর *' : 'Mobile / Account Number *',
        ),
        const SizedBox(height: 16),

        Text(
          isBn ? 'পাসওয়ার্ড *' : 'Password *',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _loginPasswordController,
          obscureText: _obscureLoginPass,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.primaryNavy),
            suffixIcon: IconButton(
              icon: Icon(_obscureLoginPass ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscureLoginPass = !_obscureLoginPass),
            ),
            hintText: isBn ? 'আপনার পাসওয়ার্ড দিন' : 'Enter your password',
            filled: true,
            fillColor: AppColors.backgroundLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onSubmitted: (_) => _handleLogin(isBn),
        ),

        // Forgot Password Link -> Opens 3-Step Auto-OTP Recovery Screen
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _openForgotPassword,
            icon: const Icon(Icons.lock_reset_rounded, size: 16, color: AppColors.brandCyan),
            label: Text(
              isBn ? 'পাসওয়ার্ড ভুলে গেছেন? (OTP রিসেট)' : 'Forgot Password? Reset via OTP',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: AppColors.brandCyan,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryNavy,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _isLoading ? null : () => _handleLogin(isBn),
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Icon(Icons.login_rounded),
            label: Text(
              isBn ? 'লগইন করুন (Sign In)' : 'Sign In',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSignUpForm(bool isBn) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isBn ? 'নতুন অ্যাকাউন্ট খুলুন' : 'Create New Account',
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.brandCyan.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.brandCyan),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isBn
                      ? 'প্রতিটি মোবাইল নম্বরের জন্য সম্পূর্ণ আলাদা প্রোফাইল, হেলথ রেকর্ড ও চ্যাট হিস্ট্রি সংরক্ষিত থাকবে।'
                      : 'Mobile number is mandatory. Every account gets isolated storage & health history.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryNavy,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Text(
          isBn ? 'পূর্ণ নাম *' : 'Full Name *',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _signupNameController,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.person_outline_rounded, color: AppColors.primaryNavy),
            hintText: isBn ? 'যেমন: মোঃ শাকাওয়াত হোসেন' : 'e.g. Md. Sakhawat Hossen',
            filled: true,
            fillColor: AppColors.backgroundLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 14),

        _buildPhoneInputField(
          controller: _signupPhoneController,
          isBn: isBn,
          label: isBn ? 'মোবাইল নম্বর (অ্যাকাউন্ট নম্বর) *' : 'Mobile / Account Number *',
        ),
        const SizedBox(height: 14),

        // Compact Gender & Blood Group row
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isBn ? 'লিঙ্গ' : 'Gender',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade400),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedGenderBn,
                        isExpanded: true,
                        items: [
                          DropdownMenuItem(value: 'পুরুষ', child: Text(isBn ? 'পুরুষ' : 'Male')),
                          DropdownMenuItem(value: 'নারী', child: Text(isBn ? 'নারী' : 'Female')),
                          DropdownMenuItem(value: 'অন্যান্য', child: Text(isBn ? 'অন্যান্য' : 'Other')),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _selectedGenderBn = v;
                            _selectedGenderEn = v == 'পুরুষ'
                                ? 'Male'
                                : (v == 'নারী' ? 'Female' : 'Other');
                          });
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isBn ? 'রক্তের গ্রুপ' : 'Blood Group',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryNavy,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundLight,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade400),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedBloodGroup,
                        isExpanded: true,
                        items: ['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-']
                            .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedBloodGroup = v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        Text(
          isBn ? 'পাসওয়ার্ড (কমপক্ষে ৬ অক্ষর) *' : 'Password (min 6 chars) *',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _signupPasswordController,
          obscureText: _obscureSignupPass,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.primaryNavy),
            suffixIcon: IconButton(
              icon: Icon(_obscureSignupPass ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscureSignupPass = !_obscureSignupPass),
            ),
            hintText: isBn ? 'নতুন পাসওয়ার্ড দিন' : 'Enter password',
            filled: true,
            fillColor: AppColors.backgroundLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 12),

        TextField(
          controller: _signupConfirmPasswordController,
          obscureText: _obscureConfirmPass,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.lock_rounded, color: AppColors.primaryNavy),
            suffixIcon: IconButton(
              icon: Icon(_obscureConfirmPass ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscureConfirmPass = !_obscureConfirmPass),
            ),
            hintText: isBn ? 'পাসওয়ার্ড পুনরায় দিন' : 'Confirm password',
            filled: true,
            fillColor: AppColors.backgroundLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onSubmitted: (_) => _handleSignUp(isBn),
        ),
        const SizedBox(height: 20),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emeraldGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _isLoading ? null : () => _handleSignUp(isBn),
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Icon(Icons.person_add_alt_1_rounded),
            label: Text(
              isBn ? 'অ্যাকাউন্ট তৈরি করুন (Create Account)' : 'Create Account',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}
