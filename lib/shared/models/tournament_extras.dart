import '../../core/constants/app_constants.dart';

// The rest of a tournament's page (supabase/updates.sql, section 16):
// groups, officials, winners and awards, announcements and documents.

class TournamentGroup {
  final String? id; // null: not saved yet
  final String name; // 'A', 'B'...
  final List<String> teamIds; // filled in from the teams' group_id

  const TournamentGroup({this.id, required this.name, this.teamIds = const []});

  factory TournamentGroup.fromJson(Map<String, dynamic> json, {List<String> teamIds = const []}) =>
      TournamentGroup(id: json['id'] as String, name: json['name'] as String? ?? '', teamIds: teamIds);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'team_ids': teamIds};

  TournamentGroup withTeams(List<String> teamIds) => TournamentGroup(id: id, name: name, teamIds: teamIds);
}

/// A referee or other official. Only the manager sees [phone].
class TournamentOfficial {
  final String? id; // null: not saved yet
  final String name;
  final String? phone;
  final String role; // an OfficialRole value

  const TournamentOfficial({this.id, required this.name, this.phone, this.role = OfficialRole.referee});

  /// The columns everyone may read (no phone).
  static const publicColumns = 'id, tournament_id, name, role';

  factory TournamentOfficial.fromJson(Map<String, dynamic> json) => TournamentOfficial(
        id: json['id'] as String?,
        name: json['name'] as String? ?? '',
        phone: json['phone'] as String?,
        role: json['role'] as String? ?? OfficialRole.referee,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'phone': phone, 'role': role};
}

/// A winner or an award: for a team (champion, fair play) or a player.
class TournamentAward {
  final String kind; // an AwardKind value
  final String? title; // an 'other' award's own name
  final String? teamId;
  final String? playerId;
  final String? playerName;
  final String? note; // e.g. '7 goals'

  const TournamentAward({required this.kind, this.title, this.teamId, this.playerId, this.playerName, this.note});

  factory TournamentAward.fromJson(Map<String, dynamic> json) => TournamentAward(
        kind: json['kind'] as String? ?? AwardKind.other,
        title: json['title'] as String?,
        teamId: json['team_id'] as String?,
        playerId: json['player_id'] as String?,
        playerName: json['player_name'] as String?,
        note: json['note'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'title': title,
        'team_id': teamId,
        'player_id': playerId,
        'player_name': playerName,
        'note': note,
      };
}

class TournamentAnnouncement {
  final String id;
  final String title;
  final String? body;
  final DateTime createdAt;

  const TournamentAnnouncement({required this.id, required this.title, this.body, required this.createdAt});

  factory TournamentAnnouncement.fromJson(Map<String, dynamic> json) => TournamentAnnouncement(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        body: json['body'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

/// Rules or another document: a PDF or photo in tournament-files, or a link.
class TournamentDocument {
  final String id;
  final String title;
  final String url;
  final String fileType; // a DocumentType value

  const TournamentDocument({required this.id, required this.title, required this.url, this.fileType = DocumentType.pdf});

  factory TournamentDocument.fromJson(Map<String, dynamic> json) => TournamentDocument(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        url: json['url'] as String? ?? '',
        fileType: json['file_type'] as String? ?? DocumentType.pdf,
      );
}

/// Time already taken on a ground (tournament_busy_times): fixtures are
/// planned around it.
typedef BusySpan = ({String groundId, DateTime start, DateTime end});
