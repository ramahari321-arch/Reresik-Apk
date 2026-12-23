import 'package:material_ui/material_ui.dart';

IconData wasteCategoryIcon(String category) => switch (category) {
  'Organik' => Icons.eco_outlined,
  'Plastik' => Icons.shopping_bag_outlined,
  'Puing Bangunan' => Icons.construction_outlined,
  'Berbahaya' => Icons.warning_amber_outlined,
  'Campuran' => Icons.layers_outlined,
  _ => Icons.delete_outline,
};
