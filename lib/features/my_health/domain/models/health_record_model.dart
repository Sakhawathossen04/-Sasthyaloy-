class TestParameter {
  final String name;
  final String result;
  final String unit;
  final String referenceRange;
  final bool isAbnormal;

  const TestParameter({
    required this.name,
    required this.result,
    required this.unit,
    required this.referenceRange,
    required this.isAbnormal,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'result': result,
        'unit': unit,
        'referenceRange': referenceRange,
        'isAbnormal': isAbnormal,
      };

  factory TestParameter.fromJson(Map<String, dynamic> json) => TestParameter(
        name: json['name'] as String? ?? '',
        result: json['result'] as String? ?? '',
        unit: json['unit'] as String? ?? '',
        referenceRange: json['referenceRange'] as String? ?? '',
        isAbnormal: json['isAbnormal'] as bool? ?? false,
      );
}

class LabReport {
  final String id;
  final String testNameBn;
  final String testNameEn;
  final String categoryBn;
  final String categoryEn;
  final String hospitalBn;
  final String hospitalEn;
  final String date;
  final String referringDoctorBn;
  final String referringDoctorEn;
  final String status; // 'Normal', 'Warning', 'Critical'
  final List<TestParameter> parameters;
  final String fileSize;
  final bool isDownloaded;

  const LabReport({
    required this.id,
    required this.testNameBn,
    required this.testNameEn,
    required this.categoryBn,
    required this.categoryEn,
    required this.hospitalBn,
    required this.hospitalEn,
    required this.date,
    required this.referringDoctorBn,
    required this.referringDoctorEn,
    required this.status,
    required this.parameters,
    required this.fileSize,
    required this.isDownloaded,
  });

  LabReport copyWith({bool? isDownloaded}) {
    return LabReport(
      id: id,
      testNameBn: testNameBn,
      testNameEn: testNameEn,
      categoryBn: categoryBn,
      categoryEn: categoryEn,
      hospitalBn: hospitalBn,
      hospitalEn: hospitalEn,
      date: date,
      referringDoctorBn: referringDoctorBn,
      referringDoctorEn: referringDoctorEn,
      status: status,
      parameters: parameters,
      fileSize: fileSize,
      isDownloaded: isDownloaded ?? this.isDownloaded,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'testNameBn': testNameBn,
        'testNameEn': testNameEn,
        'categoryBn': categoryBn,
        'categoryEn': categoryEn,
        'hospitalBn': hospitalBn,
        'hospitalEn': hospitalEn,
        'date': date,
        'referringDoctorBn': referringDoctorBn,
        'referringDoctorEn': referringDoctorEn,
        'status': status,
        'parameters': parameters.map((p) => p.toJson()).toList(),
        'fileSize': fileSize,
        'isDownloaded': isDownloaded,
      };

  factory LabReport.fromJson(Map<String, dynamic> json) => LabReport(
        id: json['id'] as String? ?? '',
        testNameBn: json['testNameBn'] as String? ?? '',
        testNameEn: json['testNameEn'] as String? ?? '',
        categoryBn: json['categoryBn'] as String? ?? '',
        categoryEn: json['categoryEn'] as String? ?? '',
        hospitalBn: json['hospitalBn'] as String? ?? '',
        hospitalEn: json['hospitalEn'] as String? ?? '',
        date: json['date'] as String? ?? '',
        referringDoctorBn: json['referringDoctorBn'] as String? ?? '',
        referringDoctorEn: json['referringDoctorEn'] as String? ?? '',
        status: json['status'] as String? ?? 'Normal',
        parameters: (json['parameters'] as List<dynamic>?)
                ?.map((e) => TestParameter.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList() ??
            const [],
        fileSize: json['fileSize'] as String? ?? '1.0 MB',
        isDownloaded: json['isDownloaded'] as bool? ?? false,
      );
}

class VitalSignRecord {
  final String id;
  final int systolicBp;
  final int diastolicBp;
  final double bloodGlucose;
  final int heartRate;
  final int spO2;
  final double temperature;
  final double weightKg;
  final String recordedDate;
  final String recordedTime;
  final String notes;

  const VitalSignRecord({
    required this.id,
    required this.systolicBp,
    required this.diastolicBp,
    required this.bloodGlucose,
    required this.heartRate,
    required this.spO2,
    required this.temperature,
    required this.weightKg,
    required this.recordedDate,
    required this.recordedTime,
    required this.notes,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'systolicBp': systolicBp,
        'diastolicBp': diastolicBp,
        'bloodGlucose': bloodGlucose,
        'heartRate': heartRate,
        'spO2': spO2,
        'temperature': temperature,
        'weightKg': weightKg,
        'recordedDate': recordedDate,
        'recordedTime': recordedTime,
        'notes': notes,
      };

  factory VitalSignRecord.fromJson(Map<String, dynamic> json) => VitalSignRecord(
        id: json['id'] as String? ?? '',
        systolicBp: (json['systolicBp'] as num?)?.toInt() ?? 0,
        diastolicBp: (json['diastolicBp'] as num?)?.toInt() ?? 0,
        bloodGlucose: (json['bloodGlucose'] as num?)?.toDouble() ?? 0.0,
        heartRate: (json['heartRate'] as num?)?.toInt() ?? 0,
        spO2: (json['spO2'] as num?)?.toInt() ?? 0,
        temperature: (json['temperature'] as num?)?.toDouble() ?? 0.0,
        weightKg: (json['weightKg'] as num?)?.toDouble() ?? 0.0,
        recordedDate: json['recordedDate'] as String? ?? '',
        recordedTime: json['recordedTime'] as String? ?? '',
        notes: json['notes'] as String? ?? '',
      );
}

class PrescribedMedicine {
  final String name;
  final String generic;
  final String dosage;
  final String instructionBn;
  final String instructionEn;
  final String duration;
  final bool beforeMeal;

  const PrescribedMedicine({
    required this.name,
    required this.generic,
    required this.dosage,
    required this.instructionBn,
    required this.instructionEn,
    required this.duration,
    required this.beforeMeal,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'generic': generic,
        'dosage': dosage,
        'instructionBn': instructionBn,
        'instructionEn': instructionEn,
        'duration': duration,
        'beforeMeal': beforeMeal,
      };

  factory PrescribedMedicine.fromJson(Map<String, dynamic> json) =>
      PrescribedMedicine(
        name: json['name'] as String? ?? '',
        generic: json['generic'] as String? ?? '',
        dosage: json['dosage'] as String? ?? '',
        instructionBn: json['instructionBn'] as String? ?? '',
        instructionEn: json['instructionEn'] as String? ?? '',
        duration: json['duration'] as String? ?? '',
        beforeMeal: json['beforeMeal'] as bool? ?? false,
      );
}

class PrescriptionRecord {
  final String id;
  final String doctorNameBn;
  final String doctorNameEn;
  final String degrees;
  final String hospitalBn;
  final String hospitalEn;
  final String date;
  final String diagnosisBn;
  final String diagnosisEn;
  final List<PrescribedMedicine> medicines;
  final String adviceBn;
  final String adviceEn;

  const PrescriptionRecord({
    required this.id,
    required this.doctorNameBn,
    required this.doctorNameEn,
    required this.degrees,
    required this.hospitalBn,
    required this.hospitalEn,
    required this.date,
    required this.diagnosisBn,
    required this.diagnosisEn,
    required this.medicines,
    required this.adviceBn,
    required this.adviceEn,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'doctorNameBn': doctorNameBn,
        'doctorNameEn': doctorNameEn,
        'degrees': degrees,
        'hospitalBn': hospitalBn,
        'hospitalEn': hospitalEn,
        'date': date,
        'diagnosisBn': diagnosisBn,
        'diagnosisEn': diagnosisEn,
        'medicines': medicines.map((m) => m.toJson()).toList(),
        'adviceBn': adviceBn,
        'adviceEn': adviceEn,
      };

  factory PrescriptionRecord.fromJson(Map<String, dynamic> json) =>
      PrescriptionRecord(
        id: json['id'] as String? ?? '',
        doctorNameBn: json['doctorNameBn'] as String? ?? '',
        doctorNameEn: json['doctorNameEn'] as String? ?? '',
        degrees: json['degrees'] as String? ?? '',
        hospitalBn: json['hospitalBn'] as String? ?? '',
        hospitalEn: json['hospitalEn'] as String? ?? '',
        date: json['date'] as String? ?? '',
        diagnosisBn: json['diagnosisBn'] as String? ?? '',
        diagnosisEn: json['diagnosisEn'] as String? ?? '',
        medicines: (json['medicines'] as List<dynamic>?)
                ?.map((e) => PrescribedMedicine.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList() ??
            const [],
        adviceBn: json['adviceBn'] as String? ?? '',
        adviceEn: json['adviceEn'] as String? ?? '',
      );
}
