// One look at the store page the owner is on, after their tap on "Add from this page" or, on a page of search results
// (cfg.list), "Show these in Ambara" (StoreBrowserActivity.kt): the
// items on it, at most 50, as fields and nothing else. It starts from the links that are product links (cfg.product, the
// store's own pattern), stays inside the smallest card around each, gives up on a card with an address, a phone number,
// an email or a payment in it (cfg.hidden, lib/shot.dart; on a page of results those lines alone, where a card says "bank
// offer" or "free delivery to 380015"), and changes nothing: no click, scroll, request or storage.
// lib/account.dart checks every field again. Checked with made-up pages by test/store_reader_check.cjs.
(function (cfg) {
  'use strict';
  var never = new RegExp(cfg.never, 'i'), product = new RegExp(cfg.product, 'i'), hidden = new RegExp(cfg.hidden, 'i');
  // a page where one signs in is never read, whatever its address says
  if (never.test(location.pathname + location.search + location.hash)) return [];
  if (document.querySelector('input[type="password"], input[autocomplete="one-time-code"]')) return [];

  var SIZE = /\bsize\b\s*[:\-]?\s*([a-z0-9][a-z0-9.\/ -]{0,11}?)\s*(?:$|[|,•]|\bqty|\bquantity)/i;
  var COLOUR = /\bcolou?r\b\s*[:\-]?\s*([a-z][a-z \/-]{2,24})/i;
  var PRICE = /(?:₹|\brs\.?|\binr)\s?(\d[\d,]{1,9})/gi;
  var STATUS = /\b(delivered|arriving|out for delivery|shipped|in transit|on the way|dispatched|packed|confirmed|placed|cancelled|returned|refunded|exchanged)\b/i;
  var MONTH = '(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*';
  var DATE = new RegExp('\\b(?:\\d{1,2}(?:st|nd|rd|th)?\\s' + MONTH + "(?:,?\\s'?\\d{2,4})?|" + MONTH + '\\s\\d{1,2}(?:,?\\s\\d{4})?)\\b', 'i');
  var BUTTON = /^(?:move|add|remove|view|track(?! ?(?:pant|suit))|return|exchange|rate|write|help|cancel|buy|delete|see|show|more|details|select|sold|out of stock|only (?:\d|few)|get|download|invoice|order|size|qty|quantity|save|saved)\b/i;

  // what a card of search results says besides the piece: badges, ratings, offers, delivery
  var EXTRA = /^(?:[\d(+★•|&]|sponsored|ad$|best ?seller|best price|limited|free\b|get it|amazon|overall|new$|just in|trending|top rated|quick|wish|offer|deal|lowest|exclusive|express|deliver|prime|in stock|hurry|few|coupon|apply|with |or |up to|buy \d|size|m\.?r\.?p)/i;

  function linesOf(el) {
    return String(el.innerText || '').split('\n').map(function (s) { return s.replace(/\s+/g, ' ').trim(); })
      .filter(function (s) { return s && !(cfg.list && hidden.test(s)); });
  }
  function has(re, line) { re.lastIndex = 0; return re.test(line); }
  function isName(line) {
    return line.length <= (cfg.list ? 250 : 120) && /[a-z]{2}/i.test(line) && !BUTTON.test(line) && !(cfg.list && EXTRA.test(line)) &&
      !has(PRICE, line) && !has(SIZE, line) && !has(COLOUR, line) && !has(STATUS, line) && !has(DATE, line) && !/%|\boff$/i.test(line);
  }
  function idOf(a) {
    try {
      var u = new URL(a.href);
      var ours = u.protocol === 'https:' && cfg.hosts.some(function (h) { return u.hostname === h || u.hostname.endsWith('.' + h); });
      var m = ours && product.exec(u.pathname);
      return m ? m[1] : null;
    } catch (e) {
      return null;
    }
  }
  function links(el) { return Array.prototype.slice.call(el.querySelectorAll('a[href]')); }
  function pictureIn(el) {
    var urls = Array.prototype.map.call(el.querySelectorAll('img'), function (i) { return String(i.currentSrc || i.src || ''); });
    return urls.filter(function (s) { return /^https:\/\/\S+$/.test(s) && s.length <= 500; })[0] || null;
  }

  // the smallest part of the page around a link with a picture, a name, and a price, a size or a status; else with the
  // first two. Never one with another product in it, much text, or anything of the person's.
  function cardOf(a, id) {
    var plain = null;
    for (var el = a, up = 0; el && el !== document.body && up < 7; el = el.parentElement, up++) {
      var lines = linesOf(el);
      if (lines.join(' ').length > (cfg.list ? 900 : 500) || lines.some(function (l) { return hidden.test(l); })) break;
      if (links(el).some(function (x) { var other = idOf(x); return other && other !== id; })) break;
      if (!pictureIn(el) || !lines.some(isName)) continue;
      plain = plain || el;
      if (lines.some(function (l) { return has(PRICE, l) || has(SIZE, l) || has(STATUS, l); })) return el;
    }
    return plain;
  }

  var seen = {}, out = [];
  links(document).some(function (a) {
    var id = idOf(a), card = id && !seen[id] && cardOf(a, id);
    if (!card) return false;
    seen[id] = true;
    var item = { link: a.href.split(/[?#]/)[0].slice(0, 300), picture: pictureIn(card) }, words = [];
    linesOf(card).forEach(function (line) {
      var m;
      if (!item.size && (m = SIZE.exec(line))) item.size = m[1].trim();
      if (!item.colour && (m = COLOUR.exec(line))) item.colour = m[1].trim();
      if (!item.status && (m = STATUS.exec(line))) item.status = m[1].toLowerCase();
      if (!item.date && (m = DATE.exec(line))) item.date = m[0];
      if (!item.price && !/\b(?:save|saved|saving|coupon|cashback|extra|fee)\b/i.test(line)) {
        // the crossed-out price stands beside the one paid, and is dearer
        var prices = (line.replace(/\bm\.?r\.?p\.?\s*:?\s*(?:₹|rs\.?)?\s?[\d,]+/gi, ' ').match(PRICE) || [])
          .map(function (p) { return parseInt(p.replace(/[^\d]/g, ''), 10); }).filter(function (n) { return n > 0; });
        if (prices.length) item.price = Math.min.apply(null, prices);
      }
      if (isName(line)) words.push(line);
    });
    // among results a card may say no brand, and then something unforeseen: the piece's own line is the longer
    if (cfg.list && words.length > 1 && words[0].length > words[1].length) words = [words[0]];
    item.name = words.length > 1 ? words[1] : words[0]; // a card says the brand, then what it is
    if (words.length > 1 && words[0].length <= 40) item.brand = words[0];
    if (item.name) item.name = item.name.slice(0, 120);
    out.push(item);
    return out.length >= 50;
  });
  return out;
})
