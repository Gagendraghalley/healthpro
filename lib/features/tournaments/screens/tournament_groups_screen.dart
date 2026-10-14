import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../shared/models/tournament_extras.dart';
import '../../../shared/models/tournament_team.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/tournament_repository.dart';
import '../logic/draw.dart';
import '../providers/tournament_page.dart';
import '../providers/tournament_providers.dart';
import '../widgets/tournament_widgets.dart';

/// Groups and the draw (the manager)
/// Purpose: Puts the confirmed teams into the tournament's groups: by a
/// random draw (seeded teams one per group), and by hand, moving a team to
/// another group or giving it a seed. Not once a group match has a result.
/// Backend: save_groups.
/// Done when: Every confirmed team is in a group, ready for the fixtures.
class TournamentGroupsScreen extends ConsumerWidget {
  final String tournamentId;

  const TournamentGroupsScreen({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.groupsAndDraw)),
      body: SafeArea(
        child: AsyncView(
          value: ref.watch(tournamentPageProvider(tournamentId)),
          onRetry: () => ref.invalidate(tournamentPageProvider(tournamentId)),
          data: (page) => page == null || !page.canManage
              ? const EmptyState(icon: tournamentIcon, message: AppStrings.tournamentNotFound)
              : _GroupsEditor(page: page),
        ),
      ),
    );
  }
}

class _GroupsEditor extends ConsumerStatefulWidget {
  final TournamentPage page;

  const _GroupsEditor({required this.page});

  @override
  ConsumerState<_GroupsEditor> createState() => _GroupsEditorState();
}

class _GroupsEditorState extends ConsumerState<_GroupsEditor> {
  late List<TournamentGroup> _groups = [...widget.page.groups];
  late final Map<String, int?> _seeds = {for (final t in widget.page.confirmedTeams) t.id: t.seed};
  bool _changed = false;
  bool _saving = false;
  String? _error;

  List<TournamentTeam> get _teams => widget.page.confirmedTeams;

  bool get _locked =>
      widget.page.matches.any((m) => m.stage == MatchStage.group && m.isCompleted);

  Future<void> _draw() async {
    if (_groups.isNotEmpty) {
      final ok = await confirm(
        context,
        title: AppStrings.drawAgainTitle,
        message: AppStrings.drawAgainMessage,
        confirmLabel: AppStrings.drawGroups,
      );
      if (!ok) return;
    }
    final drawn = TournamentDraw.groups(
      [for (final t in _teams) (id: t.id, seed: _seeds[t.id])],
      widget.page.tournament.groupCount,
    );
    setState(() {
      _groups = [
        for (final (i, teams) in drawn.indexed)
          TournamentGroup(
            id: i < _groups.length ? _groups[i].id : null,
            name: TournamentDraw.groupName(i),
            teamIds: teams,
          ),
      ];
      _changed = true;
    });
  }

  Future<void> _edit(TournamentTeam team) async {
    final choice = await showAppSheet<({int? seed, int? group})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TeamPlaceSheet(
        team: team,
        seed: _seeds[team.id],
        groups: _groups,
        teamCount: _teams.length,
      ),
    );
    if (choice == null) return;
    setState(() {
      _seeds[team.id] = choice.seed;
      final to = choice.group;
      if (to != null) {
        _groups = [
          for (final (i, g) in _groups.indexed)
            g.withTeams([
              for (final id in g.teamIds)
                if (id != team.id) id,
              if (i == to) team.id,
            ]),
        ];
      }
      _changed = true;
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final t = widget.page.tournament;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(tournamentRepositoryProvider).saveGroups(t.id, _groups, _seeds);
      ref.invalidate(tournamentPageProvider(t.id));
      setState(() => _changed = false);
      messenger.showSnackBar(SnackBar(
          content: Text(widget.page.matches.isEmpty ? AppStrings.groupsSaved : AppStrings.groupsSavedRemake)));
    } catch (e) {
      if (mounted) {
        setState(() => _error = switch (e) {
              PostgrestException(code: 'KH409', :final message) => message,
              _ => ErrorMessages.from(e),
            });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final t = page.tournament;
    final p = context.palette;
    final placed = {for (final g in _groups) ...g.teamIds};
    final outside = [for (final team in _teams) if (!placed.contains(team.id)) team];
    final unpaid = page.teams.where((x) => x.awaitsPayment(t)).length;

    Widget teamTile(TournamentTeam team) => ListTile(
          dense: true,
          leading: TeamLogo(team: team, size: 30),
          title: Text(team.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          trailing: _seeds[team.id] == null
              ? null
              : Text(AppStrings.seedLabel(_seeds[team.id]!), style: TextStyle(color: p.brand, fontWeight: FontWeight.w700)),
          onTap: _locked ? null : () => _edit(team),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        InfoNote(icon: Icons.grid_view_rounded, text: AppStrings.groupsHint(t.groupCount, t.advancePerGroup)),
        if (unpaid > 0) ...[
          const SizedBox(height: 10),
          InfoNote(icon: Icons.payments_outlined, text: AppStrings.unpaidNotInDraw(unpaid)),
        ],
        if (_locked) ...[
          const SizedBox(height: 10),
          InfoNote(icon: Icons.lock_outline_rounded, iconColor: p.danger, text: AppStrings.groupsLocked),
        ],
        const SizedBox(height: 16),
        if (_teams.length < 2)
          const InfoNote(icon: Icons.groups_outlined, text: AppStrings.needTwoTeams)
        else if (!_locked)
          FilledButton.icon(
            icon: const Icon(Icons.shuffle_rounded),
            label: Text(_groups.isEmpty ? AppStrings.drawGroups : AppStrings.drawAgain),
            onPressed: _draw,
          ),
        const SizedBox(height: 16),
        for (final g in _groups) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Text(AppStrings.groupName(g.name), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                  if (g.teamIds.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Text(AppStrings.emptyGroup, style: TextStyle(color: p.muted)),
                    ),
                  for (final id in g.teamIds)
                    if (page.team(id) case final team?) teamTile(team),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (outside.isNotEmpty && _groups.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(AppStrings.notInAGroup, style: TextStyle(color: p.muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Card(child: Column(children: [for (final team in outside) teamTile(team)])),
        ],
        if (_groups.isEmpty && _teams.isNotEmpty) ...[
          Text(AppStrings.seedsBeforeDraw, style: TextStyle(color: p.muted)),
          const SizedBox(height: 8),
          Card(child: Column(children: [for (final team in _teams) teamTile(team)])),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          FormError(_error!),
        ],
        if (!_locked && (_changed || _groups.isNotEmpty)) ...[
          const SizedBox(height: 16),
          PrimaryButton(label: AppStrings.saveGroups, isLoading: _saving, onPressed: _changed ? _save : null),
        ],
      ],
    );
  }
}

/// A team's seed and group.
class _TeamPlaceSheet extends StatefulWidget {
  final TournamentTeam team;
  final int? seed;
  final List<TournamentGroup> groups;
  final int teamCount;

  const _TeamPlaceSheet({required this.team, required this.seed, required this.groups, required this.teamCount});

  @override
  State<_TeamPlaceSheet> createState() => _TeamPlaceSheetState();
}

class _TeamPlaceSheetState extends State<_TeamPlaceSheet> {
  late int? _seed = widget.seed;
  late int? _group = () {
    final i = widget.groups.indexWhere((g) => g.teamIds.contains(widget.team.id));
    return i < 0 ? null : i;
  }();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(widget.team.name),
          const SizedBox(height: 12),
          DropdownButtonFormField<int?>(
            initialValue: _seed,
            decoration: const InputDecoration(labelText: AppStrings.seed, helperText: AppStrings.seedHint),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text(AppStrings.noSeed)),
              for (var s = 1; s <= widget.teamCount; s++)
                DropdownMenuItem<int?>(value: s, child: Text(AppStrings.seedLabel(s))),
            ],
            onChanged: (s) => setState(() => _seed = s),
          ),
          if (widget.groups.isNotEmpty) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<int?>(
              initialValue: _group,
              decoration: const InputDecoration(labelText: AppStrings.groupLabel),
              items: [
                for (final (i, g) in widget.groups.indexed)
                  DropdownMenuItem<int?>(value: i, child: Text(AppStrings.groupName(g.name))),
              ],
              onChanged: (g) => setState(() => _group = g),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context, (seed: _seed, group: _group)),
            child: const Text(AppStrings.done),
          ),
        ],
      ),
    );
  }
}
