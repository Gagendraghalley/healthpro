import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Problems anyone reports from the QR code on the wall (20261231000008_problem_reports.sql).

/// What a problem is about.
enum ProblemCategory {
  safety('safety', 'Safety or injury', Icons.health_and_safety_outlined),
  equipment('equipment', 'Broken equipment', Icons.build_outlined),
  cleanliness('cleanliness', 'Cleanliness', Icons.cleaning_services_outlined),
  behaviour('behaviour', "Someone's behaviour", Icons.report_gmailerrorred_rounded),
  lost('lost', 'Lost or stolen', Icons.search_off_rounded),
  other('other', 'Something else', Icons.more_horiz_rounded);

  const ProblemCategory(this.value, this.label, this.icon);
  final String value;
  final String label;
  final IconData icon;

  static ProblemCategory from(String? value) => values.firstWhere((c) => c.value == value, orElse: () => other);
}

/// Where a report stands.
enum ProblemStatus {
  fresh('new', 'New'),
  inProgress('in_progress', 'In progress'),
  resolved('resolved', 'Resolved');

  const ProblemStatus(this.value, this.label);
  final String value;
  final String label;

  static ProblemStatus from(String? value) => values.firstWhere((s) => s.value == value, orElse: () => fresh);
}

/// One problem someone reported at a branch. Who sent it isn't known unless
/// they left a name or phone.
class ProblemReport {
  final String id;
  final ProblemCategory category;
  final String details;
  final String? spot;
  final String? reporterName;
  final String? reporterPhone;
  final ProblemStatus status;
  final String? note;
  final DateTime createdAt;

  const ProblemReport({
    required this.id,
    required this.category,
    required this.details,
    this.spot,
    this.reporterName,
    this.reporterPhone,
    this.status = ProblemStatus.fresh,
    this.note,
    required this.createdAt,
  });

  /// 'Sonam · +97517123456', or 'Anonymous'.
  String get from {
    final parts = [if (reporterName != null) reporterName!, if (reporterPhone != null) reporterPhone!];
    return parts.isEmpty ? 'Anonymous' : parts.join(' · ');
  }

  factory ProblemReport.fromJson(Map<String, dynamic> json) => ProblemReport(
        id: json['id'] as String,
        category: ProblemCategory.from(json['category'] as String?),
        details: json['details'] as String,
        spot: json['spot'] as String?,
        reporterName: json['reporter_name'] as String?,
        reporterPhone: json['reporter_phone'] as String?,
        status: ProblemStatus.from(json['status'] as String?),
        note: json['note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

final problemReportRepositoryProvider = Provider<ProblemReportRepository>((ref) => ProblemReportRepository(ref.watch(supabaseProvider)));

/// A branch's problem reports, newest first.
final problemReportsProvider = FutureProvider.family<List<ProblemReport>, String>(
  (ref, venueId) => ref.watch(problemReportRepositoryProvider).reports(venueId),
);

class ProblemReportRepository {
  ProblemReportRepository(this._client);
  final SupabaseClient _client;

  Future<List<ProblemReport>> reports(String venueId) async {
    final rows = await everyRow(
        (from, to) => _client.from('gym_problem_reports').select().eq('venue_id', venueId).order('created_at', ascending: false).order('id').range(from, to),
        most: maxListRows);
    return rows.map(ProblemReport.fromJson).toList();
  }

  /// Sends one from the public form; no account needed.
  Future<void> send(String venueId, {required ProblemCategory category, required String details, String? spot, String? name, String? phone}) =>
      _client.rpc<void>('gym_report_problem', params: {
        'venue_id': venueId,
        'report': {'category': category.value, 'details': details, 'spot': spot, 'name': name, 'phone': phone},
      });

  Future<void> answer(String reportId, ProblemStatus status, {String? note}) =>
      _client.rpc<void>('gym_answer_problem', params: {'report_id': reportId, 'new_status': status.value, 'new_note': note});

  Future<void> delete(String reportId) => _client.rpc<void>('gym_delete_problem', params: {'report_id': reportId});
}
