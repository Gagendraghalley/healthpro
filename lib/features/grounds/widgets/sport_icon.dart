import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';

/// The icon for one sport (a Sport value). Grounds are for every sport, so
/// places about grounds in general use [anySportIcon] rather than a ball.
IconData sportIcon(String? sport) => switch (sport) {
      Sport.futsal || Sport.football => Icons.sports_soccer_rounded,
      Sport.basketball => Icons.sports_basketball_rounded,
      Sport.badminton => Icons.sports_tennis_rounded,
      _ => anySportIcon,
    };

/// Sports grounds in general, whatever is played there.
const anySportIcon = Icons.stadium_rounded;
