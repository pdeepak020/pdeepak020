import 'models.dart';

typedef _Item = (String english, String hindi, double quantity, String unit);

/// A starting list the customer can edit before looking for shops.
class ReadyList {
  const ReadyList(this.english, this.hindi, this.picture, this._items);

  final String english;
  final String hindi;
  final String picture;
  final List<_Item> _items;

  List<ParsedListItem> itemsFor({required bool useHindi}) => [
    for (final (english, hindi, quantity, unit) in _items)
      ParsedListItem(
        name: useHindi ? hindi : english,
        normalizedName: english.toLowerCase(),
        quantity: quantity,
        unit: unit,
      ),
  ];
}

const readyLists = [
  ReadyList('Monthly ration', 'महीने का राशन', 'kirana', [
    ('Atta', 'आटा', 10, 'kg'),
    ('Rice', 'चावल', 5, 'kg'),
    ('Toor dal', 'अरहर दाल', 2, 'kg'),
    ('Sugar', 'चीनी', 2, 'kg'),
    ('Salt', 'नमक', 2, 'packet'),
    ('Mustard oil', 'सरसों तेल', 2, 'litre'),
    ('Tea', 'चाय पत्ती', 1, 'packet'),
    ('Turmeric', 'हल्दी', 1, 'packet'),
    ('Soap', 'साबुन', 4, 'piece'),
    ('Detergent', 'कपड़े धोने का पाउडर', 1, 'packet'),
  ]),
  ReadyList('Pooja items', 'पूजा सामग्री', 'pooja', [
    ('Incense sticks', 'अगरबत्ती', 1, 'packet'),
    ('Camphor', 'कपूर', 1, 'packet'),
    ('Ghee', 'घी', 1, 'packet'),
    ('Cotton wicks', 'रुई बत्ती', 1, 'packet'),
    ('Roli', 'रोली', 1, 'packet'),
    ('Coconut', 'नारियल', 1, 'piece'),
    ('Marigold garland', 'गेंदे की माला', 2, 'piece'),
  ]),
  ReadyList('Diwali', 'दिवाली', 'diwali', [
    ('Diya', 'दीये', 1, 'dozen'),
    ('Candles', 'मोमबत्ती', 1, 'packet'),
    ('Ghee', 'घी', 1, 'packet'),
    ('Sugar', 'चीनी', 2, 'kg'),
    ('Maida', 'मैदा', 1, 'kg'),
    ('LED bulb 9W', 'LED bulb 9W', 2, 'piece'),
    ('Sweets', 'मिठाई', 1, 'packet'),
  ]),
  ReadyList('Holi', 'होली', 'holi', [
    ('Gulal', 'गुलाल', 4, 'packet'),
    ('Maida', 'मैदा', 2, 'kg'),
    ('Khoya', 'खोया', 1, 'kg'),
    ('Sugar', 'चीनी', 2, 'kg'),
    ('Cooking oil', 'खाने का तेल', 2, 'litre'),
    ('Milk', 'दूध', 2, 'litre'),
  ]),
  ReadyList('Eid', 'ईद', 'eid', [
    ('Vermicelli', 'सेवई', 2, 'packet'),
    ('Milk', 'दूध', 3, 'litre'),
    ('Sugar', 'चीनी', 1, 'kg'),
    ('Basmati rice', 'बासमती चावल', 3, 'kg'),
    ('Dry fruits', 'सूखे मेवे', 1, 'packet'),
    ('Ghee', 'घी', 1, 'packet'),
  ]),
];
