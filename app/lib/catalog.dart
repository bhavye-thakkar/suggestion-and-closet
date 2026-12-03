// The built-in closet (the website's copy is web/components/closet/catalog.ts).
import 'garment.dart';

// Photos from the 21st.dev demo, bundled so the closet works offline (and on Flutter web, where the CDN blocks CORS).
String _img(String hash) => 'assets/garments/$hash.webp';

final railItems = <RailGarment>[
  RailGarment(
      id: 'bone-tee',
      name: 'Heavyweight tee · Bone',
      description: '240 gsm organic cotton with a tonal DHxWHY embroidery on the chest.',
      details: const ['240 gsm', 'Regular fit', 'Tonal embroidery'],
      image: _img('1485bf44725b18fcdba71bfae54d67d648ab3bff4b24215a042c0cc4c895a2e6'),
      backImage: _img('69937e656430ae33d950303e0d53051273e5b02189750ef1e7429ec4bbf95e20'),
      sideImage: _img('838468c32f16b4acba62e4601276737411156052444712ff2534fefe994a7bed')),
  RailGarment(
      id: 'cc-graphic',
      name: 'Graphic tee · CCgather',
      description: 'Black tee with the CCgather wordmark printed front and back.',
      details: const ['240 gsm', 'Regular fit', 'Screen print'],
      image: _img('d769f183472d0fd98a7aff2a643593748cd36ef9da1497d9bf6f0d87d1025a9b'),
      backImage: _img('fec6f7e96b198cc5b9aad333ca2c4c10968a746d87f6dc11d9c118607b509058'),
      sideImage: _img('b3b6984ea94b8b8cd19fb15387e89dca457ac0f947115c2a54a33217e4fb4571')),
  RailGarment(
      id: 'oxford-sky',
      name: 'Oxford shirt · Sky',
      description: 'Pale sky oxford with a button-down collar and a tiny Maestiq embroidery.',
      details: const ['Oxford cotton', 'Button-down collar', 'Chest pocket'],
      image: _img('470a7723cef068f81e8a4c09d1ab3f8630c61b734c2168b10f3858e45efbf31f'),
      backImage: _img('9be14e5dce879756775677e2d82dadc2ad9a1690b7df2f82de360cb3600d0ee5'),
      sideImage: _img('5984d5ca60fd1aeee7e688ec33c2219a1c537fcde90d2accab813c13985f8632')),
  RailGarment(
      id: 'cardigan-olive',
      name: 'Knit cardigan · Olive',
      description: 'Chunky olive wool cardigan with wooden buttons and ribbed trims.',
      details: const ['Lambswool', 'Wooden buttons', 'V-neck'],
      image: _img('581b13c5ca241c653dc94d2c8048c92a60f022cfbaaf153261076d3a6655827e'),
      backImage: _img('d9178d906d37268565cf10af3431aee543aacfc73610f7fa7b0fa4758c498cb3'),
      sideImage: _img('dee1c529600e0460413f1a9b07a29bedb7ea7dc96181fce5d9d6501231e6e45d')),
  RailGarment(
      id: 'hoodie-heather',
      name: 'Hoodie · Maestiq',
      description: 'Heather fleece hoodie with the Maestiq wordmark across the chest.',
      details: const ['400 gsm fleece', 'Kangaroo pocket', 'Chest print'],
      image: _img('51750ba098dd622df46695bca781b3f0ec336a36b93b070e638cc04455def6d6'),
      backImage: _img('e75c4ac8fb7f14caae756338a31f81f1437bb312b78e0d7d906e9f956e7968fa'),
      sideImage: _img('a2eb2463d52146c341ede6bb9f6067e917a23eb29b7b1d1d4c40ac084a01c7ce')),
  RailGarment(
      id: 'sweat-lilac',
      name: 'Crewneck sweatshirt · Lilac',
      description: 'Muted lilac fleece crewneck with a raised DHxWHY puff print.',
      details: const ['400 gsm fleece', 'Ribbed trims', 'Puff print'],
      image: _img('8e38660e2add9637c27846d9b8d620f2abb228a5a153ccfd7b1c808b6845e1f8'),
      backImage: _img('b9214a6e009ce4b3044595a51ea010c299135bab5b26775c43d7175c86e77898'),
      sideImage: _img('591872e42b483c43c1cd08a3ac4d7d40c0b5fa2bc585a36096faded2e696e84e')),
  RailGarment(
      id: 'polo-forest',
      name: 'Piqué polo · Forest',
      description: 'Forest piqué polo with a bone CCgather embroidery on the chest.',
      details: const ['Piqué knit', 'Two-button placket', 'Embroidered'],
      image: _img('19fe43cb681195ae227e3164088d86a07a1b6e33cc54c6e35637374736a16894'),
      backImage: _img('e095182b1a7f04e600c5662aa871b4c055c294b152586817d84e312c22f744cf'),
      sideImage: _img('005a8e10be234bc40917f3153208b8196ba1610c53c987e39942da1f4a7cd808')),
  RailGarment(
      id: 'henley-brick',
      name: 'Henley · Brick',
      description: 'Dusty brick henley with a three-button placket, worn in from day one.',
      details: const ['Slub cotton', 'Three buttons', 'Long sleeve'],
      image: _img('84aa4b0e21ed11fcbc083647a607b94ee3a6c21cb66c114cfb1dad0792c15499'),
      backImage: _img('01c299df56a29afca8dad4a64858bd506667338bfbd0435118e6c3698c7881b3'),
      sideImage: _img('9ca38eeb156aae7d199d3c1ffb7947e395f77d1f094eea006c1b5fbb22352b4e')),
  RailGarment(
      id: 'breton',
      name: 'Breton long sleeve',
      description: 'Classic ink-and-bone Breton stripe with a boat neck.',
      details: const ['220 gsm', 'Boat neck', 'Long sleeve'],
      image: _img('096002a95aba7de9c197de4cb5c78cbbe17c1677b19c547cc20c6dbef47a899c'),
      backImage: _img('74408a7dbb4f4fc6761ebb8d6ed93187248cddf75e1c2e70d38d04dfdd328776'),
      sideImage: _img('eda3afca537071a80d7d82b3f0d1055b56f1f3263c20772224bae6660bf4072c')),
  RailGarment(
      id: 'oversized-ochre',
      name: 'Oversized tee · CCgather',
      description: 'Boxy ochre tee with a small chest mark and a large CCgather back print.',
      details: const ['Oversized', 'Dropped shoulder', 'Back print'],
      image: _img('7208c811f54e123dd7b1a5c1c3926f43ca832f6c4c20c45de10671ffd544409d'),
      backImage: _img('d356989b7bc741c5cfc934cac34983dfb24d5d6a6b6e7b8b7f6b27cd3eceae69'),
      sideImage: _img('bf94beeafb21f9cb21aa45057a67dc8a2e23ba95c7ac0f79dd27ba3ce4a1230c')),
];

// Drawn pieces (web/scripts/draw-art.mjs renders them into assets/art/).
String _art(String id, String view) => 'assets/art/$id-$view.webp';
RailGarment _drawn(String id, String name, String description, List<String> details, {bool hanging = false}) {
  // shoes and watches hang from a hook in their own drawings ("-hang-" views)
  final v = hanging ? 'hang-' : '';
  return RailGarment(
    id: id,
    name: name,
    description: description,
    details: details,
    image: _art(id, '${v}front'),
    backImage: _art(id, '${v}back'),
    sideImage: _art(id, '${v}side'),
  );
}

final bottomItems = <RailGarment>[
  _drawn('jeans-indigo', 'Slim jeans · Indigo', 'Dark rinse denim with copper rivets and a slim, tapered leg.',
      const ['13.5 oz denim', 'Slim taper', 'Button fly']),
  _drawn('jeans-light', 'Straight jeans · Light wash', 'Sun-faded light wash with soft fades on the thighs and knees.',
      const ['12 oz denim', 'Straight leg', 'Zip fly']),
  _drawn('jeans-black', 'Relaxed jeans · Washed black', 'Roomy washed-black denim that fades to charcoal with wear.',
      const ['13 oz denim', 'Relaxed fit', 'Grey stitching']),
  _drawn('chinos-khaki', 'Chinos · Khaki', 'Pressed cotton twill chinos with slanted pockets and a sharp crease.',
      const ['Cotton twill', 'Tapered', 'Pressed crease']),
  _drawn('shorts-olive', 'Cargo shorts · Olive', 'Ripstop cargo shorts with flapped side pockets, cut above the knee.',
      const ['Ripstop', '9" inseam', 'Cargo pockets']),
];

final sockItems = <RailGarment>[
  _drawn('socks-white', 'Crew socks · White', 'Everyday cotton crew socks with a cushioned foot.', const ['Combed cotton', 'Crew height', 'Cushioned sole']),
  _drawn('socks-charcoal', 'Ribbed socks · Charcoal', 'Fine-ribbed charcoal socks that sit neatly under trousers.',
      const ['Mercerised cotton', 'Mid-calf', 'Fine rib']),
  _drawn('socks-stripe', 'Striped socks · Navy & red', 'Navy socks with red and white bands for a bit of colour.',
      const ['Cotton blend', 'Crew height', 'Striped']),
  _drawn(
      'socks-oat', 'Hiking socks · Oatmeal', 'Thick merino-blend hiking socks in an oatmeal marl.', const ['Merino blend', 'Boot height', 'Reinforced heel']),
];

final shoeItems = <RailGarment>[
  _drawn('shoe-white-sneaker', 'Leather sneakers · White', 'Clean white leather low-tops on a stitched cupsole.',
      const ['Full-grain leather', 'Cupsole', 'Flat laces'],
      hanging: true),
  _drawn(
      'shoe-runner', 'Running shoes · Black & volt', 'Light knit runners on a thick, springy foam midsole.', const ['Knit upper', 'Foam midsole', '8 mm drop'],
      hanging: true),
  _drawn('shoe-chelsea', 'Chelsea boots · Tan suede', 'Tan suede Chelsea boots with elastic sides and a stacked heel.',
      const ['Suede', 'Elastic sides', 'Stacked heel'],
      hanging: true),
  _drawn('shoe-loafer', 'Penny loafers · Brown', 'Polished brown leather loafers with a classic penny strap.',
      const ['Calf leather', 'Leather sole', 'Penny strap'],
      hanging: true),
];

final watchItems = <RailGarment>[
  _drawn('watch-diver', 'Diver · Black', 'Steel dive watch with a rotating bezel and a solid bracelet.', const ['40 mm', '200 m water resistant', 'Automatic'],
      hanging: true),
  _drawn('watch-dress', 'Dress watch · Cream', 'Slim cream-dial dress watch on brown leather.', const ['38 mm', 'Sapphire crystal', 'Leather strap'],
      hanging: true),
  _drawn('watch-field', 'Field watch · Olive', 'Legible black-dial field watch on an olive canvas strap.', const ['38 mm', '24-hour track', 'Canvas strap'],
      hanging: true),
  _drawn('watch-smart', 'Smartwatch · Midnight', 'Square smartwatch with activity rings on a midnight sport band.', const ['45 mm', 'Heart rate', 'Sport band'],
      hanging: true),
  _drawn('watch-chrono', 'Chronograph · Blue', 'Navy sunburst chronograph with three sub-dials and a steel bracelet.',
      const ['41 mm', 'Chronograph', 'Steel bracelet'],
      hanging: true),
];

/// The built-in pieces per category (the closet on first run; also the drawings offered when adding).
Map<String, List<RailGarment>> startingCloset() => {
      'tees-shirts': [...railItems],
      'bottom-wear': [...bottomItems],
      'socks': [...sockItems],
      'shoes': [...shoeItems],
      'watches': [...watchItems],
    };

/// Header lines for a category holding [n] pieces.
(String, String) headline(int n) => (
      n == 0 ? 'New season · Coming soon' : 'New season · $n ${n == 1 ? 'piece' : 'pieces'} on the rail',
      'A clothing rail you can handle, right on the page.',
    );
