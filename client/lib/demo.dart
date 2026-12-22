import 'models.dart';

class DemoTitle {
  final String name, genre, description;
  final int art;
  const DemoTitle(this.name, this.genre, this.description, this.art);
  Game get game => Game('demo-$art', name, null, null);
}

const demoTitles = [
  DemoTitle('Afterlight', 'Open-world action',
      'Explore a city caught between the neon-lit night and the first light of dawn.', 0),
  DemoTitle('Iron Meridian', 'Action RPG',
      'Uncover a lost civilization in a sweeping desert expedition.', 1),
  DemoTitle('Glass Sea', 'Adventure',
      'Follow the tide into an uncharted world of crystalline oceans.', 2),
  DemoTitle('Ashen Crown', 'Action RPG',
      'Journey through a fallen kingdom where ancient embers still burn.', 3),
  DemoTitle('Hollow Signal', 'Sci-fi horror',
      'Investigate a mysterious transmission aboard an abandoned station.', 4),
  DemoTitle('Skybreaker', 'Flight adventure',
      'Soar across mountain peaks and discover what lies beyond the clouds.', 5),
];

DemoTitle? demoTitle(Game game) {
  for (final title in demoTitles) {
    if (title.game.id == game.id) return title;
  }
  return null;
}
