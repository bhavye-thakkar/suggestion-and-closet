// The built-in closet, mirroring app/lib/catalog.dart. The owner's edits live in localStorage (see closet-app.tsx).
import type { RailGarment } from "@/components/ui/product-rail-gallery";

export const RAIL_CATEGORIES = [
  { id: "tees-shirts", label: "T-shirts & Shirts", icon: "M8 3 L4 5.5 L2.5 10 L6 11 L6 21 L18 21 L18 11 L21.5 10 L20 5.5 L16 3 Q12 6.5 8 3 Z" },
  { id: "bottom-wear", label: "Bottom wear", icon: "M6.5 3 L17.5 3 L19 21 L14 21 L12 10 L10 21 L5 21 Z M6.5 6.5 L17.5 6.5" },
  { id: "socks", label: "Socks", icon: "M8 3 L14 3 L14 12.5 L18.6 15.2 Q20.8 16.6 19.6 18.9 Q18.4 21.2 15.9 20.1 L10 17.4 Q8 16.4 8 14.2 Z M8 6.5 L14 6.5" },
  { id: "shoes", label: "Shoes", icon: "M2.5 18 L2.5 10.5 Q2.5 9 4 9 L7.5 9 Q8.5 11.6 11 12 L19 13.8 Q21.5 14.4 21.5 16.8 L21.5 18 Z M2.5 15.5 L21.5 15.5 M9.6 11.5 L10.8 10.2 M12.2 12.3 L13.4 11" },
  { id: "watches", label: "Watches", icon: "M12 7 C14.8 7 17 9.2 17 12 C17 14.8 14.8 17 12 17 C9.2 17 7 14.8 7 12 C7 9.2 9.2 7 12 7 Z M9.5 7.6 L10 3 L14 3 L14.5 7.6 M9.5 16.4 L10 21 L14 21 L14.5 16.4 M12 9.8 L12 12 L13.6 13" },
] as const;

// The section bar's icons, the same paths as app/lib/nav.dart.
export const SECTIONS = [
  { id: "today", label: "Today", icon: "M12 8 C14.2 8 16 9.8 16 12 C16 14.2 14.2 16 12 16 C9.8 16 8 14.2 8 12 C8 9.8 9.8 8 12 8 Z M12 2.5 L12 4.5 M12 19.5 L12 21.5 M2.5 12 L4.5 12 M19.5 12 L21.5 12 M5.3 5.3 L6.7 6.7 M17.3 17.3 L18.7 18.7 M5.3 18.7 L6.7 17.3 M17.3 6.7 L18.7 5.3" },
  { id: "wardrobe", label: "Wardrobe", icon: "M9.6 6.6 C9.6 5.2 10.7 4.2 12 4.2 C13.3 4.2 14.4 5.2 14.4 6.5 C14.4 7.6 13.7 8.2 12.9 8.8 C12.3 9.2 12 9.5 12 10.2 L12 11 L21 16.4 Q22 17.2 21.4 18.2 Q21.1 18.6 20.5 18.6 L3.5 18.6 Q2.9 18.6 2.6 18.2 Q2 17.2 3 16.4 L12 11" },
  { id: "stylist", label: "Stylist", icon: "M3.5 20.5 L13.4 10.6 M17 2.5 Q17.5 6 21 6.5 Q17.5 7 17 10.5 Q16.5 7 13 6.5 Q16.5 6 17 2.5 Z M7.5 3.5 Q7.8 5.6 9.9 5.9 Q7.8 6.2 7.5 8.3 Q7.2 6.2 5.1 5.9 Q7.2 5.6 7.5 3.5 Z M19.5 13.5 Q19.8 15.6 21.9 15.9 Q19.8 16.2 19.5 18.3 Q19.2 16.2 17.1 15.9 Q19.2 15.6 19.5 13.5 Z" },
] as const;
export const ADD_ICON = "M12 4.5 L12 19.5 M4.5 12 L19.5 12";

// Bundled copies of the 21st.dev demo photos: the CDN blocks them for CSS masks (CORS) off its own origin.
const img = (hash: string) => `/garments/${hash}.webp`;

const topItems: RailGarment[] = [
  { id: "bone-tee", name: "Heavyweight tee · Bone", description: "240 gsm organic cotton with a tonal DHxWHY embroidery on the chest.", details: ["240 gsm", "Regular fit", "Tonal embroidery"], image: img("1485bf44725b18fcdba71bfae54d67d648ab3bff4b24215a042c0cc4c895a2e6"), backImage: img("69937e656430ae33d950303e0d53051273e5b02189750ef1e7429ec4bbf95e20"), sideImage: img("838468c32f16b4acba62e4601276737411156052444712ff2534fefe994a7bed") },
  { id: "cc-graphic", name: "Graphic tee · CCgather", description: "Black tee with the CCgather wordmark printed front and back.", details: ["240 gsm", "Regular fit", "Screen print"], image: img("d769f183472d0fd98a7aff2a643593748cd36ef9da1497d9bf6f0d87d1025a9b"), backImage: img("fec6f7e96b198cc5b9aad333ca2c4c10968a746d87f6dc11d9c118607b509058"), sideImage: img("b3b6984ea94b8b8cd19fb15387e89dca457ac0f947115c2a54a33217e4fb4571") },
  { id: "oxford-sky", name: "Oxford shirt · Sky", description: "Pale sky oxford with a button-down collar and a tiny Maestiq embroidery.", details: ["Oxford cotton", "Button-down collar", "Chest pocket"], image: img("470a7723cef068f81e8a4c09d1ab3f8630c61b734c2168b10f3858e45efbf31f"), backImage: img("9be14e5dce879756775677e2d82dadc2ad9a1690b7df2f82de360cb3600d0ee5"), sideImage: img("5984d5ca60fd1aeee7e688ec33c2219a1c537fcde90d2accab813c13985f8632") },
  { id: "cardigan-olive", name: "Knit cardigan · Olive", description: "Chunky olive wool cardigan with wooden buttons and ribbed trims.", details: ["Lambswool", "Wooden buttons", "V-neck"], image: img("581b13c5ca241c653dc94d2c8048c92a60f022cfbaaf153261076d3a6655827e"), backImage: img("d9178d906d37268565cf10af3431aee543aacfc73610f7fa7b0fa4758c498cb3"), sideImage: img("dee1c529600e0460413f1a9b07a29bedb7ea7dc96181fce5d9d6501231e6e45d") },
  { id: "hoodie-heather", name: "Hoodie · Maestiq", description: "Heather fleece hoodie with the Maestiq wordmark across the chest.", details: ["400 gsm fleece", "Kangaroo pocket", "Chest print"], image: img("51750ba098dd622df46695bca781b3f0ec336a36b93b070e638cc04455def6d6"), backImage: img("e75c4ac8fb7f14caae756338a31f81f1437bb312b78e0d7d906e9f956e7968fa"), sideImage: img("a2eb2463d52146c341ede6bb9f6067e917a23eb29b7b1d1d4c40ac084a01c7ce") },
  { id: "sweat-lilac", name: "Crewneck sweatshirt · Lilac", description: "Muted lilac fleece crewneck with a raised DHxWHY puff print.", details: ["400 gsm fleece", "Ribbed trims", "Puff print"], image: img("8e38660e2add9637c27846d9b8d620f2abb228a5a153ccfd7b1c808b6845e1f8"), backImage: img("b9214a6e009ce4b3044595a51ea010c299135bab5b26775c43d7175c86e77898"), sideImage: img("591872e42b483c43c1cd08a3ac4d7d40c0b5fa2bc585a36096faded2e696e84e") },
  { id: "polo-forest", name: "Piqué polo · Forest", description: "Forest piqué polo with a bone CCgather embroidery on the chest.", details: ["Piqué knit", "Two-button placket", "Embroidered"], image: img("19fe43cb681195ae227e3164088d86a07a1b6e33cc54c6e35637374736a16894"), backImage: img("e095182b1a7f04e600c5662aa871b4c055c294b152586817d84e312c22f744cf"), sideImage: img("005a8e10be234bc40917f3153208b8196ba1610c53c987e39942da1f4a7cd808") },
  { id: "henley-brick", name: "Henley · Brick", description: "Dusty brick henley with a three-button placket, worn in from day one.", details: ["Slub cotton", "Three buttons", "Long sleeve"], image: img("84aa4b0e21ed11fcbc083647a607b94ee3a6c21cb66c114cfb1dad0792c15499"), backImage: img("01c299df56a29afca8dad4a64858bd506667338bfbd0435118e6c3698c7881b3"), sideImage: img("9ca38eeb156aae7d199d3c1ffb7947e395f77d1f094eea006c1b5fbb22352b4e") },
  { id: "breton", name: "Breton long sleeve", description: "Classic ink-and-bone Breton stripe with a boat neck.", details: ["220 gsm", "Boat neck", "Long sleeve"], image: img("096002a95aba7de9c197de4cb5c78cbbe17c1677b19c547cc20c6dbef47a899c"), backImage: img("74408a7dbb4f4fc6761ebb8d6ed93187248cddf75e1c2e70d38d04dfdd328776"), sideImage: img("eda3afca537071a80d7d82b3f0d1055b56f1f3263c20772224bae6660bf4072c") },
  { id: "oversized-ochre", name: "Oversized tee · CCgather", description: "Boxy ochre tee with a small chest mark and a large CCgather back print.", details: ["Oversized", "Dropped shoulder", "Back print"], image: img("7208c811f54e123dd7b1a5c1c3926f43ca832f6c4c20c45de10671ffd544409d"), backImage: img("d356989b7bc741c5cfc934cac34983dfb24d5d6a6b6e7b8b7f6b27cd3eceae69"), sideImage: img("bf94beeafb21f9cb21aa45057a67dc8a2e23ba95c7ac0f79dd27ba3ce4a1230c") },
];

const art = (id: string, view: string, hang = false) => `/art/${id}-${hang ? "hang-" : ""}${view}.webp`;
const drawn = (id: string, name: string, description: string, details: string[], hang = false): RailGarment => ({
  id, name, description, details,
  image: art(id, "front", hang), backImage: art(id, "back", hang), sideImage: art(id, "side", hang),
});

const bottomItems = [
  drawn("jeans-indigo", "Slim jeans · Indigo", "Dark rinse denim with copper rivets and a slim, tapered leg.", ["13.5 oz denim", "Slim taper", "Button fly"]),
  drawn("jeans-light", "Straight jeans · Light wash", "Sun-faded light wash with soft fades on the thighs and knees.", ["12 oz denim", "Straight leg", "Zip fly"]),
  drawn("jeans-black", "Relaxed jeans · Washed black", "Roomy washed-black denim that fades to charcoal with wear.", ["13 oz denim", "Relaxed fit", "Grey stitching"]),
  drawn("chinos-khaki", "Chinos · Khaki", "Pressed cotton twill chinos with slanted pockets and a sharp crease.", ["Cotton twill", "Tapered", "Pressed crease"]),
  drawn("shorts-olive", "Cargo shorts · Olive", "Ripstop cargo shorts with flapped side pockets, cut above the knee.", ["Ripstop", '9" inseam', "Cargo pockets"]),
];

const sockItems = [
  drawn("socks-white", "Crew socks · White", "Everyday cotton crew socks with a cushioned foot.", ["Combed cotton", "Crew height", "Cushioned sole"]),
  drawn("socks-charcoal", "Ribbed socks · Charcoal", "Fine-ribbed charcoal socks that sit neatly under trousers.", ["Mercerised cotton", "Mid-calf", "Fine rib"]),
  drawn("socks-stripe", "Striped socks · Navy & red", "Navy socks with red and white bands for a bit of colour.", ["Cotton blend", "Crew height", "Striped"]),
  drawn("socks-oat", "Hiking socks · Oatmeal", "Thick merino-blend hiking socks in an oatmeal marl.", ["Merino blend", "Boot height", "Reinforced heel"]),
];

const shoeItems = [
  drawn("shoe-white-sneaker", "Leather sneakers · White", "Clean white leather low-tops on a stitched cupsole.", ["Full-grain leather", "Cupsole", "Flat laces"], true),
  drawn("shoe-runner", "Running shoes · Black & volt", "Light knit runners on a thick, springy foam midsole.", ["Knit upper", "Foam midsole", "8 mm drop"], true),
  drawn("shoe-chelsea", "Chelsea boots · Tan suede", "Tan suede Chelsea boots with elastic sides and a stacked heel.", ["Suede", "Elastic sides", "Stacked heel"], true),
  drawn("shoe-loafer", "Penny loafers · Brown", "Polished brown leather loafers with a classic penny strap.", ["Calf leather", "Leather sole", "Penny strap"], true),
];

const watchItems = [
  drawn("watch-diver", "Diver · Black", "Steel dive watch with a rotating bezel and a solid bracelet.", ["40 mm", "200 m water resistant", "Automatic"], true),
  drawn("watch-dress", "Dress watch · Cream", "Slim cream-dial dress watch on brown leather.", ["38 mm", "Sapphire crystal", "Leather strap"], true),
  drawn("watch-field", "Field watch · Olive", "Legible black-dial field watch on an olive canvas strap.", ["38 mm", "24-hour track", "Canvas strap"], true),
  drawn("watch-smart", "Smartwatch · Midnight", "Square smartwatch with activity rings on a midnight sport band.", ["45 mm", "Heart rate", "Sport band"], true),
  drawn("watch-chrono", "Chronograph · Blue", "Navy sunburst chronograph with three sub-dials and a steel bracelet.", ["41 mm", "Chronograph", "Steel bracelet"], true),
];

export type Closet = Record<string, RailGarment[]>;

/** Where a piece is: in the closet, worn and waiting (on the chair), in the wash, away, or bought and on its way.
 *  (app/lib/garment.dart) */
export const STATUSES = ["available", "worn", "washing", "unavailable", "arriving"] as const;
export const STATUS_LABELS: Record<string, string> = { available: "Available", worn: "Worn", washing: "Washing", unavailable: "Away", arriving: "On its way" };
/** Where `g` is; a word this version doesn't know reads as available. */
export const statusOf = (g: { status?: string }) => STATUSES.find((s) => s === g.status) ?? "available";

/** `v` as a product page's address a piece may keep: https, with a host and nothing before it, 300 letters at most. */
export function httpsLink(v: unknown): string | null {
  if (typeof v !== "string" || v.length > 300 || /[\s"<>\\]/.test(v)) return null;
  try {
    const u = new URL(v);
    return u.protocol === "https:" && u.hostname.includes(".") && !u.username && !u.password ? v : null;
  } catch {
    return null;
  }
}

/** Occasions offered as tags; the owner can add their own. */
export const OCCASIONS = ["Office", "Weekend", "Date night", "Party", "Special occasion", "Day", "Night"];

export const startingCloset = (): Closet => ({
  "tees-shirts": [...topItems],
  "bottom-wear": [...bottomItems],
  socks: [...sockItems],
  shoes: [...shoeItems],
  watches: [...watchItems],
});

/** What a new closet starts with: every type, nothing in it (the owner, 3 Dec 2026). */
export const emptyCloset = (): Closet => Object.fromEntries(RAIL_CATEGORIES.map((c) => [c.id, []]));

/** The kinds of piece each category offers; the first is the one assumed. (app/lib/add_flow.dart kTypes) */
export const TYPES: Record<string, string[]> = {
  "tees-shirts": ["Shirt", "T-shirt", "Polo", "Henley", "Sweater", "Sweatshirt", "Hoodie", "Jacket", "Kurta", "Top"],
  "bottom-wear": ["Jeans", "Chinos", "Trousers", "Shorts", "Joggers", "Cargo pants", "Skirt", "Pyjama"],
  socks: ["Crew socks", "Ankle socks", "Wool socks"],
  shoes: ["Sneakers", "Running shoes", "Boots", "Loafers", "Formal shoes", "Sandals", "Juttis"],
  watches: ["Analog watch", "Smartwatch", "Diver", "Dress watch", "Chronograph"],
};

/** A cut-out hangs on a wooden hanger when it is a top (by its type, else by the rail it hangs on); anything else from a clip bar. */
export const onHanger = (g: { type?: string }, onTopsRail = false) => (g.type ? TYPES["tees-shirts"]!.includes(g.type) : onTopsRail);
