import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_team.dart';
import '../../auth/data/auth_repository.dart';
import '../../grounds/data/venue_repository.dart';
import '../../grounds/providers/venue_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/tournament_repository.dart';
import 'tournament_page.dart';

// Riverpod providers: the tournaments everyone sees, one tournament's page,
// a player's own team, the tournaments a player runs, and what its manager
// runs. Screens watch these; these call the repository in ../data/.

/// Published tournaments (Tournaments, from Welcome and the grounds).
final tournamentsProvider =
    FutureProvider.autoDispose<List<Tournament>>((ref) => ref.watch(tournamentRepositoryProvider).getTournaments());

/// The tournaments at a venue, drafts too: its manager's list.
final venueTournamentsProvider = FutureProvider.autoDispose.family<List<Tournament>, String>(
    (ref, venueId) => ref.watch(tournamentRepositoryProvider).getVenueTournaments(venueId));

/// Everything about one tournament; null when this user can't see it.
/// Whoever runs it (the player who organizes it, or the ground's manager)
/// and admins get every entry, with contacts and fees. For a player's, the
/// ground's manager gets the request for their ground. Invalidate after
/// changing anything about it.
final tournamentPageProvider = FutureProvider.autoDispose.family<TournamentPage?, String>((ref, id) async {
  final repo = ref.watch(tournamentRepositoryProvider);
  final userId = ref.watch(authRepositoryProvider).userId;
  final tournament = await repo.getTournament(id);
  if (tournament == null) return null;
  final isAdmin = userId != null && (await ref.watch(myProfileProvider.future))?.role == UserRole.admin;
  final canManage = isAdmin || tournament.isRunBy(userId);
  final isGroundManager = tournament.isPlayerRun && (isAdmin || tournament.venueManagerId == userId);
  final (teams, groups, matches, awards, announcements, documents, officials, request) = await (
    canManage ? repo.getManagedTeams(id) : repo.getTeams(id),
    repo.getGroups(id),
    repo.getMatches(id),
    repo.getAwards(id),
    repo.getAnnouncements(id),
    repo.getDocuments(id),
    repo.getOfficials(id, withPhones: canManage),
    tournament.isPlayerRun && (canManage || isGroundManager)
        ? repo.getGroundRequest(id)
        : Future<GroundRequest?>.value(),
  ).wait;
  return TournamentPage(
    tournament: tournament,
    canManage: canManage,
    isGroundManager: isGroundManager,
    groundRequest: request,
    teams: teams,
    groups: groups,
    matches: matches,
    awards: awards,
    announcements: announcements,
    documents: documents,
    officials: officials,
  );
});

/// The tournaments this player runs, requests for grounds too.
final myTournamentsProvider = FutureProvider.autoDispose<List<Tournament>>((ref) {
  if (!ref.watch(authRepositoryProvider).isLoggedIn) return const [];
  return ref.watch(tournamentRepositoryProvider).getMyTournaments();
});

/// Players' requests at [venueId] waiting for its manager's answer.
final groundRequestsWaitingProvider = Provider.autoDispose.family<int, String>((ref, venueId) =>
    ref.watch(venueTournamentsProvider(venueId)).valueOrNull?.where((t) => t.groundPending && !t.isCancelled).length ??
    0);

/// The team this user registered for a tournament (null: none, or logged out).
final myTeamProvider = FutureProvider.autoDispose.family<TournamentTeam?, String>((ref, tournamentId) {
  if (!ref.watch(authRepositoryProvider).isLoggedIn) return null;
  return ref.watch(tournamentRepositoryProvider).getMyTeam(tournamentId);
});

/// A team with its contacts, squad and fees (its manager, or the team itself).
final teamProvider = FutureProvider.autoDispose.family<TournamentTeam?, String>(
    (ref, teamId) => ref.watch(tournamentRepositoryProvider).getTeam(teamId));

/// A team's squad as everyone sees it.
final teamPlayersProvider = FutureProvider.autoDispose.family<List<TournamentPlayer>, String>(
    (ref, teamId) => ref.watch(tournamentRepositoryProvider).getPlayers(teamId));

final teamPaymentsProvider = FutureProvider.autoDispose.family<List<TeamPayment>, String>(
    (ref, teamId) => ref.watch(tournamentRepositoryProvider).getPayments(teamId));

/// Every season of a tournament played every year.
final seasonsProvider = FutureProvider.autoDispose.family<List<Tournament>, String>(
    (ref, seriesId) => ref.watch(tournamentRepositoryProvider).getSeasons(seriesId));

/// The grounds a tournament at [venueId] can be played on: the football and
/// futsal ones (TournamentSport) of every venue its manager runs (an admin:
/// that venue's).
final pitchChoicesProvider = FutureProvider.autoDispose.family<List<TournamentPitch>, String>((ref, venueId) async {
  final venues = ref.watch(venueRepositoryProvider);
  final mine = await venues.getMyVenues();
  final ids = mine.any((v) => v.id == venueId) ? [for (final v in mine) v.id] : [venueId];
  final details = await Future.wait([for (final id in ids) venues.getVenue(id)]);
  return [
    for (final d in details)
      if (d != null)
        for (final g in d.grounds)
          if (TournamentSport.all.contains(g.sport))
            TournamentPitch(groundId: g.id, groundName: g.name, venueId: d.venue.id, venueName: d.venue.name),
  ];
});

/// A new tournament at [venueId] is a player's: this user doesn't run the
/// venue (nor is an admin), so it asks the venue's manager for the ground.
final organizesAsPlayerProvider = FutureProvider.autoDispose.family<bool, String>((ref, venueId) async {
  if ((await ref.watch(myProfileProvider.future))?.role == UserRole.admin) return false;
  final mine = await ref.watch(myVenuesProvider.future);
  return !mine.any((v) => v.id == venueId);
});

/// Times taken on a tournament's grounds over its days, for planning fixtures.
final busyTimesProvider = FutureProvider.autoDispose.family<List<BusySpan>, Tournament>(
    (ref, t) => ref.watch(tournamentRepositoryProvider).getBusyTimes(t.id, t.startsOn, t.endsOn));
