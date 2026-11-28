import 'package:flutter/foundation.dart';
import '../../../../core/services/storage_service.dart';
import '../models/health_record_model.dart';

/// Per-user isolated health record controller.
/// Loads and persists Lab Reports, Vital Signs, and Prescriptions scoped exclusively
/// to the currently authenticated user's account phone number.
class HealthRecordController {
  HealthRecordController._();
  static final HealthRecordController instance = HealthRecordController._();

  String? _activeAccountPhone;

  final ValueNotifier<List<LabReport>> labReportsNotifier =
      ValueNotifier<List<LabReport>>(_defaultTemplateReports);

  final ValueNotifier<List<VitalSignRecord>> vitalsNotifier =
      ValueNotifier<List<VitalSignRecord>>(_defaultTemplateVitals);

  final ValueNotifier<List<PrescriptionRecord>> prescriptionsNotifier =
      ValueNotifier<List<PrescriptionRecord>>(_defaultTemplatePrescriptions);

  /// Load all health records strictly for [canonicalPhone].
  /// Passing null or empty clears user-specific records cleanly.
  void loadForAccount(String? canonicalPhone) {
    if (canonicalPhone == null || canonicalPhone.isEmpty) {
      _activeAccountPhone = null;
      labReportsNotifier.value = [];
      vitalsNotifier.value = [];
      prescriptionsNotifier.value = [];
      return;
    }

    _activeAccountPhone = canonicalPhone;
    final bucket = StorageService.getUserBucket(canonicalPhone);

    final rawReports = bucket['labReports'] as List<dynamic>?;
    labReportsNotifier.value = rawReports
            ?.map((e) => LabReport.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];

    final rawVitals = bucket['vitals'] as List<dynamic>?;
    vitalsNotifier.value = rawVitals
            ?.map((e) => VitalSignRecord.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];

    final rawRx = bucket['prescriptions'] as List<dynamic>?;
    prescriptionsNotifier.value = rawRx
            ?.map((e) => PrescriptionRecord.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];
  }

  void _persistHealthBucket() {
    final key = _activeAccountPhone ?? StorageService.getActiveAccountPhone();
    if (key == null || key.isEmpty) return;
    StorageService.updateUserBucketField(
      key,
      'labReports',
      labReportsNotifier.value.map((r) => r.toJson()).toList(),
    );
    StorageService.updateUserBucketField(
      key,
      'vitals',
      vitalsNotifier.value.map((v) => v.toJson()).toList(),
    );
    StorageService.updateUserBucketField(
      key,
      'prescriptions',
      prescriptionsNotifier.value.map((p) => p.toJson()).toList(),
    );
  }

  void addVitalSign(VitalSignRecord record) {
    final list = List<VitalSignRecord>.from(vitalsNotifier.value);
    list.insert(0, record);
    vitalsNotifier.value = list;
    _persistHealthBucket();
  }

  void addLabReport(LabReport report) {
    final list = List<LabReport>.from(labReportsNotifier.value);
    list.insert(0, report);
    labReportsNotifier.value = list;
    _persistHealthBucket();
  }

  void addPrescription(PrescriptionRecord prescription) {
    final list = List<PrescriptionRecord>.from(prescriptionsNotifier.value);
    list.insert(0, prescription);
    prescriptionsNotifier.value = list;
    _persistHealthBucket();
  }

  void toggleDownloadReport(String id) {
    final list = List<LabReport>.from(labReportsNotifier.value);
    final idx = list.indexWhere((r) => r.id == id);
    if (idx != -1) {
      final current = list[idx];
      list[idx] = current.copyWith(isDownloaded: !current.isDownloaded);
      labReportsNotifier.value = list;
      _persistHealthBucket();
    }
  }

  static final List<LabReport> _defaultTemplateReports = [
    const LabReport(
      id: 'rpt_01',
      testNameBn: 'কমপ্লিট ব্লাড কাউন্ট (CBC Routine)',
      testNameEn: 'Complete Blood Count (CBC Routine)',
      categoryBn: 'ল্যাবরেটরি টেস্ট',
      categoryEn: 'Laboratory',
      hospitalBn: 'পপুলার ডায়াগনস্টিক সেন্টার, ধানমন্ডি',
      hospitalEn: 'Popular Diagnostic Centre, Dhanmondi',
      date: '10 Nov 2026',
      referringDoctorBn: 'ডা. রফিকুল ইসলাম',
      referringDoctorEn: 'Dr. Rafiqul Islam',
      status: 'Normal',
      fileSize: '1.4 MB',
      isDownloaded: true,
      parameters: [
        TestParameter(
          name: 'Hemoglobin (Hb)',
          result: '14.2',
          unit: 'g/dL',
          referenceRange: '13.0 - 17.5',
          isAbnormal: false,
        ),
        TestParameter(
          name: 'Total WBC Count',
          result: '7,800',
          unit: '/cumm',
          referenceRange: '4,000 - 11,000',
          isAbnormal: false,
        ),
      ],
    ),
  ];

  static final List<VitalSignRecord> _defaultTemplateVitals = [
    const VitalSignRecord(
      id: 'vt_01',
      systolicBp: 120,
      diastolicBp: 80,
      bloodGlucose: 5.6,
      heartRate: 74,
      spO2: 98,
      temperature: 98.4,
      weightKg: 68.5,
      recordedDate: 'আজ (Today)',
      recordedTime: '08:30 AM',
      notes: 'নিয়ন্ত্রিত ও স্বাভাবিক রিডিং',
    ),
  ];

  static final List<PrescriptionRecord> _defaultTemplatePrescriptions = [
    const PrescriptionRecord(
      id: 'rx_01',
      doctorNameBn: 'অধ্যাপক ডা. তানভীর আহমেদ',
      doctorNameEn: 'Prof. Dr. Tanvir Ahmed',
      degrees: 'MBBS, FCPS (Cardiology), MD',
      hospitalBn: 'স্কয়ার হাসপাতাল, পান্থপথ, ঢাকা',
      hospitalEn: 'Square Hospital, Panthapath, Dhaka',
      date: '10 Nov 2026',
      diagnosisBn: 'প্রাথমিক স্বাস্থ্য পরীক্ষা',
      diagnosisEn: 'Routine Wellness Assessment',
      adviceBn: 'প্রতিদিন ৩০ মিনিট হাঁটুন এবং পর্যাপ্ত বিশুদ্ধ পানি পান করুন।',
      adviceEn: 'Walk 30 minutes daily and maintain adequate hydration.',
      medicines: [
        PrescribedMedicine(
          name: 'Cap. Seclo 20mg',
          generic: 'Omeprazole',
          dosage: '১ + ০ + ১',
          instructionBn: 'খাবারের ৩০ মিনিট পূর্বে',
          instructionEn: '30 mins before breakfast and dinner',
          duration: '১৪ দিন (14 Days)',
          beforeMeal: true,
        ),
      ],
    ),
  ];
}
