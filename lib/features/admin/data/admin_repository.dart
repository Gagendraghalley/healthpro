import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/ground_lead.dart';
import '../../../shared/models/profile.dart';
import '../../../shared/models/report.dart';
import '../../../shared/models/worker_listing.dart';

/// A worker's CID photo and certificate (B3), as links that expire soon.
typedef WorkerDocuments = ({String cidUrl, String? certificateUrl});

/// The only place in this feature that talks to Supabase. Admins only: the
/// database rules give everyone else nothing back, or refuse.
class AdminRepository {
  final SupabaseClient _db;
  AdminRepository(this._db);

  static const _linkSeconds = 10 * 60;

  /// Workers waiting for approval, longest waiting first.
  Future<List<WorkerListing>> getPendingWorkers() async {
    final rows = await _db
        .from('worker_profiles')
        .select(WorkerListing.workerProfileColumns)
        .eq('verification_status', VerificationStatus.pending)
        .order('created_at', ascending: true);
    return rows.where(WorkerListing.isCurrentWorker).map(WorkerListing.fromWorkerProfile).toList();
  }

  /// Links to the worker's documents in the private bucket, or null when they
  /// haven't sent any yet.
  Future<WorkerDocuments?> getDocuments(String workerId) async {
    final row = await _db
        .from('worker_verifications')
        .select('cid_path, certificate_path')
        .eq('worker_id', workerId)
        .maybeSingle();
    if (row == null) return null;
    final bucket = _db.storage.from(Buckets.verificationDocs);
    final certificatePath = row['certificate_path'] as String?;
    return (
      cidUrl: await bucket.createSignedUrl(row['cid_path'] as String, _linkSeconds),
      certificateUrl:
          certificatePath == null ? null : await bucket.createSignedUrl(certificatePath, _linkSeconds),
    );
  }

  /// A VerificationStatus value. A rejection's [note] is shown to the worker
  /// on B4. Needs supabase/updates.sql.
  Future<void> setVerification(String workerId, String status, {String? note}) async {
    await _db.rpc('set_worker_verification', params: {
      'worker_id': workerId,
      'new_status': status,
      'note': note,
    });
  }

  /// Users, newest first, whose name or email contains [search], and who
  /// have [role] (any role when null).
  Future<List<Profile>> getUsers({String search = '', String? role}) async {
    // Characters with a meaning in PostgREST's or() filter can't be searched for.
    final term = search.replaceAll(RegExp(r'[,()*%\\]'), ' ').trim();
    var query = _db.from('profiles').select();
    if (term.isNotEmpty) query = query.or('full_name.ilike.*$term*,email.ilike.*$term*');
    if (role != null) query = query.contains('roles', [role]); // roles always holds the main role too
    final rows = await query.order('created_at').limit(100);
    return rows.map(Profile.fromJson).toList();
  }

  /// Deactivate (blacklist) or reactivate a user; [reason] is shown to them.
  /// Admins can't be deactivated. Needs supabase/updates.sql.
  Future<void> setUserActive(String userId, {required bool active, String? reason}) async {
    await _db.rpc('set_user_active', params: {
      'user_id': userId,
      'active': active,
      'reason': reason,
    });
  }

  /// Gives a user exactly [roles] (UserRole.editable, plus groundManager kept
  /// as it is); the main role follows (UserRole.mainOf). Admins' roles can't
  /// be changed. Needs supabase/updates.sql (set_user_roles).
  Future<void> setUserRoles(String userId, Set<String> roles) async {
    await _db.rpc('set_user_roles', params: {'target': userId, 'new_roles': roles.toList()});
  }

  /// Deletes a user's account for good, as 'Delete account' in their own
  /// Settings does: the delete-account Edge Function removes their files,
  /// then the account and everything linked to it. Admins' accounts can't be.
  /// A FunctionException 403 means the deployed function is older than this.
  Future<void> deleteUser(String userId) async {
    await _db.functions.invoke('delete-account', body: {'user_id': userId});
  }

  /// Reports with [status] (a ReportStatus value), newest first. Needs
  /// supabase/updates.sql.
  Future<List<Report>> getReports({required String status}) async {
    final rows = await _db
        .from('report_list')
        .select()
        .eq('status', status)
        .order('created_at')
        .limit(100);
    return rows.map(Report.fromJson).toList();
  }

  /// The customer who sent the report is told. Needs supabase/updates.sql.
  Future<void> setReportStatus(String reportId, String status) async {
    await _db.rpc('set_report_status', params: {'report_id': reportId, 'new_status': status});
  }

  /// Grounds to invite (supabase/updates.sql, section 23), every one: the
  /// screen picks them by status and kind. A few hundred at most.
  Future<List<GroundLead>> getGroundLeads() async {
    final rows = await _db.from('ground_leads').select(GroundLead.columns).order('name').limit(1000);
    return rows.map(GroundLead.fromJson).toList();
  }

  Future<GroundLead?> getGroundLead(String id) async {
    final row = await _db.from('ground_leads').select(GroundLead.columns).eq('id', id).maybeSingle();
    return row == null ? null : GroundLead.fromJson(row);
  }

  /// Saves what an admin changed: its status and note, or its details put
  /// right. Postgres error 23505: another ground in its dzongkhag has that name.
  Future<GroundLead> saveGroundLead(GroundLead lead) async {
    final row = await _db
        .from('ground_leads')
        .update(lead.toUpdateJson())
        .eq('id', lead.id)
        .select(GroundLead.columns)
        .single();
    return GroundLead.fromJson(row);
  }

  /// Adds a ground the research missed: [lead]'s details and dzongkhag (its
  /// id isn't used), not called yet (section 26). Postgres error 23505:
  /// another ground in its dzongkhag has that name.
  Future<GroundLead> addGroundLead(GroundLead lead) async {
    final row = await _db
        .from('ground_leads')
        .insert({...lead.toUpdateJson(), 'dzongkhag': lead.dzongkhag, 'status': GroundLeadStatus.fresh})
        .select(GroundLead.columns)
        .single();
    return GroundLead.fromJson(row);
  }

  /// The ground to invite joined: registered as [venueId].
  Future<void> markGroundLeadJoined(String leadId, String venueId) async {
    await _db.from('ground_leads').update({'status': GroundLeadStatus.joined, 'venue_id': venueId}).eq('id', leadId);
  }

  /// The ground registered before its manager has an email: linked to the
  /// ground to invite, which keeps where the team is with it, and becomes
  /// Joined once the manager is added (set_venue_manager).
  Future<void> linkGroundLead(String leadId, String venueId) async {
    await _db.from('ground_leads').update({'venue_id': venueId}).eq('id', leadId);
  }
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) => AdminRepository(ref.watch(supabaseProvider)));
