import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';

/// The icon for one kind of inventory item (an InventoryCategory value).
IconData inventoryIcon(String category) => switch (category) {
      InventoryCategory.ball => Icons.sports_soccer_rounded,
      InventoryCategory.bibs => Icons.checkroom_rounded,
      InventoryCategory.cones => Icons.change_history_rounded,
      InventoryCategory.goals => Icons.sports_score_rounded,
      InventoryCategory.firstAid => Icons.medical_services_outlined,
      InventoryCategory.groundCare => Icons.grass_rounded,
      _ => inventoryCardIcon,
    };

/// A ground's inventory as a whole.
const inventoryCardIcon = Icons.inventory_2_outlined;
