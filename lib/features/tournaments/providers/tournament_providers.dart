import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_team.dart';
import '../../auth/data/auth_repository.dart';
import '../../grounds/data/venue_repository.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/tournament_repository.dart';
import 'tournament_page.dart';

// Riverpod providers: the tournaments everyone sees, one tournament's page,
// a player's own team, and what its manager runs. Screens watch these;
// these call the repository in ../data/.

/// Published tournaments (Tournaments, from Welcome and the grounds).
final tournamentsProvider =
    FutureProvider.autoDispose<List<Tournament>>((ref) => ref.watch(tournamentRepositoryProvider).getTournaments());

/// The tournaments at a venue, drafts too: its manager's list.
final venueTournamentsProvider = FutureProvider.autoDispose.family<List<Tournament>, String>(
    (ref, venueId) => ref.watch(tournamentRepositoryProvider).getVenueTournaments(venueId));

/// Everything about one tournament; null when this user can't see it. Its
/// manager and admins get every entry, with contacts and fees. Invalidate
/// after changing anything about it.
final tournamentPageProvider = FutureProvider.autoDispose.family<TournamentPage?, String>((ref, id) async {
  final repo = ref.watch(tournamentRepositoryProvider);
  final userId = ref.watch(authRepositoryProvider).userId;
  final tournament = await repo.getTournament(id);
  if (tournament == null) return null;
  final canManage = userId != null &&
      (tournament.venueManagerId == userId ||
          (await ref.watch(myProfileProvider.future))?.role == UserRole.admin);
  final (teams, groups, matches, awards, announcements, documents, officials) = await (
    canManage ? repo.getManagedTeams(id) : repo.getTeams(id),
    repo.getGroups(id),
    repo.getMatches(id),
    repo.getAwards(id),
    repo.getAnnouncements(id),
    repo.getDocuments(id),
    repo.getOfficials(id, withPhones: canManage),
  ).wait;
  return TournamentPage(
    tournament: tournament,
    canManage: canManage,
    teams: teams,
    groups: groups,
    matches: matches,
    awards: awards,
    announcements: announcements,
    documents: documents,
    officials: officials,
  );
});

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

/// The grounds a tournament at [venueId] can be played on: those of every
/// venue its manager runs (an admin: that venue's).
final pitchChoicesProvider = FutureProvider.autoDispose.family<List<TournamentPitch>, String>((ref, venueId) async {
  final venues = ref.watch(venueRepositoryProvider);
  final mine = await venues.getMyVenues();
  final ids = mine.any((v) => v.id == venueId) ? [for (final v in mine) v.id] : [venueId];
  final details = await Future.wait([for (final id in ids) venues.getVenue(id)]);
  return [
    for (final d in details)
      if (d != null)
        for (final g in d.grounds)
          TournamentPitch(groundId: g.id, groundName: g.name, venueId: d.venue.id, venueName: d.venue.name),
  ];
});

/// Times taken on a tournament's grounds over its days, for planning fixtures.
final busyTimesProvider = FutureProvider.autoDispose.family<List<BusySpan>, Tournament>(
    (ref, t) => ref.watch(tournamentRepositoryProvider).getBusyTimes(t.id, t.startsOn, t.endsOn));
