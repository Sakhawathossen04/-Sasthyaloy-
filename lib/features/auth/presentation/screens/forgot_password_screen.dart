import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_locale_controller.dart';
import '../../../../core/utils/security_utils.dart';
import '../../domain/controllers/auth_controller.dart';

/// Three-stage Password Recovery Portal:
/// Step 1: Enter registered phone/account number -> DB lookup + auto-dispatch 6-digit OTP
/// Step 2: Cross-check 6-digit OTP against hashed DB challenge (with countdown & retry limit)
/// Step 3: Set new password -> Hash & persist into database -> Sign in with new password
class ForgotPasswordScreen extends StatefulWidget {
  final String? initialPhone;
  const ForgotPasswordScreen({super.key, this.initialPhone});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final List<TextEditingController> _otpControllers =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());
  final TextEditingController _newPassController = TextEditingController();
  final TextEditingController _confirmPassController = TextEditingController();

  int _step = 0; // 0 = phone, 1 = OTP cross-check, 2 = reset password
  bool _isBusy = false;
  bool _obscureNewPass = true;
  bool _obscureConfirmPass = true;
  String? _dispatchedSmsOtp;
  String? _verifiedPhone;
  int _resendSeconds = 0;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    if (widget.initialPhone != null && widget.initialPhone!.isNotEmpty) {
      final norm = SecurityUtils.normalizeBdPhone(widget.initialPhone!);
      _phoneController.text =
          norm.isNotEmpty ? '0${norm.substring(4)}' : widget.initialPhone!;
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phoneController.dispose();
    for (final c in _otpControllers) {
      c.dispose();
    }
    for (final f in _otpFocusNodes) {
      f.dispose();
    }
    _newPassController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds > 0) {
        setState(() => _resendSeconds--);
      } else {
        timer.cancel();
      }
    });
  }

  void _showFeedback(String msg, {bool isError = false}) {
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

  Future<void> _handleSendOtp(bool isBn) async {
    setState(() => _isBusy = true);
    final res = await AuthController.instance.requestPasswordResetOtp(
      _phoneController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (!res.success) {
      _showFeedback(isBn ? res.messageBn : res.messageEn, isError: true);
      return;
    }

    for (final c in _otpControllers) {
      c.clear();
    }

    setState(() {
      _verifiedPhone = SecurityUtils.normalizeBdPhone(_phoneController.text.trim());
      _dispatchedSmsOtp = res.dispatchedOtp;
      _step = 1;
    });
    _startResendCountdown();
    _showFeedback(isBn ? res.messageBn : res.messageEn);
  }

  void _autoFillDispatchedOtp() {
    final code = _dispatchedSmsOtp;
    if (code == null || code.length != 6) return;
    for (int i = 0; i < 6; i++) {
      _otpControllers[i].text = code[i];
    }
    setState(() {});
  }

  Future<void> _handleVerifyOtp(bool isBn) async {
    final entered = _otpControllers.map((c) => c.text).join();
    setState(() => _isBusy = true);

    final res = await AuthController.instance.verifyPasswordResetOtp(
      rawPhone: _verifiedPhone ?? _phoneController.text.trim(),
      enteredOtp: entered,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (!res.success) {
      _showFeedback(isBn ? res.messageBn : res.messageEn, isError: true);
      return;
    }

    _resendTimer?.cancel();
    setState(() {
      _step = 2;
    });
    _showFeedback(isBn ? res.messageBn : res.messageEn);
  }

  Future<void> _handleSaveNewPassword(bool isBn) async {
    final newPass = _newPassController.text;
    final confirmPass = _confirmPassController.text;

    if (newPass.length < 6) {
      _showFeedback(
        isBn
            ? 'নতুন পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে।'
            : 'New password must be at least 6 characters.',
        isError: true,
      );
      return;
    }

    if (newPass != confirmPass) {
      _showFeedback(
        isBn
            ? 'দুটি পাসওয়ার্ড একরকম নয়। আবার যাচাই করুন।'
            : 'Passwords do not match. Please verify.',
        isError: true,
      );
      return;
    }

    setState(() => _isBusy = true);
    final res = await AuthController.instance.resetPasswordWithVerifiedOtp(
      rawPhone: _verifiedPhone ?? _phoneController.text.trim(),
      newPassword: newPass,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (!res.success) {
      _showFeedback(isBn ? res.messageBn : res.messageEn, isError: true);
      return;
    }

    _showFeedback(isBn ? res.messageBn : res.messageEn);
    Navigator.of(context).pop(_verifiedPhone ?? _phoneController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final isBn = AppLocaleController.instance.isBangla;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.primaryNavy),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          isBn ? 'পাসওয়ার্ড রিকভারি (OTP)' : 'Password Recovery',
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Step Progress Bar
              Row(
                children: [
                  _buildStepDot(0, isBn ? 'নম্বর' : 'Phone', isBn),
                  _buildStepLine(0),
                  _buildStepDot(1, isBn ? 'ওটিপি যাচাই' : 'Verify OTP', isBn),
                  _buildStepLine(1),
                  _buildStepDot(2, isBn ? 'নতুন পাসওয়ার্ড' : 'New Password', isBn),
                ],
              ),
              const SizedBox(height: 24),

              // Auto-Dispatched SMS Notification Banner when OTP is active
              if (_step == 1 && _dispatchedSmsOtp != null) ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0F3E6D), Color(0xFF0E7490)],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryNavy.withOpacity(0.18),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.sms_rounded, color: Colors.white, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isBn
                                  ? 'অটো-ওটিপি এসএমএস নোটিফিকেশন (Sandbox SMS)'
                                  : 'Auto-OTP SMS Notification (Sandbox SMS)',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isBn ? 'আপনার রিসেট কোড:' : 'Your Reset OTP Code:',
                                style: const TextStyle(fontSize: 11.5, color: Colors.white70),
                              ),
                              Text(
                                _dispatchedSmsOtp!,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 4,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppColors.primaryNavy,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: _autoFillDispatchedOtp,
                            icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                            label: Text(
                              isBn ? 'অটো-ফিল' : 'Auto-Fill',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // Stage 0: Phone Number Verification
              if (_step == 0) _buildPhoneStep(isBn),

              // Stage 1: 6-digit OTP Cross-Check
              if (_step == 1) _buildOtpStep(isBn),

              // Stage 2: Set New Password
              if (_step == 2) _buildNewPasswordStep(isBn),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepDot(int stepIdx, String label, bool isBn) {
    final isDone = _step > stepIdx;
    final isActive = _step == stepIdx;
    final color = isDone
        ? AppColors.emeraldGreen
        : (isActive ? AppColors.brandCyan : Colors.grey.shade300);

    return Column(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: isDone || isActive ? color : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2),
          ),
          child: Center(
            child: isDone
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text(
                    '${stepIdx + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isActive ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
            color: isActive ? AppColors.primaryNavy : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildStepLine(int leftStep) {
    final isFilled = _step > leftStep;
    return Expanded(
      child: Container(
        height: 2,
        margin: const EdgeInsets.only(bottom: 18, left: 6, right: 6),
        color: isFilled ? AppColors.emeraldGreen : Colors.grey.shade300,
      ),
    );
  }

  Widget _buildPhoneStep(bool isBn) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: AppColors.brandCyan.withOpacity(0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.lock_reset_rounded, color: AppColors.primaryNavy, size: 30),
        ),
        const SizedBox(height: 18),
        Text(
          isBn ? 'নিবন্ধিত মোবাইল নম্বর দিন' : 'Enter Registered Mobile Number',
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          isBn
              ? 'আপনার অ্যাকাউন্টের সাথে যুক্ত মোবাইল নম্বরটি দিন। ওই নম্বরে ৬-ডিজিটের একটি যাচাইকরণ ওটিপি পাঠানো হবে।'
              : 'Enter the mobile number linked to your account. We will send a 6-digit verification OTP to verify your identity.',
          style: const TextStyle(fontSize: 13.5, color: AppColors.textSecondary, height: 1.45),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.phone_android_rounded, color: AppColors.primaryNavy),
            labelText: isBn ? 'মোবাইল নম্বর (যেমন: 017XXXXXXXX)' : 'Mobile Number (017XXXXXXXX)',
            hintText: '017XXXXXXXX',
            filled: true,
            fillColor: AppColors.backgroundLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryNavy,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _isBusy ? null : () => _handleSendOtp(isBn),
            icon: _isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.send_to_mobile_rounded),
            label: Text(
              isBn ? 'ওটিপি পাঠান (Send Reset OTP)' : 'Send Reset OTP',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOtpStep(bool isBn) {
    final displayPhone = SecurityUtils.formatPhoneDisplay(_verifiedPhone ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isBn ? 'ওটিপি কোড ক্রস-চেক করুন' : 'Verify 6-Digit OTP',
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(
              displayPhone,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryNavy,
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () => setState(() => _step = 0),
              child: Text(
                isBn ? '(নম্বর পরিবর্তন)' : '(Change)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.brandCyan,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(6, (index) {
            return SizedBox(
              width: 46,
              height: 56,
              child: TextField(
                controller: _otpControllers[index],
                focusNode: _otpFocusNodes[index],
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 1,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryNavy,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                  filled: true,
                  fillColor: AppColors.backgroundLight,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.borderLight),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.brandCyan, width: 2),
                  ),
                ),
                onChanged: (value) {
                  if (value.isNotEmpty && index < 5) {
                    _otpFocusNodes[index + 1].requestFocus();
                  } else if (value.isEmpty && index > 0) {
                    _otpFocusNodes[index - 1].requestFocus();
                  }
                },
              ),
            );
          }),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              isBn ? 'কোড পাননি? ' : 'Didn\'t receive OTP? ',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            if (_resendSeconds > 0)
              Text(
                isBn ? '$_resendSeconds সেকেন্ড পর চেষ্টা করুন' : 'Resend in ${_resendSeconds}s',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryNavy,
                ),
              )
            else
              InkWell(
                onTap: _isBusy ? null : () => _handleSendOtp(isBn),
                child: Text(
                  isBn ? 'নতুন ওটিপি পাঠান' : 'Resend OTP',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.brandCyan,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryNavy,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _isBusy ? null : () => _handleVerifyOtp(isBn),
            icon: _isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.verified_user_rounded),
            label: Text(
              isBn ? 'ওটিপি যাচাই করুন (Cross-Check OTP)' : 'Verify OTP & Proceed',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNewPasswordStep(bool isBn) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.emeraldGreen.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: AppColors.emeraldGreen, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isBn
                      ? 'ওটিপি যাচাই সম্পন্ন হয়েছে। এখন নতুন পাসওয়ার্ড সেট করুন।'
                      : 'OTP verified. Set your new account password below.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.emeraldGreen,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          isBn ? 'নতুন পাসওয়ার্ড সেট করুন' : 'Create New Password',
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryNavy,
          ),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _newPassController,
          obscureText: _obscureNewPass,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.lock_outline_rounded, color: AppColors.primaryNavy),
            suffixIcon: IconButton(
              icon: Icon(_obscureNewPass ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscureNewPass = !_obscureNewPass),
            ),
            labelText: isBn ? 'নতুন পাসওয়ার্ড (কমপক্ষে ৬ অক্ষর)' : 'New Password (min 6 chars)',
            filled: true,
            fillColor: AppColors.backgroundLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _confirmPassController,
          obscureText: _obscureConfirmPass,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.lock_reset_rounded, color: AppColors.primaryNavy),
            suffixIcon: IconButton(
              icon: Icon(_obscureConfirmPass ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscureConfirmPass = !_obscureConfirmPass),
            ),
            labelText: isBn ? 'পাসওয়ার্ড নিশ্চিত করুন' : 'Confirm New Password',
            filled: true,
            fillColor: AppColors.backgroundLight,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emeraldGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _isBusy ? null : () => _handleSaveNewPassword(isBn),
            icon: _isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.save_rounded),
            label: Text(
              isBn ? 'নতুন পাসওয়ার্ড সংরক্ষণ করুন' : 'Save New Password',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}
