import 'package:flutter/foundation.dart';
import '../../../../core/services/storage_service.dart';

class AppointmentModel {
  final String id;
  final String doctorId;
  final String doctorNameBn;
  final String doctorNameEn;
  final String specialityBn;
  final String specialityEn;
  final String date;
  final String time;
  final String hospitalBn;
  final String hospitalEn;
  final int fee;
  final bool isVideo;
  final String statusBn;
  final String statusEn;
  final String serialNumber;

  const AppointmentModel({
    required this.id,
    required this.doctorId,
    required this.doctorNameBn,
    required this.doctorNameEn,
    required this.specialityBn,
    required this.specialityEn,
    required this.date,
    required this.time,
    required this.hospitalBn,
    required this.hospitalEn,
    required this.fee,
    required this.isVideo,
    required this.statusBn,
    required this.statusEn,
    required this.serialNumber,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'doctorId': doctorId,
        'doctorNameBn': doctorNameBn,
        'doctorNameEn': doctorNameEn,
        'specialityBn': specialityBn,
        'specialityEn': specialityEn,
        'date': date,
        'time': time,
        'hospitalBn': hospitalBn,
        'hospitalEn': hospitalEn,
        'fee': fee,
        'isVideo': isVideo,
        'statusBn': statusBn,
        'statusEn': statusEn,
        'serialNumber': serialNumber,
      };

  factory AppointmentModel.fromJson(Map<String, dynamic> json) => AppointmentModel(
        id: json['id'] as String? ?? '',
        doctorId: json['doctorId'] as String? ?? '',
        doctorNameBn: json['doctorNameBn'] as String? ?? '',
        doctorNameEn: json['doctorNameEn'] as String? ?? '',
        specialityBn: json['specialityBn'] as String? ?? '',
        specialityEn: json['specialityEn'] as String? ?? '',
        date: json['date'] as String? ?? '',
        time: json['time'] as String? ?? '',
        hospitalBn: json['hospitalBn'] as String? ?? '',
        hospitalEn: json['hospitalEn'] as String? ?? '',
        fee: (json['fee'] as num?)?.toInt() ?? 0,
        isVideo: json['isVideo'] as bool? ?? false,
        statusBn: json['statusBn'] as String? ?? '',
        statusEn: json['statusEn'] as String? ?? '',
        serialNumber: json['serialNumber'] as String? ?? '',
      );
}

/// Per-user isolated AppointmentStore.
class AppointmentStore {
  AppointmentStore._();
  static final AppointmentStore instance = AppointmentStore._();

  String? _activeAccountPhone;

  final ValueNotifier<List<AppointmentModel>> appointments =
      ValueNotifier<List<AppointmentModel>>([]);

  void loadForAccount(String? canonicalPhone) {
    if (canonicalPhone == null || canonicalPhone.isEmpty) {
      _activeAccountPhone = null;
      appointments.value = [];
      return;
    }

    _activeAccountPhone = canonicalPhone;
    final bucket = StorageService.getUserBucket(canonicalPhone);
    final rawList = bucket['appointments'] as List<dynamic>?;
    appointments.value = rawList
            ?.map((e) => AppointmentModel.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList() ??
        [];
  }

  void addAppointment(AppointmentModel apt) {
    final list = List<AppointmentModel>.from(appointments.value);
    list.insert(0, apt);
    appointments.value = list;

    final key = _activeAccountPhone ?? StorageService.getActiveAccountPhone();
    if (key != null && key.isNotEmpty) {
      StorageService.updateUserBucketField(
        key,
        'appointments',
        list.map((a) => a.toJson()).toList(),
      );
    }
  }
}
