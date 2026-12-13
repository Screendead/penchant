// The supermarket a shopping line searches (docs/fitness/coach-kitchen.md,
// "What the person sees"). Each URL is the shop's own product search, checked
// live in a browser on 2026-12-13; Co-op is left out because its site has
// no product search to link to (its search finds recipes, and its shop's
// search URL sends you to the home page).

enum Supermarket {
  tesco('Tesco'),
  sainsburys('Sainsbury’s'),
  asda('Asda'),
  morrisons('Morrisons'),
  ocado('Ocado'),
  waitrose('Waitrose'),
  aldi('Aldi'),
  lidl('Lidl'),
  iceland('Iceland'),
  marksAndSpencer('M&S');

  const Supermarket(this.label);

  final String label;

  static Supermarket? read(Object? value) =>
      values.where((Supermarket s) => s.name == value).firstOrNull;

  /// The shop's search for [name]: a universal link, so it opens the shop's
  /// app where one is installed.
  Uri search(String name) {
    final String q = Uri.encodeComponent(name.trim());
    return Uri.parse(switch (this) {
      tesco => 'https://www.tesco.com/shop/en-GB/search?query=$q',
      sainsburys =>
        'https://www.sainsburys.co.uk/groceries/search?searchTerm=$q',
      asda => 'https://www.asda.com/groceries/search/$q',
      morrisons => 'https://groceries.morrisons.com/search?q=$q',
      ocado => 'https://www.ocado.com/search?q=$q',
      waitrose => 'https://www.waitrose.com/ecom/shop/search?&searchTerm=$q',
      aldi => 'https://www.aldi.co.uk/results?q=$q',
      lidl => 'https://www.lidl.co.uk/q/search?q=$q',
      iceland => 'https://www.iceland.co.uk/search?q=$q',
      marksAndSpencer =>
        'https://www.marksandspencer.com/food/search?searchTerm=$q',
    });
  }
}
