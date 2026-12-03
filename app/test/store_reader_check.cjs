// node test/store_reader_check.cjs: the one script that runs in a store's page (android/.../assets/store_reader.js), on
// made-up pages built from small fake elements. Nobody has seen Myntra's signed-in pages, so the shapes are guesses.
const assert = require('node:assert'), fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');

const read = (f) => fs.readFileSync(path.join(__dirname, '..', f), 'utf8');
const script = read('android/app/src/main/assets/store_reader.js').trim();

// the same words the app sends, taken out of the Dart so they can't drift apart: the raw strings of a const, joined
function dart(file, name) {
  const s = read(file), at = s.indexOf(name), end = s.indexOf(';\n', at), places = file.endsWith('shot.dart') && name !== 'const _places' ? dart(file, 'const _places') : '';
  return [...s.slice(at + name.length, end).matchAll(/^(?!\s*\/\/).*?(r?)'((?:[^'\\]|\\.)*)'/gm)]
    .map((m) => (m[1] ? m[2] : m[2].replace(/\\\\/g, '\\').replace('$_places', places))).join('');
}
const cfg = {
  hosts: ['myntra.com'],
  product: /product: r'(.*)',/.exec(read('lib/account.dart'))[1],
  never: dart('lib/account.dart', 'const kNeverRead'),
  hidden: dart('lib/shot.dart', 'const kPrivate'),
};
assert.ok(cfg.hidden.includes('nagar') && cfg.hidden.includes('landmark') && cfg.hidden.includes('(?<!'), cfg.hidden);

// ---- a page of fake elements ----------------------------------------------------------------------
class El {
  constructor(tag, props = {}, kids = []) {
    Object.assign(this, { tag, kids, parentElement: null }, props);
    for (const k of kids) k.parentElement = this;
  }
  get innerText() { return [this.text, ...this.kids.map((k) => k.innerText)].filter(Boolean).join('\n'); }
  all() { return this.kids.flatMap((k) => [k, ...k.all()]); }
  querySelectorAll(q) {
    assert.ok(['a[href]', 'img'].includes(q), q);
    return this.all().filter((e) => (q === 'img' ? e.tag === 'img' : e.tag === 'a' && e.href));
  }
}
const t = (text) => new El('p', { text });
const img = (src) => new El('img', { src });
const a = (href, ...kids) => new El('a', { href }, kids);
const div = (...kids) => new El('div', {}, kids);

function run(url, body, { signIn = false, ...more } = {}) {
  const u = new URL(url), root = new El('html', {}, [body]);
  const document = { body, querySelector: (q) => { assert.match(q, /password/); return signIn ? {} : null; }, querySelectorAll: (q) => root.querySelectorAll(q) };
  // nothing else of a browser is there: a script that clicked, fetched or stored anything would throw
  const out = vm.runInNewContext(`(${script})(${JSON.stringify({ ...cfg, ...more })})`, { document, location: { pathname: u.pathname, search: u.search, hash: u.hash }, URL });
  return JSON.parse(JSON.stringify(out));
}

const P = 'https://www.myntra.com/shirts/lane/lane-men-blue-shirt/12345678/buy', Q = 'https://www.myntra.com/jeans/lane/lane-men-jeans/22345678/buy';
const pic = 'https://assets.myntassets.com/a.jpg';

// an orders page: status over the item, details beside its picture, the address and the payment further out
const orders = 'https://www.myntra.com/my/orders';
let got = run(orders, div(
  t('Asha Verma'), t('9876543210'),
  div(
    div(div(t('Delivered'), t('On Thu, 12 Nov')), a(`${P}?src=order`, img(pic), div(t('Highstreet Lane'), t('Men Blue Slim Fit Shirt'), t('Size: 40 | Qty: 1'), t('₹1,099')))),
    div(a(Q, img(pic)), div(t('Lane Denim'), t('Men Straight Fit Jeans'), t('Size: 32'), t('MRP ₹2,999 Rs. 1,499 (50% OFF)'), t('Arriving by 5 Dec')), t('Track'), t('Exchange')),
    div(t('Deliver to: Asha, 12 Rose Villa, Satellite Road'), t('Paid via UPI')),
  ),
));
assert.deepStrictEqual(got, [
  { link: P, picture: pic, size: '40', price: 1099, name: 'Men Blue Slim Fit Shirt', brand: 'Highstreet Lane' },
  { link: Q, picture: pic, size: '32', price: 1499, status: 'arriving', date: '5 Dec', name: 'Men Straight Fit Jeans', brand: 'Lane Denim' },
]);
assert.ok(!/Asha|98765|Rose|UPI/.test(JSON.stringify(got)));

// the only item on a page that also holds the address: the card never grows over it
got = run(orders, div(a(P, img(pic), t('Men Blue Shirt')), t('Deliver to Asha Verma'), t('12 Rose Villa, Satellite Road'), t('₹1,099')));
assert.deepStrictEqual(got, [{ link: P, picture: pic, name: 'Men Blue Shirt' }]);
// and a link with nothing of its own beside the address gives nothing
assert.deepStrictEqual(run(orders, div(a(P), t('Asha Verma'), t('Flat 12, Lake View'), img(pic))), []);

// a wishlist: buttons and crossed-out prices around the item
got = run('https://www.myntra.com/wishlist', div(...[P, Q].map((p) => div(a(p, img(pic)), t('Lane Solid Shirt'), t('Rs.799 Rs.1999 (60% OFF)'), t('MOVE TO BAG'), t('Save ₹200 more')))));
assert.deepStrictEqual(got.map((i) => [i.name, i.price, i.brand]), [['Lane Solid Shirt', 799, undefined], ['Lane Solid Shirt', 799, undefined]]);

// an order's own page number is not a product's; nor another site's link, nor http
assert.deepStrictEqual(run(orders, div(...['https://www.myntra.com/my/orders/123456789', 'https://www.myntra.com/order/123456789', 'https://evil.example/x/12345678/buy',
  'https://myntra.com.evil.example/12345678', P.replace('https', 'http'), 'javascript:alert(1)'].map((h) => div(a(h, img(pic), t('Men Shirt'), t('₹99')))))), []);

// never on a page for signing in, whatever its address; nor on the account's security, address and payment pages
const card = () => div(a(P, img(pic), t('Men Shirt'), t('₹99')));
assert.strictEqual(run(orders, card()).length, 1);
assert.deepStrictEqual(run(orders, card(), { signIn: true }), []);
for (const u of ['/login?referer=/my/orders', '/otplogin', '/my/address', '/checkout/cart', '/my/payments', '/forgot-password', '/my/profile/edit', '/register', '/my/personal-data-consent'])
  assert.deepStrictEqual(run(`https://www.myntra.com${u}`, card()), [], u);

// a page of search results (Show these in Ambara): badges, ratings, offers and delivery are not the name, and a line with a
// bank or a pin code goes alone, not the card with it
const ajio = { list: true, hosts: ['ajio.com'], product: /store: 'ajio'.*product: r'(.*)'\),/.exec(read('lib/account.dart'))[1] };
const A = 'https://www.ajio.com/lane-men-crew-neck-t-shirt/p/443068886_navy', B = 'https://www.ajio.com/lane-men-polo/p/443068887_red';
const found = div(t('Deliver to Asha Verma 380015'), ...[A, B].map((h, i) => div(a(`${h}?x=1`, img('https://assets.ajio.com/a.jpg')),
  t('Sponsored'), t('Best Seller'), t(i ? 'Lane' : 'U.S. Polo Assn.'), t(i ? 'Men Polo T-shirt' : 'Men Navy Regular Fit Crew-Neck T-shirt'), t('4.1'), t('4.1 out of 5 stars'), t('(1,234)'),
  t('200+ bought in past month'), t('₹499'), t('₹999 (50% off)'), t('10% off with HDFC bank cards'), t('FREE delivery Fri, 5 Dec'), t('Delivery to 380015'))));
got = run('https://www.ajio.com/search/?text=navy%20t-shirt', found, ajio);
assert.deepStrictEqual(got.map((i) => [i.link, i.brand, i.name, i.price]), [[A, 'U.S. Polo Assn.', 'Men Navy Regular Fit Crew-Neck T-shirt', 499], [B, 'Lane', 'Men Polo T-shirt', 499]]);
assert.ok(!/Asha|380015|HDFC/.test(JSON.stringify(got)));
assert.deepStrictEqual(run('https://www.ajio.com/my-account/address-book', found, ajio), []);
got = run('https://www.ajio.com/search/?text=x', div(a(A, img('https://assets.ajio.com/a.jpg'), t('Men Navy Regular Fit Crew-Neck T-shirt'), t('Wardrobe pick'), t('₹499'))), ajio);
assert.deepStrictEqual([got[0].name, got[0].brand], ['Men Navy Regular Fit Crew-Neck T-shirt', undefined]);

// fifty at most
const many = Array.from({ length: 80 }, (_, i) => div(a(`https://www.myntra.com/shirts/x/y/${10000000 + i}/buy`, img(pic), t('Men Shirt'), t('₹99'))));
assert.strictEqual(run(orders, div(...many)).length, 50);
console.log('store_reader.js: all made-up pages as expected');
