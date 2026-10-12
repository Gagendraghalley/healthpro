import '../../core/constants/app_constants.dart';
import 'tournament.dart';

/// A player in a team's squad (tournament_players).
class TournamentPlayer {
  final String? id; // null: not saved yet
  final String teamId;
  final String name;
  final int? shirtNumber;
  final bool isGoalkeeper;

  const TournamentPlayer({
    this.id,
    this.teamId = '',
    required this.name,
    this.shirtNumber,
    this.isGoalkeeper = false,
  });

  factory TournamentPlayer.fromJson(Map<String, dynamic> json) => TournamentPlayer(
        id: json['id'] as String?,
        teamId: json['team_id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        shirtNumber: json['shirt_number'] as int?,
        isGoalkeeper: json['is_goalkeeper'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'shirt_number': shirtNumber, 'is_goalkeeper': isGoalkeeper};

  /// '10 · Karma Dorji', or the name alone.
  String get label => shirtNumber == null ? name : '$shirtNumber · $name';
}

/// Where a team stands with its fees.
enum TeamPaymentState {
  noFee, // nothing to pay
  pending, // nothing paid yet
  partial, // some of it
  paid,
}

/// A team in a tournament: a tournament_teams row (its manager, and the
/// player who registered it, see all of it), or a tournament_team_directory
/// row (everyone: no contacts, fees or squad).
class TournamentTeam {
  final String id;
  final String tournamentId;
  final String name;
  final String? logoUrl;
  final String? captainName;
  final String? captainPhone;
  final String? captainEmail;
  final String? registeredBy; // the player's account; null: added by the manager
  final String status; // a TeamStatus value
  final String? statusNote; // the manager's message to the team
  final int? seed;
  final String? groupId;
  final DateTime? acceptedTermsAt;
  final String? paymentReference; // the journal number the team gave
  final int feeDueNu;
  final int paidNu;
  final DateTime createdAt;
  final List<TournamentPlayer> players;
  final Set<String> feeIds; // the optional fees it chose
  final bool? confirmedFlag; // tournament_team_directory says; else worked out

  const TournamentTeam({
    required this.id,
    required this.tournamentId,
    required this.name,
    this.logoUrl,
    this.captainName,
    this.captainPhone,
    this.captainEmail,
    this.registeredBy,
    this.status = TeamStatus.pending,
    this.statusNote,
    this.seed,
    this.groupId,
    this.acceptedTermsAt,
    this.paymentReference,
    this.feeDueNu = 0,
    this.paidNu = 0,
    required this.createdAt,
    this.players = const [],
    this.feeIds = const {},
    this.confirmedFlag,
  });

  /// tournament_teams columns with the squad and chosen fees.
  static const columns = '*, tournament_players(*), tournament_team_fees(fee_id)';

  factory TournamentTeam.fromJson(Map<String, dynamic> json) {
    final players = [
      for (final p in (json['tournament_players'] as List? ?? const []).cast<Map<String, dynamic>>())
        (position: p['position'] as int? ?? 0, player: TournamentPlayer.fromJson(p)),
    ]..sort((a, b) => a.position.compareTo(b.position));
    return TournamentTeam(
      id: json['id'] as String,
      tournamentId: json['tournament_id'] as String,
      name: json['name'] as String? ?? '',
      logoUrl: json['logo_url'] as String?,
      captainName: json['captain_name'] as String?,
      captainPhone: json['captain_phone'] as String?,
      captainEmail: json['captain_email'] as String?,
      registeredBy: json['registered_by'] as String?,
      status: json['status'] as String? ?? TeamStatus.pending,
      statusNote: json['status_note'] as String?,
      seed: json['seed'] as int?,
      groupId: json['group_id'] as String?,
      acceptedTermsAt: switch (json['accepted_terms_at']) { final String s => DateTime.parse(s), _ => null },
      paymentReference: json['payment_reference'] as String?,
      feeDueNu: json['fee_due_nu'] as int? ?? 0,
      paidNu: json['paid_nu'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      players: [for (final p in players) p.player],
      feeIds: {
        for (final f in (json['tournament_team_fees'] as List? ?? const []).cast<Map<String, dynamic>>())
          f['fee_id'] as String,
      },
      confirmedFlag: json['confirmed'] as bool?,
    );
  }

  bool get isPending => status == TeamStatus.pending;
  bool get isApproved => status == TeamStatus.approved;
  bool get isActive => TeamStatus.isActive(status);
  bool get addedByManager => registeredBy == null;

  int get owedNu => feeDueNu > paidNu ? feeDueNu - paidNu : 0;

  TeamPaymentState get paymentState => feeDueNu <= 0
      ? TeamPaymentState.noFee
      : paidNu >= feeDueNu
          ? TeamPaymentState.paid
          : paidNu > 0
              ? TeamPaymentState.partial
              : TeamPaymentState.pending;

  /// In the tournament: approved, and paid when its fee must be paid first.
  bool isConfirmed(Tournament tournament) =>
      confirmedFlag ?? (isApproved && (!tournament.feeRequired || paidNu >= feeDueNu));

  /// Approved, but waiting to pay before it's confirmed.
  bool awaitsPayment(Tournament tournament) => isApproved && !isConfirmed(tournament);

  TournamentPlayer? player(String? id) => players.where((p) => p.id == id).firstOrNull;
}

/// What a team's entry says (save_team): new, or changes to one.
class TeamDraft {
  final String name;
  final String? logoUrl;
  final String captainName;
  final String? captainPhone; // +975XXXXXXXX
  final String? captainEmail;
  final List<TournamentPlayer> players;
  final Set<String> feeIds;
  final bool acceptTerms;
  final String? paymentReference;

  const TeamDraft({
    required this.name,
    this.logoUrl,
    required this.captainName,
    this.captainPhone,
    this.captainEmail,
    this.players = const [],
    this.feeIds = const {},
    this.acceptTerms = false,
    this.paymentReference,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'logo_url': logoUrl,
        'captain_name': captainName,
        'captain_phone': captainPhone,
        'captain_email': captainEmail,
        'players': [for (final p in players) p.toJson()],
        'fee_ids': feeIds.toList(),
        'accept_terms': acceptTerms,
        'payment_reference': paymentReference,
      };
}

/// What a team paid, as the manager recorded it (tournament_payments).
class TeamPayment {
  final String id;
  final String teamId;
  final int amountNu;
  final String method; // a BillingMethod value
  final String? reference;
  final String? note;
  final DateTime createdAt;

  const TeamPayment({
    required this.id,
    required this.teamId,
    required this.amountNu,
    required this.method,
    this.reference,
    this.note,
    required this.createdAt,
  });

  factory TeamPayment.fromJson(Map<String, dynamic> json) => TeamPayment(
        id: json['id'] as String,
        teamId: json['team_id'] as String,
        amountNu: json['amount_nu'] as int? ?? 0,
        method: json['method'] as String? ?? BillingMethod.other,
        reference: json['reference'] as String?,
        note: json['note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}
