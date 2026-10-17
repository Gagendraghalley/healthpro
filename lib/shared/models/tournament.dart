import '../../core/constants/app_constants.dart';
import '../../core/utils/bhutan_time.dart';

/// A ground a tournament is played on (tournament_pitch_list).
class TournamentPitch {
  final String groundId;
  final String groundName;
  final String? venueId;
  final String? venueName;

  const TournamentPitch({required this.groundId, required this.groundName, this.venueId, this.venueName});

  factory TournamentPitch.fromJson(Map<String, dynamic> json) => TournamentPitch(
        groundId: json['ground_id'] as String,
        groundName: json['ground_name'] as String? ?? '',
        venueId: json['venue_id'] as String?,
        venueName: json['venue_name'] as String?,
      );
}

/// A fee besides the entry fee (tournament_fees): every team pays it, or
/// only those who choose it when [optional].
class TournamentFee {
  final String? id; // null: not saved yet
  final String name;
  final int amountNu;
  final bool optional;

  const TournamentFee({this.id, required this.name, required this.amountNu, this.optional = false});

  factory TournamentFee.fromJson(Map<String, dynamic> json) => TournamentFee(
        id: json['id'] as String?,
        name: json['name'] as String? ?? '',
        amountNu: json['amount_nu'] as int? ?? 0,
        optional: json['optional'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'amount_nu': amountNu, 'optional': optional};
}

/// A tournament: one row of tournament_list (supabase/updates.sql, section
/// 16), with its grounds and fees. Dates are Bhutan days; times instants.
class Tournament {
  final String id;
  final String venueId;
  final String venueName;
  final String? venueTown;
  final String venueDzongkhag;
  final String? venueManagerId;
  final String? seriesId; // its seasons share it; null: a one-off so far
  final String? season; // e.g. '2026'
  final bool isRecurring;
  final String name;
  final String sport; // a TournamentSport value
  final String? description;
  final String? bannerUrl;
  final String? logoUrl;
  final String status; // a TournamentStatus value
  final String format; // a TournamentFormat value
  final DateTime startsOn;
  final DateTime endsOn;
  final int dayStartMinute; // the day's matches, in minutes after midnight
  final int dayEndMinute;
  final int halfMinutes;
  final int halfTimeMinutes;
  final int breakMinutes; // between matches on a ground
  final int restMinutes; // a team's rest between its matches
  final int extraTimeMinutes; // each half of extra time; 0: straight to penalties
  final int maxTeams;
  final int squadMin;
  final int squadMax;
  final int groupCount;
  final int advancePerGroup;
  final int leagueRounds; // 1, or 2: home and away
  final bool thirdPlaceMatch;
  final DateTime? registrationOpensAt; // null: once it's published
  final DateTime? registrationClosesAt; // null: when the first day starts
  final int entryFeeNu;
  final bool feeRequired; // a team is confirmed once it has paid
  final String? paymentInfo;
  final String? terms;
  final String? rules;
  final int yellowCardLimit; // yellows for a one-match ban; 0: none
  final int redCardBan; // matches missed after a red card
  final DateTime? fixturesPublishedAt;
  final int teamCount; // confirmed teams
  // A player's tournament: who runs it, and their request for the ground (a
  // GroundRequestStatus value). Null: the ground's manager runs it.
  final String? organizerId;
  final String? organizerName;
  final String? organizerPhone;
  final String? groundRequest;
  final List<TournamentPitch> pitches;
  final List<TournamentFee> fees;

  const Tournament({
    required this.id,
    required this.venueId,
    this.venueName = '',
    this.venueTown,
    this.venueDzongkhag = '',
    this.venueManagerId,
    this.seriesId,
    this.season,
    this.isRecurring = false,
    required this.name,
    this.sport = TournamentSport.football,
    this.description,
    this.bannerUrl,
    this.logoUrl,
    this.status = TournamentStatus.draft,
    this.format = TournamentFormat.groupsKnockout,
    required this.startsOn,
    required this.endsOn,
    this.dayStartMinute = 9 * 60,
    this.dayEndMinute = 18 * 60,
    this.halfMinutes = 20,
    this.halfTimeMinutes = 5,
    this.breakMinutes = 10,
    this.restMinutes = 60,
    this.extraTimeMinutes = 0,
    this.maxTeams = 16,
    this.squadMin = 5,
    this.squadMax = 15,
    this.groupCount = 4,
    this.advancePerGroup = 2,
    this.leagueRounds = 1,
    this.thirdPlaceMatch = false,
    this.registrationOpensAt,
    this.registrationClosesAt,
    this.entryFeeNu = 0,
    this.feeRequired = false,
    this.paymentInfo,
    this.terms,
    this.rules,
    this.yellowCardLimit = 2,
    this.redCardBan = 1,
    this.fixturesPublishedAt,
    this.teamCount = 0,
    this.organizerId,
    this.organizerName,
    this.organizerPhone,
    this.groundRequest,
    this.pitches = const [],
    this.fees = const [],
  });

  factory Tournament.fromJson(
    Map<String, dynamic> json, {
    List<TournamentPitch> pitches = const [],
    List<TournamentFee> fees = const [],
  }) {
    DateTime? instant(String key) => switch (json[key]) { final String s => DateTime.parse(s), _ => null };
    return Tournament(
      id: json['id'] as String,
      venueId: json['venue_id'] as String,
      venueName: json['venue_name'] as String? ?? '',
      venueTown: json['venue_town'] as String?,
      venueDzongkhag: json['venue_dzongkhag'] as String? ?? '',
      venueManagerId: json['venue_manager_id'] as String?,
      seriesId: json['series_id'] as String?,
      season: json['season'] as String?,
      isRecurring: json['is_recurring'] as bool? ?? false,
      name: json['name'] as String? ?? '',
      sport: json['sport'] as String? ?? TournamentSport.football,
      description: json['description'] as String?,
      bannerUrl: json['banner_url'] as String?,
      logoUrl: json['logo_url'] as String?,
      status: json['status'] as String? ?? TournamentStatus.draft,
      format: json['format'] as String? ?? TournamentFormat.groupsKnockout,
      startsOn: BhutanTime.parseDate(json['starts_on'] as String),
      endsOn: BhutanTime.parseDate(json['ends_on'] as String),
      dayStartMinute: json['day_start_minute'] as int? ?? 9 * 60,
      dayEndMinute: json['day_end_minute'] as int? ?? 18 * 60,
      halfMinutes: json['half_minutes'] as int? ?? 20,
      halfTimeMinutes: json['half_time_minutes'] as int? ?? 5,
      breakMinutes: json['break_minutes'] as int? ?? 10,
      restMinutes: json['rest_minutes'] as int? ?? 60,
      extraTimeMinutes: json['extra_time_minutes'] as int? ?? 0,
      maxTeams: json['max_teams'] as int? ?? 16,
      squadMin: json['squad_min'] as int? ?? 5,
      squadMax: json['squad_max'] as int? ?? 15,
      groupCount: json['group_count'] as int? ?? 4,
      advancePerGroup: json['advance_per_group'] as int? ?? 2,
      leagueRounds: json['league_rounds'] as int? ?? 1,
      thirdPlaceMatch: json['third_place_match'] as bool? ?? false,
      registrationOpensAt: instant('registration_opens_at'),
      registrationClosesAt: instant('registration_closes_at'),
      entryFeeNu: json['entry_fee_nu'] as int? ?? 0,
      feeRequired: json['fee_required'] as bool? ?? false,
      paymentInfo: json['payment_info'] as String?,
      terms: json['terms'] as String?,
      rules: json['rules'] as String?,
      yellowCardLimit: json['yellow_card_limit'] as int? ?? 2,
      redCardBan: json['red_card_ban'] as int? ?? 1,
      fixturesPublishedAt: instant('fixtures_published_at'),
      teamCount: json['team_count'] as int? ?? 0,
      organizerId: json['organizer_id'] as String?,
      organizerName: json['organizer_name'] as String?,
      organizerPhone: json['organizer_phone'] as String?,
      groundRequest: json['ground_request'] as String?,
      pitches: pitches,
      fees: fees,
    );
  }

  /// A player runs it, at a ground whose manager lets them have it.
  bool get isPlayerRun => organizerId != null;
  bool get groundPending => isPlayerRun && groundRequest == GroundRequestStatus.pending;
  bool get groundApproved => isPlayerRun && groundRequest == GroundRequestStatus.approved;
  bool get groundDeclined => isPlayerRun && groundRequest == GroundRequestStatus.declined;

  /// It can be published: a manager's any time, a player's once the
  /// ground's manager agrees.
  bool get canPublish => !isPlayerRun || groundApproved;

  /// Who runs it: the player who organizes it, or the ground's manager.
  bool isRunBy(String? userId) => userId != null && (isPlayerRun ? organizerId == userId : venueManagerId == userId);

  bool get isDraft => status == TournamentStatus.draft;
  bool get isPublished => status == TournamentStatus.published;
  bool get isCompleted => status == TournamentStatus.completed;
  bool get isCancelled => status == TournamentStatus.cancelled;

  bool get hasGroups => format == TournamentFormat.groupsKnockout;
  bool get hasKnockouts => format != TournamentFormat.league;

  /// Two halves and half-time.
  Duration get matchLength => Duration(minutes: 2 * halfMinutes + halfTimeMinutes);

  /// A knockout match, with room for extra time.
  Duration get knockoutLength => matchLength + Duration(minutes: 2 * extraTimeMinutes);

  Duration lengthOf(String stage) => MatchStage.isKnockout(stage) ? knockoutLength : matchLength;

  /// Every Bhutan day it's played on, first to last.
  List<DateTime> get days => [
        for (var d = startsOn; !d.isAfter(endsOn); d = d.add(const Duration(days: 1))) d,
      ];

  /// When registration closes: the date set, or when the first day starts.
  DateTime get registrationCloses => registrationClosesAt ?? BhutanTime.at(startsOn, 0);

  /// Teams can register now (as tournament_registration_open in the database).
  bool registrationOpen({DateTime? now}) {
    final at = now ?? DateTime.now();
    final opens = registrationOpensAt;
    return isPublished && (opens == null || !opens.isAfter(at)) && at.isBefore(registrationCloses);
  }

  /// Published, but registration hasn't opened yet.
  bool registrationNotYetOpen({DateTime? now}) {
    final opens = registrationOpensAt;
    return isPublished && opens != null && opens.isAfter(now ?? DateTime.now());
  }

  /// It's being played: published, and between its first and last day.
  bool isOn({DateTime? now}) {
    final today = BhutanTime.today(now: now);
    return isPublished && !today.isBefore(startsOn) && !today.isAfter(endsOn);
  }

  /// Its last day has passed, or it's finished.
  bool isPast({DateTime? now}) => isCompleted || isCancelled || BhutanTime.today(now: now).isAfter(endsOn);

  /// The fees every team pays, besides the entry fee.
  int get requiredFeesNu => fees.where((f) => !f.optional).fold(0, (sum, f) => sum + f.amountNu);

  /// What a team that chose the optional fees [chosen] pays in all.
  int feeFor(Set<String> chosen) =>
      entryFeeNu +
      requiredFeesNu +
      fees.where((f) => f.optional && chosen.contains(f.id)).fold(0, (sum, f) => sum + f.amountNu);

  bool get hasFees => entryFeeNu > 0 || fees.isNotEmpty;

  /// 'Town, Dzongkhag' of its venue, or whichever is known.
  String get location =>
      [venueTown, venueDzongkhag].where((part) => part != null && part.trim().isNotEmpty).join(', ');

  TournamentPitch? pitch(String? groundId) => pitches.where((p) => p.groundId == groundId).firstOrNull;
}

/// What a player and the ground's manager say about the player's request for
/// the ground (tournament_ground_requests): only the two of them see it.
class GroundRequest {
  final String? message; // the player's
  final String? note; // the manager's answer: why they declined, or anything to know
  final int? priceNu; // what the ground costs, if the manager said
  final DateTime? askedAt;
  final DateTime? answeredAt;

  const GroundRequest({this.message, this.note, this.priceNu, this.askedAt, this.answeredAt});

  factory GroundRequest.fromJson(Map<String, dynamic> json) {
    DateTime? instant(String key) => switch (json[key]) { final String s => DateTime.parse(s), _ => null };
    return GroundRequest(
      message: json['message'] as String?,
      note: json['note'] as String?,
      priceNu: json['price_nu'] as int?,
      askedAt: instant('asked_at'),
      answeredAt: instant('answered_at'),
    );
  }
}

/// What the organizer fills in for a new tournament or changes in one
/// (save_tournament). A player also gives their mobile and a message for
/// the ground's manager.
class TournamentDraft {
  final String venueId;
  final String name;
  final String sport;
  final String? description;
  final String? bannerUrl;
  final String? logoUrl;
  final String format;
  final DateTime startsOn;
  final DateTime endsOn;
  final int dayStartMinute;
  final int dayEndMinute;
  final int halfMinutes;
  final int halfTimeMinutes;
  final int breakMinutes;
  final int restMinutes;
  final int extraTimeMinutes;
  final int maxTeams;
  final int squadMin;
  final int squadMax;
  final int groupCount;
  final int advancePerGroup;
  final int leagueRounds;
  final bool thirdPlaceMatch;
  final DateTime? registrationOpensAt;
  final DateTime? registrationClosesAt;
  final int entryFeeNu;
  final bool feeRequired;
  final String? paymentInfo;
  final String? terms;
  final String? rules;
  final int yellowCardLimit;
  final int redCardBan;
  final bool isRecurring;
  final String? season;
  final List<String> pitchIds; // ground IDs, in order
  final List<TournamentFee> fees;
  final String? organizerPhone; // a player's
  final String? groundMessage; // a player's, for the ground's manager

  const TournamentDraft({
    required this.venueId,
    required this.name,
    required this.sport,
    this.description,
    this.bannerUrl,
    this.logoUrl,
    required this.format,
    required this.startsOn,
    required this.endsOn,
    required this.dayStartMinute,
    required this.dayEndMinute,
    required this.halfMinutes,
    required this.halfTimeMinutes,
    required this.breakMinutes,
    required this.restMinutes,
    required this.extraTimeMinutes,
    required this.maxTeams,
    required this.squadMin,
    required this.squadMax,
    required this.groupCount,
    required this.advancePerGroup,
    required this.leagueRounds,
    required this.thirdPlaceMatch,
    this.registrationOpensAt,
    this.registrationClosesAt,
    required this.entryFeeNu,
    required this.feeRequired,
    this.paymentInfo,
    this.terms,
    this.rules,
    required this.yellowCardLimit,
    required this.redCardBan,
    required this.isRecurring,
    this.season,
    required this.pitchIds,
    this.fees = const [],
    this.organizerPhone,
    this.groundMessage,
  });

  Map<String, dynamic> toJson() => {
        'venue_id': venueId,
        'name': name,
        'sport': sport,
        'description': description,
        'banner_url': bannerUrl,
        'logo_url': logoUrl,
        'format': format,
        'starts_on': BhutanTime.isoDate(startsOn),
        'ends_on': BhutanTime.isoDate(endsOn),
        'day_start_minute': dayStartMinute,
        'day_end_minute': dayEndMinute,
        'half_minutes': halfMinutes,
        'half_time_minutes': halfTimeMinutes,
        'break_minutes': breakMinutes,
        'rest_minutes': restMinutes,
        'extra_time_minutes': extraTimeMinutes,
        'max_teams': maxTeams,
        'squad_min': squadMin,
        'squad_max': squadMax,
        'group_count': groupCount,
        'advance_per_group': advancePerGroup,
        'league_rounds': leagueRounds,
        'third_place_match': thirdPlaceMatch,
        'registration_opens_at': registrationOpensAt?.toUtc().toIso8601String(),
        'registration_closes_at': registrationClosesAt?.toUtc().toIso8601String(),
        'entry_fee_nu': entryFeeNu,
        'fee_required': feeRequired,
        'payment_info': paymentInfo,
        'terms': terms,
        'rules': rules,
        'yellow_card_limit': yellowCardLimit,
        'red_card_ban': redCardBan,
        'is_recurring': isRecurring,
        'season': season,
        'pitches': pitchIds,
        'fees': [for (final f in fees) f.toJson()],
        if (organizerPhone != null) 'organizer_phone': organizerPhone,
        if (groundMessage != null) 'ground_message': groundMessage,
      };
}
