const List<String> characterAssets = [
  'assets/images/character_1.jpeg',
  // 'assets/images/character_2.jpeg', // aktifkan setelah file & pubspec siap
  // 'assets/images/character_3.jpeg', // aktifkan setelah file & pubspec siap
];

String characterAssetForUser(String? userId) {
  final id = userId ?? '';
  final index = id.hashCode.abs() % characterAssets.length;
  return characterAssets[index];
}