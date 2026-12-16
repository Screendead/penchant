// Each supermarket's search link: the shop's own product search, the name
// encoded so accents and an ampersand reach it intact.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/kitchen/supermarket.dart';

void main() {
  test('every shop searches for the name, encoded', () {
    const String creme = 'cr%C3%A8me%20fra%C3%AEche';
    expect(
      <Supermarket, String>{
        for (final Supermarket s in Supermarket.values)
          s: s.search(' crème fraîche ').toString(),
      },
      <Supermarket, String>{
        Supermarket.tesco:
            'https://www.tesco.com/shop/en-GB/search?query=$creme',
        Supermarket.sainsburys:
            'https://www.sainsburys.co.uk/groceries/search?searchTerm=$creme',
        Supermarket.asda: 'https://www.asda.com/groceries/search/$creme',
        Supermarket.morrisons:
            'https://groceries.morrisons.com/search?q=$creme',
        Supermarket.ocado: 'https://www.ocado.com/search?q=$creme',
        Supermarket.waitrose:
            'https://www.waitrose.com/ecom/shop/search?&searchTerm=$creme',
        Supermarket.aldi: 'https://www.aldi.co.uk/results?q=$creme',
        Supermarket.lidl: 'https://www.lidl.co.uk/q/search?q=$creme',
        Supermarket.iceland: 'https://www.iceland.co.uk/search?q=$creme',
        Supermarket.marksAndSpencer:
            'https://www.marksandspencer.com/food/search?searchTerm=$creme',
      },
    );
  });

  test('an ampersand or slash stays inside the search, not the URL', () {
    final Uri tesco = Supermarket.tesco.search('salt & pepper');
    expect(tesco.toString(), endsWith('?query=salt%20%26%20pepper'));
    expect(tesco.queryParameters, <String, String>{'query': 'salt & pepper'});
    final Uri asda = Supermarket.asda.search('salt & pepper / mix');
    expect(asda.pathSegments.last, 'salt & pepper / mix');
  });

  test('a stored name reads back; anything else is none', () {
    for (final Supermarket s in Supermarket.values) {
      expect(Supermarket.read(s.name), s);
    }
    expect(Supermarket.read('coop'), isNull);
    expect(Supermarket.read(null), isNull);
  });
}
