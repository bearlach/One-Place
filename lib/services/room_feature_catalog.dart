import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum RoomFeatureRole { parent, child }

extension RoomFeatureRoleX on RoomFeatureRole {
  bool matches(bool isParent) =>
      this == RoomFeatureRole.parent ? isParent : !isParent;
}

const Set<RoomFeatureRole> _bothRoles = {
  RoomFeatureRole.parent,
  RoomFeatureRole.child,
};

const Set<RoomFeatureRole> _parentOnlyRoles = {RoomFeatureRole.parent};

class RoomFeatureDefinition {
  final String id;
  final String label;
  final IconData icon;
  final Color iconColor;
  final String? requiredFeatureKey;
  final bool alwaysOn;
  final String? customIconColumn;
  final Set<RoomFeatureRole> viewRoles;
  final Set<RoomFeatureRole> manageRoles;
  final Set<RoomFeatureRole> useRoles;

  const RoomFeatureDefinition({
    required this.id,
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.viewRoles,
    required this.manageRoles,
    required this.useRoles,
    this.requiredFeatureKey,
    this.alwaysOn = false,
    this.customIconColumn,
  });
}

class RoomFeatureCatalog {
  static const String groupChatId = 'group_chat';
  static const String choresId = 'chores';
  static const String recipesId = 'recipes';
  static const String mealPlannerId = 'meal_planner';
  static const String locationId = 'location';
  static const String emergencyId = 'emergency';
  static const String activityReportId = 'activity_report';
  static const String calendarId = 'calendar';
  static const String galleryId = 'gallery';
  static const String characterId = 'character';
  static const String chatMediaFeatureKey = 'chat_media';
  static const String legacyRewardId = 'reward';

  /// Fitur yang dibuka tiap paket. Ini sumber kebenaran di sisi aplikasi,
  /// dipakai sebagai cadangan bila RPC `oneplace_room_features` lambat/gagal,
  /// supaya user yang sudah membayar tidak melihat fitur terkunci.
  static const Map<String, List<String>> planFeatureKeys = {
    'plus': [locationId, characterId, chatMediaFeatureKey],
    'family': [
      locationId,
      characterId,
      chatMediaFeatureKey,
      mealPlannerId,
      galleryId,
    ],
  };

  static List<String> featureKeysForPlan(String? planCode) {
    final code = planCode?.trim().toLowerCase() ?? '';
    return planFeatureKeys[code] ?? const <String>[];
  }

  /// Fitur yang hanya tersedia di paket Family (dipakai untuk pesan upgrade).
  static bool isFamilyOnlyFeature(String featureId) =>
      planFeatureKeys['plus']?.contains(featureId) == false &&
      planFeatureKeys['family']?.contains(featureId) == true;

  static List<RoomFeatureDefinition> get all => [
    RoomFeatureDefinition(
      id: groupChatId,
      label: 'feature.group_chat'.tr(),
      icon: Icons.chat_bubble_rounded,
      iconColor: AppColors.brown,
      viewRoles: _bothRoles,
      manageRoles: _bothRoles,
      useRoles: _bothRoles,
      alwaysOn: true,
    ),
    RoomFeatureDefinition(
      id: choresId,
      label: 'chores'.tr(),
      icon: Icons.checklist_rounded,
      iconColor: AppColors.brown,
      viewRoles: _bothRoles,
      manageRoles: _parentOnlyRoles,
      useRoles: _bothRoles,
    ),
    RoomFeatureDefinition(
      id: recipesId,
      label: 'home.feature_recipes'.tr(),
      icon: Icons.restaurant_menu_rounded,
      iconColor: AppColors.teal,
      viewRoles: _bothRoles,
      manageRoles: _bothRoles,
      useRoles: _bothRoles,
    ),
    RoomFeatureDefinition(
      id: mealPlannerId,
      label: 'home.feature_meal_planner'.tr(),
      icon: Icons.calendar_view_week_rounded,
      iconColor: AppColors.brown,
      viewRoles: _parentOnlyRoles,
      manageRoles: _parentOnlyRoles,
      useRoles: _parentOnlyRoles,
      requiredFeatureKey: mealPlannerId,
    ),
    RoomFeatureDefinition(
      id: locationId,
      label: 'feature.family_location'.tr(),
      icon: Icons.location_on_rounded,
      iconColor: AppColors.teal,
      viewRoles: _bothRoles,
      manageRoles: _bothRoles,
      useRoles: _bothRoles,
      requiredFeatureKey: locationId,
      customIconColumn: 'location_icon_url',
    ),
    RoomFeatureDefinition(
      id: emergencyId,
      label: 'feature.emergency_button'.tr(),
      icon: Icons.warning_amber_rounded,
      iconColor: Colors.red,
      viewRoles: _bothRoles,
      manageRoles: _bothRoles,
      useRoles: _bothRoles,
      customIconColumn: 'emergency_icon_url',
    ),
    RoomFeatureDefinition(
      id: activityReportId,
      label: 'home.feature_activity_report'.tr(),
      icon: Icons.assessment_rounded,
      iconColor: AppColors.teal,
      viewRoles: _parentOnlyRoles,
      manageRoles: _parentOnlyRoles,
      useRoles: _parentOnlyRoles,
    ),
    RoomFeatureDefinition(
      id: calendarId,
      label: 'calendar'.tr(),
      icon: Icons.calendar_month_rounded,
      iconColor: AppColors.teal,
      viewRoles: _bothRoles,
      manageRoles: _bothRoles,
      useRoles: _bothRoles,
    ),
    RoomFeatureDefinition(
      id: galleryId,
      label: 'gallery_family'.tr(),
      icon: Icons.photo_library_rounded,
      iconColor: AppColors.teal,
      viewRoles: _bothRoles,
      manageRoles: _bothRoles,
      useRoles: _bothRoles,
      requiredFeatureKey: galleryId,
    ),
    RoomFeatureDefinition(
      id: characterId,
      label: 'home.feature_character'.tr(),
      icon: Icons.face_retouching_natural_rounded,
      iconColor: AppColors.accent,
      viewRoles: _bothRoles,
      manageRoles: _bothRoles,
      useRoles: _bothRoles,
      requiredFeatureKey: characterId,
    ),
  ];

  static List<RoomFeatureDefinition> get forNewRoom => all
      .where(
        (feature) =>
            feature.requiredFeatureKey == null &&
            feature.viewRoles.contains(RoomFeatureRole.parent),
      )
      .toList();

  static List<String> get alwaysOnIds => all
      .where((feature) => feature.alwaysOn)
      .map((feature) => feature.id)
      .toList();

  static Map<String, String> get customIconColumns {
    final columns = <String, String>{};
    for (final feature in all) {
      if (feature.customIconColumn != null) {
        columns[feature.id] = feature.customIconColumn!;
      }
    }
    return columns;
  }

  static RoomFeatureDefinition? find(String id) {
    for (final feature in all) {
      if (feature.id == id) return feature;
    }
    return null;
  }

  static String labelOf(String id) => find(id)?.label ?? id;

  static String? requiredFeatureKey(String id) => find(id)?.requiredFeatureKey;

  static bool isFeatureOpen(
    RoomFeatureDefinition feature,
    Set<String> openFeatureKeys,
  ) {
    final key = feature.requiredFeatureKey;
    return key == null || openFeatureKeys.contains(key);
  }

  static bool isFeatureOpenById(String id, Set<String> openFeatureKeys) {
    final feature = find(id);
    if (feature == null) return true;
    return isFeatureOpen(feature, openFeatureKeys);
  }

  static bool isAlwaysOn(String id) => find(id)?.alwaysOn ?? false;

  static bool canView(String id, {required bool isParent}) {
    final feature = find(id);
    if (feature == null) return false;
    return feature.viewRoles.any((role) => role.matches(isParent));
  }

  static bool canManage(String id, {required bool isParent}) {
    final feature = find(id);
    if (feature == null) return false;
    return feature.manageRoles.any((role) => role.matches(isParent));
  }

  static bool canUse(String id, {required bool isParent}) {
    final feature = find(id);
    if (feature == null) return false;
    return feature.useRoles.any((role) => role.matches(isParent));
  }

  static List<RoomFeatureDefinition> visibleFor({required bool isParent}) => all
      .where(
        (feature) => feature.viewRoles.any((role) => role.matches(isParent)),
      )
      .toList();

  static List<String> normalizeIds(Object? rawFeatures) {
    if (rawFeatures is! List) return <String>[];

    final ids = <String>[];
    for (final value in rawFeatures) {
      final id = value.toString();
      final normalized = id == legacyRewardId ? activityReportId : id;
      if (!ids.contains(normalized)) ids.add(normalized);
    }
    return ids;
  }
}
