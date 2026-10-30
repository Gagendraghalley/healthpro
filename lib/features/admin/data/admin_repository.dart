import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../shared/models/ground_lead.dart';
import '../../../shared/models/profile.dart';

/// The only place in this feature that talks to Supabase. Admins only: the
/// database rules give everyone else nothing back, or refuse.
class AdminRepository {
  final SupabaseClient _db;
  AdminRepository(this._db);

  /// Users, newest first, whose name or email contains [search], and whose
  /// main role is [role] (any role when null).
  Future<List<Profile>> getUsers({String search = '', String? role}) async {
    // Characters with a meaning in PostgREST's or() filter can't be searched for.
    final term = search.replaceAll(RegExp(r'[,()*%\\]'), ' ').trim();
    var query = _db.from('profiles').select();
    if (term.isNotEmpty) query = query.or('full_name.ilike.*$term*,email.ilike.*$term*');
    // By main role: everyone has 'player' in roles (supabase/updates.sql, section 13).
    if (role != null) query = query.eq('role', role);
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

  /// Deletes a user's account for good, as 'Delete account' in their own
  /// Settings does: the delete-account Edge Function removes their files,
  /// then the account and everything linked to it. Admins' accounts can't be.
  /// A FunctionException 403 means the deployed function is older than this.
  Future<void> deleteUser(String userId) async {
    await _db.functions.invoke('delete-account', body: {'user_id': userId});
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
