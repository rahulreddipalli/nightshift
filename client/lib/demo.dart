import 'models.dart';

class DemoTitle {
  final String name, genre, description;
  final int art;
  final int? sequence;
  const DemoTitle(this.name, this.genre, this.description, this.art,
      [this.sequence]);
  int get order => sequence ?? art;
  Game get game => Game('demo-$order', name, null, null);
}

const demoTitles = [
  DemoTitle(
      'Afterlight',
      'Open-world action',
      'Explore a city caught between the neon-lit night and the first light of dawn.',
      0),
  DemoTitle('Iron Meridian', 'Action RPG',
      'Uncover a lost civilization in a sweeping desert expedition.', 1),
  DemoTitle('Glass Sea', 'Adventure',
      'Follow the tide into an uncharted world of crystalline oceans.', 2),
  DemoTitle('Ashen Crown', 'Action RPG',
      'Journey through a fallen kingdom where ancient embers still burn.', 3),
  DemoTitle('Hollow Signal', 'Sci-fi horror',
      'Investigate a mysterious transmission aboard an abandoned station.', 4),
  DemoTitle(
      'Skybreaker',
      'Flight adventure',
      'Soar across mountain peaks and discover what lies beyond the clouds.',
      5),
  DemoTitle('Neon Courier', 'Arcade racing',
      'Deliver parcels through the rain-soaked lower city.', 0, 6),
  DemoTitle('Dustbound', 'Survival',
      'Cross the dunes before the next sandstorm.', 1, 7),
  DemoTitle('Frostline', 'Exploration',
      'Follow a flickering beacon across a frozen sea.', 2, 8),
  DemoTitle('Emberwatch', 'Strategy',
      'Hold a mountain pass against the advancing army.', 3, 9),
  DemoTitle('Silent Relay', 'Sci-fi adventure',
      'Restore a missing signal on an abandoned platform.', 4, 10),
  DemoTitle('Cloudrunner', 'Flight racing',
      'Race through canyons on a planet of clouds.', 5, 11),
  DemoTitle('Midnight Circuit', 'Puzzle',
      'Untangle the grid that keeps the city lit.', 0, 12),
  DemoTitle('Sunken Atlas', 'Adventure',
      'Chart the ruins beyond the edge of the map.', 1, 13),
  DemoTitle('Glacier Drift', 'Sport',
      'Carve a course through fields of floating ice.', 2, 14),
  DemoTitle('Blackstone Keep', 'Action RPG',
      'Explore the chambers beneath the ruined keep.', 3, 15),
  DemoTitle('Signal Below', 'Mystery',
      'Trace strange broadcasts through a sealed research station.', 4, 16),
  DemoTitle('Starfall Route', 'Flight adventure',
      'Guide a rescue convoy past a falling comet.', 5, 17),
];

DemoTitle? demoTitle(Game game) {
  for (final title in demoTitles) {
    if (title.game.id == game.id) return title;
  }
  return null;
}
