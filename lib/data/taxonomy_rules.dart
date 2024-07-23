// Genres, themes and eras: the ways readers browse the library.
//
// Pure Dart (no Flutter imports) so that tool/build_catalog.dart can use the
// same definitions to tag every catalogue book. Icons and colours for the UI
// live in lib/ui/taxonomy_style.dart.
//
// Matching uses the Library of Congress subject headings and bookshelves in
// the source catalogue, lower-cased. A rule matches when any of its keywords
// appears in any subject or shelf.

class Facet {
  const Facet(
    this.id,
    this.label,
    this.blurb, [
    this.keywords = const [],
    this.nonFiction = false,
  ]);
  final String id;
  final String label;
  final String blurb;
  final List<String> keywords;

  /// Only match subjects that aren't fiction ("England -- History" counts
  /// as History, "England -- History -- Fiction" doesn't).
  final bool nonFiction;

  bool matches(Iterable<String> lowerTags) => keywords.any(
    (k) => lowerTags.any(
      (t) => t.contains(k) && !(nonFiction && t.contains('fiction')),
    ),
  );
}

const genres = <Facet>[
  Facet('classics', 'Great Classics', 'Books that shaped literature', [
    'classics of literature',
    'best books ever',
    'harvard classics',
  ]),
  Facet('novels', 'Literary Fiction', 'Character-driven novels', [
    'category: novels',
    'psychological fiction',
    'domestic fiction',
    'bildungsromans',
  ]),
  Facet('mystery', 'Mystery & Crime', 'Detectives, puzzles and crimes', [
    'detective and mystery',
    'mystery fiction',
    'mystery and detective',
    'crime, thrillers',
    'detectives',
    'murder',
    'criminals',
    'police',
  ]),
  Facet('scifi', 'Science Fiction', 'Futures, space and invention', [
    'science fiction',
    'human-alien',
    'space ships',
    'interplanetary',
    'time travel',
    'robots',
    'life on other planets',
  ]),
  Facet('fantasy', 'Fantasy', 'Magic, quests and other worlds', [
    'fantasy fiction',
    'fantasy literature',
    'magic --',
    'dragons',
    'imaginary places',
    'wizards',
  ]),
  Facet('horror', 'Horror & Gothic', 'Ghosts, monsters and dread', [
    'horror',
    'ghost stories',
    'gothic',
    'vampires',
    'haunted',
    'supernatural -- fiction',
    'monsters',
  ]),
  Facet('romance', 'Romance', 'Love stories of every kind', [
    'love stories',
    'courtship',
    'romance fiction',
    'category: romance',
    'man-woman relationships',
  ]),
  Facet('adventure', 'Adventure', 'Journeys, danger and daring', [
    'adventure stories',
    'adventure and adventurers',
    'category: adventure',
    'sea stories',
    'pirates',
    'treasure',
    'shipwrecks',
  ]),
  Facet('historical', 'Historical Fiction', 'Stories set in the past', [
    'historical fiction',
    'historical novels',
  ]),
  Facet('western', 'Westerns', 'Frontier life and the Wild West', [
    'western stories',
    'frontier and pioneer life',
    'cowboys',
    'west (u.s.)',
  ]),
  Facet('war', 'War & Military', 'Soldiers, battles and their cost', [
    'war stories',
    'world war, 1914',
    'world war, 1939',
    'soldiers',
    'military',
    'history - warfare',
    'battles',
  ]),
  Facet('humour', 'Humour & Satire', 'Wit, comedy and satire', [
    'humorous',
    'wit and humor',
    'satire',
    'parodies',
    'category: humour',
    'comedy',
  ]),
  Facet('folklore', 'Myths & Fairy Tales', 'Legends, fables and folklore', [
    'fairy tales',
    'folklore',
    'legends',
    'mythology',
    'fables',
  ]),
  Facet('poetry', 'Poetry', 'Verse from every age', [
    'poetry',
    'poems',
    'ballads',
    'sonnets',
    'epic poetry',
  ]),
  Facet('drama', 'Plays & Drama', 'Tragedies, comedies and stage plays', [
    'drama',
    'plays',
    'tragedies',
    'comedies (drama)',
  ]),
  Facet('short', 'Short Stories', 'Tales to read in one sitting', [
    'short stories',
  ]),
  Facet('children', "Children's & Young Adult", 'For young readers', [
    "children's",
    'juvenile',
    'nursery rhymes',
    'young adult',
  ]),
  Facet('biography', 'Biography & Memoir', 'Real lives, letters and diaries', [
    'biography',
    'autobiography',
    'memoirs',
    'diaries',
    'biographies',
  ], true),
  Facet('history', 'History', 'How the world came to be', [
    '-- history',
    'category: history',
    'history, ancient',
    'civilization',
  ], true),
  Facet('philosophy', 'Philosophy', 'Big questions and how to live', [
    'philosophy',
    'ethics',
    'conduct of life',
    'stoics',
  ], true),
  Facet(
    'religion',
    'Religion & Spirituality',
    'Faith, scripture and meditation',
    [
      'religion',
      'christian',
      'bible',
      'theology',
      'buddhism',
      'islam',
      'hinduism',
      'sermons',
      'spirituality',
    ],
    true,
  ),
  Facet('science', 'Science & Nature', 'Discovery and the natural world', [
    'science',
    'natural history',
    'biology',
    'physics',
    'chemistry',
    'astronomy',
    'mathematics',
    'botany',
    'zoology',
    'geology',
  ], true),
  Facet('travel', 'Travel & Exploration', 'Voyages to far places', [
    'voyages and travels',
    'description and travel',
    'travel writing',
    'explorers',
    'discovery and exploration',
  ], true),
  Facet('essays', 'Essays & Letters', 'Ideas in short form', [
    'essays',
    'letters',
    'speeches',
    'addresses',
    'correspondence',
  ]),
  Facet('society', 'Politics & Society', 'Power, money and people', [
    'politics',
    'political science',
    'economics',
    'sociology',
    'law &',
    'social problems',
    'socialism',
  ], true),
  Facet('arts', 'Art & Music', 'Painting, music and architecture', [
    'category: art',
    'category: music',
    'architecture',
    'painting',
    'painters',
    'music --',
  ]),
  Facet('cooking', 'Food & Home', 'Recipes, crafts and household', [
    'cooking',
    'cookery',
    'recipes',
    'home economics',
    'needlework',
    'gardening',
  ]),
];

const themes = <Facet>[
  Facet('love', 'Love & Longing', 'Hearts won and lost', [
    'love stories',
    'courtship',
    'man-woman relationships',
    'marriage',
    'married people',
    'triangles (interpersonal',
  ]),
  Facet('family', 'Family Ties', 'Parents, siblings and inheritance', [
    'families',
    'family',
    'siblings',
    'brothers',
    'sisters',
    'fathers and',
    'mothers and',
    'orphans',
    'inheritance and succession',
  ]),
  Facet('coming_of_age', 'Coming of Age', 'Growing up and finding a place', [
    'bildungsromans',
    'coming of age',
    'youth',
    'teenagers',
    'schools',
    'boarding schools',
  ]),
  Facet('friendship', 'Friendship', 'Bonds that hold', ['friendship']),
  Facet('sea', 'The Sea', 'Ships, sailors and islands', [
    'sea stories',
    'seafaring life',
    'sailors',
    'shipwrecks',
    'pirates',
    'islands',
    'whaling',
    'ocean',
  ]),
  Facet('crime', 'Crime & Justice', 'Wrongs, trials and revenge', [
    'murder',
    'criminals',
    'crime',
    'trials',
    'prisons',
    'revenge',
    'detectives',
  ]),
  Facet('supernatural', 'The Supernatural', 'Ghosts, magic and the uncanny', [
    'ghost',
    'supernatural',
    'vampires',
    'witches',
    'occult',
    'demonology',
    'magic',
  ]),
  Facet('class', 'Wealth & Class', 'Rich, poor and the space between', [
    'social classes',
    'poverty',
    'wealth',
    'upper class',
    'aristocracy',
    'working class',
    'rich people',
  ]),
  Facet('power', 'Power & Politics', 'Rulers, rebels and revolutions', [
    'political fiction',
    'kings and rulers',
    'revolutions',
    'politics and government',
    'dictators',
    'queens',
  ]),
  Facet('utopia', 'Utopias & Dystopias', 'Perfect worlds and broken ones', [
    'utopias',
    'dystopias',
    'utopian',
  ]),
  Facet('survival', 'Survival', 'Against nature and the odds', [
    'survival',
    'castaways',
    'wilderness',
    'shipwreck survival',
  ]),
  Facet('nature', 'Animals & Nature', 'Creatures and the wild', [
    'animals',
    'dogs',
    'horses',
    'birds',
    'natural history',
    'nature',
    'country life',
    'cats',
  ]),
  Facet('faith', 'Faith & Doubt', 'Belief and its questions', [
    'christian life',
    'faith',
    'clergy',
    'conversion',
    'religious',
  ]),
  Facet('women', "Women's Lives", 'Women in their own words and worlds', [
    'women',
    'young women',
    'feminism',
    "women's rights",
    'mothers',
    'girls',
  ]),
  Facet('exploration', 'Exploration', 'Maps, expeditions and the unknown', [
    'voyages and travels',
    'explorers',
    'discoveries',
    'expeditions',
    'space flight',
    'arctic regions',
  ]),
  Facet('mind', 'The Mind', 'Madness, dreams and identity', [
    'psychological fiction',
    'insanity',
    'mental illness',
    'dreams',
    'identity (psychology)',
    'psychology',
  ]),
  Facet('freedom', 'Slavery & Freedom', 'Bondage and liberation', [
    'slavery',
    'slaves',
    'abolition',
    'freedmen',
    'fugitive slaves',
  ]),
  Facet('war_cost', 'War & Its Cost', 'Those who fight and those left behind', [
    'war stories',
    'world war',
    'soldiers',
    'battles',
    'veterans',
  ]),
  Facet('holidays', 'Holidays & Christmas', 'Festive and seasonal tales', [
    'christmas',
    'holidays',
  ]),
];

/// Eras from the author's dates.
const eras = <Facet>[
  Facet('ancient', 'Ancient World', 'Before 500 AD'),
  Facet('medieval', 'Middle Ages', '500 – 1499'),
  Facet('renaissance', 'Renaissance & Early Modern', '1500 – 1699'),
  Facet('c18', '18th Century', '1700s'),
  Facet('c19', '19th Century', '1800s'),
  Facet('c20', '20th Century', '1900s'),
];

/// Picks an era from an author's birth/death years (negative = BC).
String? eraFor(int? birth, int? death) {
  final year = death ?? (birth == null ? null : birth + 50);
  if (year == null) return null;
  if (year < 500) return 'ancient';
  if (year < 1500) return 'medieval';
  if (year < 1700) return 'renaissance';
  if (year < 1800) return 'c18';
  if (year < 1900) return 'c19';
  return 'c20';
}

Facet? facetById(String kind, String id) {
  final list = switch (kind) {
    'genre' => genres,
    'theme' => themes,
    'era' => eras,
    _ => const <Facet>[],
  };
  for (final f in list) {
    if (f.id == id) return f;
  }
  return null;
}
