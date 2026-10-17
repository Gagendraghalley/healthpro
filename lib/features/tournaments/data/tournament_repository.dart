import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/storage_paths.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_match.dart';
import '../../../shared/models/tournament_team.dart';

/// Talks to Supabase about tournaments (supabase/updates.sql, section 16):
/// what everyone sees on a tournament's page, a team's entry, what its
/// organizer runs, and a player's request for a ground. Every change goes
/// through the database's functions, which check who is asking.
class TournamentRepository {
  final SupabaseClient _db;
  TournamentRepository(this._db);

  String? get _userId => _db.auth.currentUser?.id;

  // Everyone, logged in or not

  /// Published tournaments, the latest first: those being played and coming
  /// up, then past ones.
  Future<List<Tournament>> getTournaments() async {
    final rows = await _db
        .from('tournament_list')
        .select()
        .neq('status', TournamentStatus.draft)
        .order('starts_on', ascending: false)
        .limit(100);
    return rows.map(Tournament.fromJson).toList();
  }

  /// A tournament with its grounds and fees; null when this user can't see it.
  Future<Tournament?> getTournament(String id) async {
    final (row, pitches, fees) = await (
      _db.from('tournament_list').select().eq('id', id).maybeSingle(),
      _db.from('tournament_pitch_list').select().eq('tournament_id', id).order('position'),
      _db.from('tournament_fees').select().eq('tournament_id', id).order('position'),
    ).wait;
    if (row == null) return null;
    return Tournament.fromJson(
      row,
      pitches: pitches.map(TournamentPitch.fromJson).toList(),
      fees: fees.map(TournamentFee.fromJson).toList(),
    );
  }

  /// Every season of a tournament played every year, the latest first.
  Future<List<Tournament>> getSeasons(String seriesId) async {
    final rows = await _db
        .from('tournament_list')
        .select()
        .or('series_id.eq.$seriesId,id.eq.$seriesId')
        .order('starts_on', ascending: false);
    return rows.map(Tournament.fromJson).toList();
  }

  /// The teams everyone sees: confirmed ones, and any already in a match.
  Future<List<TournamentTeam>> getTeams(String tournamentId) async {
    final rows = await _db
        .from('tournament_team_directory')
        .select()
        .eq('tournament_id', tournamentId)
        .order('name');
    return rows.map(TournamentTeam.fromJson).toList();
  }

  /// A team's squad, as everyone sees it.
  Future<List<TournamentPlayer>> getPlayers(String teamId) async {
    final rows = await _db.from('tournament_players').select().eq('team_id', teamId).order('position');
    return rows.map(TournamentPlayer.fromJson).toList();
  }

  Future<List<TournamentGroup>> getGroups(String tournamentId) async {
    final rows = await _db.from('tournament_groups').select().eq('tournament_id', tournamentId).order('position');
    return rows.map((r) => TournamentGroup.fromJson(r)).toList();
  }

  /// Every match with its goals, cards and officials, in order of kick-off.
  Future<List<TournamentMatch>> getMatches(String tournamentId) async {
    final rows = await _db
        .from('tournament_matches')
        .select(TournamentMatch.columns)
        .eq('tournament_id', tournamentId)
        .order('number');
    return rows.map(TournamentMatch.fromJson).toList()..sort(TournamentMatch.byTime);
  }

  /// Officials' names and roles; with [withPhones], their phones too (the manager only).
  Future<List<TournamentOfficial>> getOfficials(String tournamentId, {bool withPhones = false}) async {
    final rows = withPhones
        ? (await _db.rpc('get_tournament_officials', params: {'tournament': tournamentId}) as List)
            .cast<Map<String, dynamic>>()
        : await _db
            .from('tournament_officials')
            .select(TournamentOfficial.publicColumns)
            .eq('tournament_id', tournamentId)
            .order('created_at');
    return rows.map(TournamentOfficial.fromJson).toList();
  }

  Future<List<TournamentAward>> getAwards(String tournamentId) async {
    final rows = await _db.from('tournament_awards').select().eq('tournament_id', tournamentId).order('position');
    return rows.map(TournamentAward.fromJson).toList();
  }

  Future<List<TournamentAnnouncement>> getAnnouncements(String tournamentId) async {
    final rows = await _db
        .from('tournament_announcements')
        .select()
        .eq('tournament_id', tournamentId)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.map(TournamentAnnouncement.fromJson).toList();
  }

  Future<List<TournamentDocument>> getDocuments(String tournamentId) async {
    final rows = await _db.from('tournament_documents').select().eq('tournament_id', tournamentId).order('created_at');
    return rows.map(TournamentDocument.fromJson).toList();
  }

  // Players: their team's entry

  /// The team this user registered for the tournament (the latest), if any.
  Future<TournamentTeam?> getMyTeam(String tournamentId) async {
    final userId = _userId;
    if (userId == null) return null;
    final row = await _db
        .from('tournament_teams')
        .select(TournamentTeam.columns)
        .eq('tournament_id', tournamentId)
        .eq('registered_by', userId)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row == null ? null : TournamentTeam.fromJson(row);
  }

  /// A team with its contacts, squad and fees: the manager's, or the team's own.
  Future<TournamentTeam?> getTeam(String teamId) async {
    final row = await _db.from('tournament_teams').select(TournamentTeam.columns).eq('id', teamId).maybeSingle();
    return row == null ? null : TournamentTeam.fromJson(row);
  }

  Future<List<TeamPayment>> getPayments(String teamId) async {
    final rows = await _db.from('tournament_payments').select().eq('team_id', teamId).order('created_at');
    return rows.map(TeamPayment.fromJson).toList();
  }

  /// Registers a team ([teamId] null) or changes its entry. Postgres errors:
  /// KH423 registration is closed; 23505 already registered, or the name is
  /// taken; 22023 the squad's size, or the terms not accepted.
  Future<String> saveTeam({String? teamId, required String tournamentId, required TeamDraft draft}) async {
    final id = await _db.rpc('save_team', params: {
      'team': teamId,
      'tournament': tournamentId,
      'details': draft.toJson(),
    });
    return id as String;
  }

  /// Withdraws (the team) or answers (the manager) an entry. Postgres error
  /// KH409: the tournament is full.
  Future<void> setTeamStatus(String teamId, String status, {String? note}) async {
    await _db.rpc('set_team_status', params: {'team': teamId, 'new_status': status, 'note': note});
  }

  /// The journal number of what the team paid (null: none).
  Future<void> setPaymentReference(String teamId, String? reference) async {
    await _db.rpc('set_team_payment_ref', params: {'team': teamId, 'payment_ref': reference});
  }

  /// A team logo, or a banner, logo or document of the tournament, in the
  /// public tournament-files bucket. Returns its address.
  Future<String> uploadFile(Uint8List bytes, {String extension = 'jpg', String contentType = 'image/jpeg'}) async {
    final path = StoragePaths.tournamentFile(_userId!, extension);
    final bucket = _db.storage.from(Buckets.tournamentFiles);
    await bucket.uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType));
    return bucket.getPublicUrl(path);
  }

  // Whoever runs a tournament: its organizer (a player, or the ground's
  // manager), and admins

  /// The tournaments at [venueId], drafts and players' requests too, the
  /// latest first (its manager's list).
  Future<List<Tournament>> getVenueTournaments(String venueId) async {
    final rows = await _db
        .from('tournament_list')
        .select()
        .eq('venue_id', venueId)
        .order('starts_on', ascending: false);
    return rows.map(Tournament.fromJson).toList();
  }

  /// Every entry, with contacts, squads and fees, oldest first.
  Future<List<TournamentTeam>> getManagedTeams(String tournamentId) async {
    final rows = await _db
        .from('tournament_teams')
        .select(TournamentTeam.columns)
        .eq('tournament_id', tournamentId)
        .order('created_at');
    return rows.map(TournamentTeam.fromJson).toList();
  }

  /// A new tournament ([id] null) or changes to one; a player's asks the
  /// ground's manager for the ground. Returns its ID. Postgres errors besides
  /// 22023 and 42501: KH402 the ground isn't taking bookings; KH409 its days
  /// can't change now, or too many requests wait.
  Future<String> saveTournament(String? id, TournamentDraft draft) async {
    final saved = await _db.rpc('save_tournament', params: {'tournament': id, 'details': draft.toJson()});
    return saved as String;
  }

  /// Publish, finish, cancel... Postgres errors: KH402 the ground's
  /// subscription has ended; KH409 teams have registered (back to a draft).
  Future<void> setStatus(String id, String status) async {
    await _db.rpc('set_tournament_status', params: {'tournament': id, 'new_status': status});
  }

  /// Only drafts (Postgres error KH409 for any other).
  Future<void> deleteTournament(String id) async {
    await _db.rpc('delete_tournament', params: {'tournament': id});
  }

  /// No more than the team owes once [extraFeeIds] (optional fees it takes
  /// now) are added (Postgres error KH413 for more).
  Future<String> recordPayment(
    String teamId, {
    required int amountNu,
    required String method,
    String? reference,
    String? note,
    Set<String> extraFeeIds = const {},
  }) async {
    final id = await _db.rpc('record_team_payment', params: {
      'team': teamId,
      'amount': amountNu,
      'method': method,
      'reference': reference,
      'note': note,
      'extras': extraFeeIds.toList(),
    });
    return id as String;
  }

  // A player's tournament and its ground

  /// The tournaments this player runs, drafts and requests too, the latest first.
  Future<List<Tournament>> getMyTournaments() async {
    final userId = _userId;
    if (userId == null) return const [];
    final rows = await _db
        .from('tournament_list')
        .select()
        .eq('organizer_id', userId)
        .order('starts_on', ascending: false);
    return rows.map(Tournament.fromJson).toList();
  }

  /// What the player and the ground's manager said about the request (only
  /// they see it); null for anyone else.
  Future<GroundRequest?> getGroundRequest(String tournamentId) async {
    final row =
        await _db.from('tournament_ground_requests').select().eq('tournament_id', tournamentId).maybeSingle();
    return row == null ? null : GroundRequest.fromJson(row);
  }

  /// The ground's manager agrees ([approve]) or declines. Postgres errors:
  /// 23P01 a booking has some of its times; KH409 answered already, or
  /// cancelled.
  Future<void> answerGroundRequest(String tournamentId, {required bool approve, String? note, int? priceNu}) async {
    await _db.rpc('answer_ground_request', params: {
      'tournament': tournamentId,
      'approve': approve,
      'note': note,
      'price': priceNu,
    });
  }

  /// A team's logo on its own (null: none).
  Future<void> setTeamLogo(String teamId, String? logoUrl) async {
    await _db.rpc('set_team_logo', params: {'team': teamId, 'logo': logoUrl});
  }

  Future<void> removePayment(String paymentId) async {
    await _db.rpc('remove_team_payment', params: {'payment': paymentId});
  }

  /// The groups and their teams; [seeds]: team ID to seed. Postgres error
  /// KH409 once a group match has a result.
  Future<void> saveGroups(String tournamentId, List<TournamentGroup> groups, Map<String, int?> seeds) async {
    await _db.rpc('save_groups', params: {
      'tournament': tournamentId,
      'group_list': [for (final g in groups) g.toJson()],
      'seeds': seeds,
    });
  }

  /// Times already taken on the tournament's grounds, for planning around them.
  Future<List<BusySpan>> getBusyTimes(String tournamentId, DateTime firstDay, DateTime lastDay) async {
    final rows = await _db.rpc('tournament_busy_times', params: {
      'tournament': tournamentId,
      'first_day': BhutanTime.isoDate(firstDay),
      'last_day': BhutanTime.isoDate(lastDay),
    }) as List;
    return [
      for (final row in rows.cast<Map<String, dynamic>>())
        (
          groundId: row['ground_id'] as String,
          start: DateTime.parse(row['start_time'] as String),
          end: DateTime.parse(row['end_time'] as String),
        ),
    ];
  }

  /// The whole fixture list, replacing the one before. Postgres errors:
  /// 23P01 a clash, or a booking has the time; KH409 results are in.
  Future<int> saveFixtures(String tournamentId, List<TournamentMatch> matches) async {
    final count = await _db.rpc('save_fixtures', params: {
      'tournament': tournamentId,
      'fixtures': [for (final m in matches) m.toFixtureJson()],
    });
    return count as int;
  }

  /// Moves a match ([startsAt] null: postponed), changes its teams, notes or
  /// officials. Only what's given changes.
  Future<void> updateMatch(
    String matchId, {
    bool moveTo = false,
    String? groundId,
    DateTime? startsAt,
    DateTime? endsAt,
    bool setTeams = false,
    String? homeTeamId,
    String? awayTeamId,
    String? notes,
    List<String>? officialIds,
  }) async {
    await _db.rpc('update_match', params: {
      'match': matchId,
      'details': {
        if (moveTo) ...{
          'ground_id': groundId,
          'starts_at': startsAt?.toUtc().toIso8601String(),
          'ends_at': endsAt?.toUtc().toIso8601String(),
        },
        if (setTeams) ...{'home_team_id': homeTeamId, 'away_team_id': awayTeamId},
        if (notes != null) 'notes': notes,
        if (officialIds != null) 'official_ids': officialIds,
      },
    });
  }

  Future<void> swapMatches(String a, String b) async {
    await _db.rpc('swap_matches', params: {'match_a': a, 'match_b': b});
  }

  /// The result, with the knockout places it decides ([fills]).
  Future<void> saveResult(String matchId, MatchResult result, {List<MatchFill> fills = const []}) async {
    await _db.rpc('save_match_result', params: {
      'match': matchId,
      'result': result.toJson(),
      'fills': [for (final f in fills) f.toJson()],
    });
  }

  Future<void> clearResult(String matchId, {List<MatchFill> fills = const []}) async {
    await _db.rpc('clear_match_result', params: {
      'match': matchId,
      'fills': [for (final f in fills) f.toJson()],
    });
  }

  Future<void> saveOfficials(String tournamentId, List<TournamentOfficial> officials) async {
    await _db.rpc('save_officials', params: {
      'tournament': tournamentId,
      'officials': [for (final o in officials) o.toJson()],
    });
  }

  Future<void> saveAwards(String tournamentId, List<TournamentAward> awards) async {
    await _db.rpc('save_awards', params: {
      'tournament': tournamentId,
      'awards': [for (final a in awards) a.toJson()],
    });
  }

  Future<void> postAnnouncement(String tournamentId, {required String title, String? body}) async {
    await _db.rpc('post_announcement', params: {'tournament': tournamentId, 'title': title, 'body': body});
  }

  Future<void> deleteAnnouncement(String id) async {
    await _db.rpc('delete_announcement', params: {'announcement': id});
  }

  Future<void> addDocument(String tournamentId, {required String title, required String url, required String fileType}) async {
    await _db.rpc('add_tournament_document', params: {
      'tournament': tournamentId,
      'title': title,
      'url': url,
      'file_type': fileType,
    });
  }

  Future<void> removeDocument(String id) async {
    await _db.rpc('remove_tournament_document', params: {'document': id});
  }

  /// The next season, a draft with the same settings. Returns its ID.
  Future<String> startNextSeason(String id, {required DateTime firstDay, required DateTime lastDay, String? season}) async {
    final next = await _db.rpc('start_next_season', params: {
      'tournament': id,
      'first_day': BhutanTime.isoDate(firstDay),
      'last_day': BhutanTime.isoDate(lastDay),
      'season_name': season,
    });
    return next as String;
  }
}

final tournamentRepositoryProvider =
    Provider<TournamentRepository>((ref) => TournamentRepository(ref.watch(supabaseProvider)));
