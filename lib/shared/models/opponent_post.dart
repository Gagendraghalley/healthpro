import '../../core/constants/app_constants.dart';

// Opponents (supabase/updates.sql, section 19): a team that has the ground
// but no one to play, and the teams that ask to play it.

/// A team asking to play a post's match (opponent_replies), with a phone:
/// the manager sees it, the team that booked once this team is chosen ('',
/// before).
class OpponentReply {
  final String id;
  final String postId;
  final String teamName;
  final String contactName; // the player who asked
  final String phone; // +975XXXXXXXX
  final String? note;
  final String status; // an OpponentReplyStatus value
  final DateTime createdAt;

  const OpponentReply({
    required this.id,
    required this.postId,
    required this.teamName,
    this.contactName = '',
    required this.phone,
    this.note,
    this.status = OpponentReplyStatus.pending,
    required this.createdAt,
  });

  factory OpponentReply.fromJson(Map<String, dynamic> json) => OpponentReply(
        id: json['id'] as String,
        postId: json['post_id'] as String,
        teamName: json['team_name'] as String? ?? '',
        contactName: json['contact_name'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        note: json['note'] as String?,
        status: json['status'] as String? ?? OpponentReplyStatus.pending,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  bool get isPending => status == OpponentReplyStatus.pending;
  bool get isChosen => status == OpponentReplyStatus.accepted;

  OpponentReply withStatus(String status) => OpponentReply(
        id: id,
        postId: postId,
        teamName: teamName,
        contactName: contactName,
        phone: phone,
        note: note,
        status: status,
        createdAt: createdAt,
      );
}

/// A game whose team needs an opponent (opponent_posts), as its manager sees
/// it: who to call, and every team that asked to play it ([replies], earliest
/// first). The team that booked reads it too (my_opponent_posts), with the
/// teams that asked, to choose one: a team's number, and its opponent's,
/// only once chosen.
class OpponentPost {
  final String id;
  final String venueId;
  final String groundId;
  final String? bookingId; // null: a regular booking's game, or one posted by hand
  final DateTime startsAt;
  final DateTime endsAt;
  final String teamName;
  final String? contactName;
  final String? contactPhone; // +975XXXXXXXX
  final String? note; // for everyone
  final String status; // an OpponentStatus value
  final String? requestedBy; // the player who asked in the app
  final String? opponentReplyId; // the request to play that was chosen
  final String? opponentTeam;
  final String? opponentName;
  final String? opponentPhone;
  final String? managerNote; // why the manager said no, or stopped
  final DateTime createdAt;
  final int replyCount; // teams waiting for an answer, when [replies] isn't read
  final List<OpponentReply> replies;

  const OpponentPost({
    required this.id,
    required this.venueId,
    required this.groundId,
    this.bookingId,
    required this.startsAt,
    required this.endsAt,
    required this.teamName,
    this.contactName,
    this.contactPhone,
    this.note,
    this.status = OpponentStatus.open,
    this.requestedBy,
    this.opponentReplyId,
    this.opponentTeam,
    this.opponentName,
    this.opponentPhone,
    this.managerNote,
    required this.createdAt,
    this.replyCount = 0,
    this.replies = const [],
  });

  factory OpponentPost.fromJson(Map<String, dynamic> json, {List<OpponentReply> replies = const []}) => OpponentPost(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        groundId: json['ground_id'] as String,
        bookingId: json['booking_id'] as String?,
        startsAt: DateTime.parse(json['starts_at'] as String),
        endsAt: DateTime.parse(json['ends_at'] as String),
        teamName: json['team_name'] as String? ?? '',
        contactName: json['contact_name'] as String?,
        contactPhone: json['contact_phone'] as String?,
        note: json['note'] as String?,
        status: json['status'] as String? ?? OpponentStatus.open,
        requestedBy: json['requested_by'] as String?,
        opponentReplyId: json['opponent_reply'] as String?,
        opponentTeam: json['opponent_team'] as String?,
        opponentName: json['opponent_name'] as String?,
        opponentPhone: json['opponent_phone'] as String?,
        managerNote: json['manager_note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        replyCount: json['reply_count'] as int? ?? replies.where((r) => r.isPending).length,
        replies: replies,
      );

  bool get isRequested => status == OpponentStatus.requested;
  bool get isOpen => status == OpponentStatus.open;
  bool get isMatched => status == OpponentStatus.matched;

  /// The team that booked asked for it in the app.
  bool get askedInApp => requestedBy != null;

  int get hours => endsAt.difference(startsAt).inHours;

  bool hasStarted([DateTime? now]) => !startsAt.isAfter(now ?? DateTime.now());

  /// Still going on, and its game still to come: it can be posted, answered,
  /// matched or stopped.
  bool isUpcoming([DateTime? now]) => OpponentStatus.isLive(status) && !hasStarted(now);

  /// Teams waiting for the manager's answer.
  List<OpponentReply> get waiting => [for (final r in replies) if (r.isPending) r];

  /// How many teams wait for an answer: from [replies] when they're read.
  int get waitingCount => replies.isEmpty ? replyCount : waiting.length;

  /// It needs the manager now: a team's ask to post, or teams waiting for an answer.
  bool needsManager([DateTime? now]) => isUpcoming(now) && (isRequested || (isOpen && waitingCount > 0));

  OpponentPost copyWith({
    String? teamName,
    String? note,
    String? status,
    String? opponentReplyId,
    String? opponentTeam,
    String? opponentName,
    String? opponentPhone,
    String? managerNote,
    List<OpponentReply>? replies,
    bool clearOpponent = false,
  }) =>
      OpponentPost(
        id: id,
        venueId: venueId,
        groundId: groundId,
        bookingId: bookingId,
        startsAt: startsAt,
        endsAt: endsAt,
        teamName: teamName ?? this.teamName,
        contactName: contactName,
        contactPhone: contactPhone,
        note: note ?? this.note,
        status: status ?? this.status,
        requestedBy: requestedBy,
        opponentReplyId: clearOpponent ? null : opponentReplyId ?? this.opponentReplyId,
        opponentTeam: clearOpponent ? null : opponentTeam ?? this.opponentTeam,
        opponentName: clearOpponent ? null : opponentName ?? this.opponentName,
        opponentPhone: clearOpponent ? null : opponentPhone ?? this.opponentPhone,
        managerNote: managerNote ?? this.managerNote,
        createdAt: createdAt,
        replyCount: replyCount,
        replies: replies ?? this.replies,
      );
}

/// An open match anyone can ask to play (opponent_wanted): the team, when
/// and where, never a phone number. [myReplyId] and [myReplyStatus]: the
/// viewer's own request to play it; [isMine]: it's their own game.
class OpenMatch {
  final String id;
  final String venueId;
  final String groundId;
  final DateTime startsAt;
  final DateTime endsAt;
  final String teamName;
  final String? note;
  final String groundName;
  final String sport; // a Sport value
  final String? groundFormat; // e.g. 5-a-side
  final String venueName;
  final String? venueTown;
  final String venueDzongkhag;
  final int replyCount; // teams that have asked to play it, waiting
  final String? myReplyId;
  final String? myReplyStatus; // an OpponentReplyStatus value
  final bool isMine;

  const OpenMatch({
    required this.id,
    required this.venueId,
    required this.groundId,
    required this.startsAt,
    required this.endsAt,
    required this.teamName,
    this.note,
    this.groundName = '',
    this.sport = Sport.futsal,
    this.groundFormat,
    required this.venueName,
    this.venueTown,
    this.venueDzongkhag = '',
    this.replyCount = 0,
    this.myReplyId,
    this.myReplyStatus,
    this.isMine = false,
  });

  factory OpenMatch.fromJson(Map<String, dynamic> json) => OpenMatch(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        groundId: json['ground_id'] as String,
        startsAt: DateTime.parse(json['starts_at'] as String),
        endsAt: DateTime.parse(json['ends_at'] as String),
        teamName: json['team_name'] as String? ?? '',
        note: json['note'] as String?,
        groundName: json['ground_name'] as String? ?? '',
        sport: json['sport'] as String? ?? Sport.futsal,
        groundFormat: json['ground_format'] as String?,
        venueName: json['venue_name'] as String? ?? '',
        venueTown: json['venue_town'] as String?,
        venueDzongkhag: json['venue_dzongkhag'] as String? ?? '',
        replyCount: json['reply_count'] as int? ?? 0,
        myReplyId: json['my_reply_id'] as String?,
        myReplyStatus: json['my_reply_status'] as String?,
        isMine: json['is_mine'] as bool? ?? false,
      );

  /// The viewer has asked to play it, and is waiting (or chosen).
  bool get askedToPlay => myReplyId != null;

  /// 'Town, Dzongkhag' of the ground, or whichever of the two is known.
  String get venueLocation =>
      [venueTown, venueDzongkhag].where((part) => part != null && part.trim().isNotEmpty).join(', ');
}

/// A player's request to play, with the match it's for (my_opponent_replies).
class MyOpponentReply {
  final OpponentReply reply;
  final String postStatus; // an OpponentStatus value
  final DateTime startsAt;
  final DateTime endsAt;
  final String postTeamName; // the team they'd play
  final String? postNote;
  final String venueId;
  final String groundName;
  final String sport;
  final String venueName;
  final String? venueTown;
  final String venueDzongkhag;
  final String venuePhone;
  final String? venueWhatsapp;
  final String? teamContact; // who to call in the team they play, once chosen
  final String? teamPhone;

  const MyOpponentReply({
    required this.reply,
    required this.postStatus,
    required this.startsAt,
    required this.endsAt,
    required this.postTeamName,
    this.postNote,
    required this.venueId,
    this.groundName = '',
    this.sport = Sport.futsal,
    required this.venueName,
    this.venueTown,
    this.venueDzongkhag = '',
    this.venuePhone = '',
    this.venueWhatsapp,
    this.teamContact,
    this.teamPhone,
  });

  factory MyOpponentReply.fromJson(Map<String, dynamic> json) => MyOpponentReply(
        reply: OpponentReply.fromJson(json),
        postStatus: json['post_status'] as String? ?? OpponentStatus.open,
        startsAt: DateTime.parse(json['starts_at'] as String),
        endsAt: DateTime.parse(json['ends_at'] as String),
        postTeamName: json['post_team_name'] as String? ?? '',
        postNote: json['post_note'] as String?,
        venueId: json['venue_id'] as String,
        groundName: json['ground_name'] as String? ?? '',
        sport: json['sport'] as String? ?? Sport.futsal,
        venueName: json['venue_name'] as String? ?? '',
        venueTown: json['venue_town'] as String?,
        venueDzongkhag: json['venue_dzongkhag'] as String? ?? '',
        venuePhone: json['venue_phone'] as String? ?? '',
        venueWhatsapp: json['venue_whatsapp'] as String?,
        teamContact: json['team_contact'] as String?,
        teamPhone: json['team_phone'] as String?,
      );

  bool hasStarted([DateTime? now]) => !startsAt.isAfter(now ?? DateTime.now());

  /// Waiting or chosen, and the match still to come: shown first, and it can
  /// be taken back.
  bool isUpcoming([DateTime? now]) => OpponentReplyStatus.isActive(reply.status) && !hasStarted(now);

  String get venueLocation =>
      [venueTown, venueDzongkhag].where((part) => part != null && part.trim().isNotEmpty).join(', ');
}
