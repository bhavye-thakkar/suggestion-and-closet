"use client";

import * as React from "react";
import { createPortal } from "react-dom";
import { ArrowUpRight, Check, ChevronLeft, ChevronRight, ImageIcon, Layers, Pencil, Rotate3d } from "lucide-react";
import { usePage } from "@/components/closet/back.ts";
import { STATUSES, STATUS_LABELS, httpsLink, onHanger, statusOf } from "@/components/closet/catalog";
import { BackArrow } from "@/components/closet/common";
import { COLOURS } from "@/components/closet/cutout.ts";
import { paintSpin, spinPictures, spinShown, useSpinBody } from "@/components/closet/spin-view";

export type GarmentKind = "tee" | "knit" | "hoodie" | "shirt" | "jacket" | "coat";

export interface RailGarment {
  id: string;
  /** Accessible name, caption and detail title. */
  name: string;
  description?: string;
  /** Built-in illustration, used when no image is supplied. */
  kind?: GarmentKind;
  /** Fabric colour of the illustration (any CSS colour). */
  color?: string;
  /** Trim colour for ribs, cords and buttons. */
  trim?: string;
  /** Front photo. Best as a transparent cut-out on a 200 × 310 portrait canvas. Front, back and side photos of one piece must share the same canvas and scale, or the piece changes size as it turns. */
  image?: string;
  /** Back photo; the front photo is reused when omitted. */
  backImage?: string;
  /** Side-on photo shown while the piece rests on the rail; omit to show the front photo turned away. */
  sideImage?: string;
  /** Short facts listed in the detail view. */
  details?: string[];
  /** "Shirt", "Jeans"… (TYPES in add-flow.tsx). */
  type?: string;
  /** A name from cutout.ts's COLOURS ("Navy"); not the drawing's CSS `color`. */
  colour?: string;
  /** Solid, Striped, Checked or Printed. */
  pattern?: string;
  /** Fitted, Regular, Relaxed or Oversized. */
  fit?: string;
  /** Occasions (OCCASIONS and the owner's own). */
  tags?: string[];
  /** One of STATUSES; absent = available. */
  status?: string;
  /** The owner's photo with its background taken away. */
  cutout?: boolean;
  /** The photo a cut-out was made from, so it can be cut again. */
  original?: string;
  /** The store's page for it (httpsLink): "View on store", and asking before the same thing is added twice. */
  link?: string;
}

/** What a piece's page can do besides turning and removing it. `edit` resolves "moved" when the piece now hangs on another rail (its page closes). */
export type PieceActions = {
  setStatus: (piece: RailGarment, status: string) => void;
  edit: (piece: RailGarment) => Promise<"moved" | void>;
  style: (piece: RailGarment) => void;
  /** "Find something like this" (like-flow.tsx); absent while Shopping is off. */
  like?: (piece: RailGarment) => void;
};

export interface ClothingRailHeroLabels {
  front: string;
  back: string;
  close: string;
  show: string;
  /** Detail-view arrows. */
  prev?: string;
  next?: string;
  /** The 360° button. */
  spin?: string;
}

export interface ClothingRailHeroProps extends React.ComponentProps<"section"> {
  items: RailGarment[];
  /** Rendered above the heading, on the section's own background. */
  top?: React.ReactNode;
  /** The id of a piece to turn to the front (one just added). */
  show?: string | null;
  eyebrow?: string;
  heading?: string;
  /** Shown under the rail while nothing is turned to the front. */
  caption?: string;
  /** Call to action rendered under the caption. */
  action?: React.ReactNode;
  /** Turns the pieces to the front one by one until the visitor interacts. */
  autoplay?: boolean;
  /** Brush the hangers in only the first time a rail with this key is shown (app twin: Shell._brushed). */
  brushKey?: string;
  /** Milliseconds each piece faces the front during autoplay. */
  interval?: number;
  /** Drawn hanger. Use "none" when your photos already include a hanger with its hook at the top. */
  hanger?: "wood" | "matte" | "none";
  labels?: ClothingRailHeroLabels;
  onOpenChange?: (index: number | null) => void;
  /** When given, the detail view shows a Remove button; it closes the detail and calls this with the piece's index. */
  onRemove?: (index: number) => void;
  /** When given, a hanger can be dragged past its neighbours (on phones: long-press first). Called each time it passes one, so reorder `items` right away. */
  onMove?: (from: number, to: number) => void;
  /** What a lifted piece's page can do besides turning and removing it. */
  actions?: PieceActions;
  /** The rail holds tops: an owner's cut-out with no type hangs on a wooden hanger, not from clips. */
  tops?: boolean;
}

const VB_W = 200;
const VB_H = 310;
const ASPECT = VB_W / VB_H;
const HOOK_TOP = 4;
const RAIL_R = 4.6;
const REST = -70;
const PERSPECTIVE = 1100;
const GAP = 0.035;
const MAX_H = 400;
const MIN_WIDE_H = 200;
const CAROUSEL_H = 340;
const DEFAULT_LABELS: ClothingRailHeroLabels = { front: "Front", back: "Back", close: "Close", show: "Show", prev: "Previous piece", next: "Next piece", spin: "See it all round, 360°" };

type Tone = { d: string; t: number };
type Art = {
  body: string;
  sleeves: string[];
  under?: string;
  hood?: string;
  ribs: string[];
  panels: Tone[];
  seams: string[];
  stitches: string[];
  folds: string[];
  cords?: string[];
  buttons?: number[][];
};

const CREW = "M80,34 C88,45 112,45 120,34";

const ART = {
  tee: {
    front: {
      body: `${CREW} C132,36 146,40 156,45 C160,48 163,52 164,57 C158,72 152,88 152,102 L153,236 C128,241 72,241 47,236 L48,102 C48,88 42,72 36,57 C37,52 40,48 44,45 C54,40 68,36 80,34 Z`,
      sleeves: ["M44,45 C38,47 33,50 31,55 C24,64 17,76 13,92 C18,100 24,106 30,110 C35,106 42,102 48,102 C47,84 45,62 44,45 Z", "M156,45 C162,47 167,50 169,55 C176,64 183,76 187,92 C182,100 176,106 170,110 C165,106 158,102 152,102 C153,84 155,62 156,45 Z"],
      under: "M80,34 C90,30 110,30 120,34 C112,45 88,45 80,34 Z",
      ribs: ["M80,34 C88,45 112,45 120,34 L124,36 C114,50 86,50 76,36 Z"],
      panels: [],
      seams: ["M80,34 C68,36 54,40 44,45", "M120,34 C132,36 146,40 156,45", "M48,102 C47,84 45,62 44,45", "M152,102 C153,84 155,62 156,45"],
      stitches: ["M14,93 C19,101 25,106 30,109", "M186,93 C181,101 175,106 170,109", "M50,229 C74,233 126,233 150,229"],
      folds: ["M40,56 C58,76 76,94 90,120", "M160,56 C142,76 124,94 110,120", "M70,126 C66,164 72,204 66,234", "M131,128 C135,164 129,204 134,234", "M100,112 C98,160 103,204 100,236", "M31,62 C27,74 23,84 21,96", "M169,62 C173,74 177,84 179,96", "M78,50 C88,58 112,58 122,50"],
    },
    back: {
      body: "M80,34 C90,31 110,31 120,34 C132,36 146,40 156,45 C160,48 163,52 164,57 C158,72 152,88 152,102 L153,236 C128,241 72,241 47,236 L48,102 C48,88 42,72 36,57 C37,52 40,48 44,45 C54,40 68,36 80,34 Z",
      sleeves: ["M44,45 C38,47 33,50 31,55 C24,64 17,76 13,92 C18,100 24,106 30,110 C35,106 42,102 48,102 C47,84 45,62 44,45 Z", "M156,45 C162,47 167,50 169,55 C176,64 183,76 187,92 C182,100 176,106 170,110 C165,106 158,102 152,102 C153,84 155,62 156,45 Z"],
      ribs: ["M80,34 C90,31 110,31 120,34 L121,38 C110,35 90,35 79,38 Z"],
      panels: [],
      seams: ["M80,34 C68,36 54,40 44,45", "M120,34 C132,36 146,40 156,45"],
      stitches: ["M14,93 C19,101 25,106 30,109", "M186,93 C181,101 175,106 170,109", "M50,229 C74,233 126,233 150,229"],
      folds: ["M40,56 C60,74 80,88 96,104", "M160,56 C140,74 120,88 104,104", "M72,120 C68,164 74,204 68,234", "M128,122 C132,164 126,204 132,234", "M100,60 C98,150 102,200 100,236", "M31,62 C27,74 23,84 21,96", "M169,62 C173,74 177,84 179,96"],
    },
  },
  knit: {
    front: {
      body: "M80,34 C88,46 112,46 120,34 L158,46 C162,52 163,60 163,70 L163,226 C140,231 60,231 37,226 L37,70 C37,60 38,52 42,46 Z",
      sleeves: ["M42,46 C32,52 27,62 26,76 L20,216 C26,221 36,222 44,219 L47,98 C46,80 45,62 42,46 Z", "M158,46 C168,52 173,62 174,76 L180,216 C174,221 164,222 156,219 L153,98 C154,80 155,62 158,46 Z"],
      under: "M80,34 C90,30 110,30 120,34 C112,46 88,46 80,34 Z",
      ribs: ["M37,211 L163,211 L163,226 C140,231 60,231 37,226 Z", "M21,203 L45,206 L44,219 C36,222 26,221 20,216 Z", "M179,203 L155,206 L156,219 C164,222 174,221 180,216 Z", "M80,34 C88,46 112,46 120,34 L125,37 C115,53 85,53 75,37 Z"],
      panels: [],
      seams: ["M47,98 C46,80 45,62 42,46", "M153,98 C154,80 155,62 158,46"],
      stitches: [],
      folds: ["M66,60 C62,110 70,160 64,210", "M134,62 C138,112 130,162 136,210", "M100,56 C98,110 102,160 100,210", "M33,80 C31,130 33,170 30,204", "M167,80 C169,130 167,170 170,204"],
    },
    back: {
      body: "M80,34 C90,31 110,31 120,34 L158,46 C162,52 163,60 163,70 L163,226 C140,231 60,231 37,226 L37,70 C37,60 38,52 42,46 Z",
      sleeves: ["M42,46 C32,52 27,62 26,76 L20,216 C26,221 36,222 44,219 L47,98 C46,80 45,62 42,46 Z", "M158,46 C168,52 173,62 174,76 L180,216 C174,221 164,222 156,219 L153,98 C154,80 155,62 158,46 Z"],
      ribs: ["M37,211 L163,211 L163,226 C140,231 60,231 37,226 Z", "M21,203 L45,206 L44,219 C36,222 26,221 20,216 Z", "M179,203 L155,206 L156,219 C164,222 174,221 180,216 Z", "M80,34 C90,31 110,31 120,34 L122,39 C110,35 90,35 78,39 Z"],
      panels: [],
      seams: ["M47,98 C46,80 45,62 42,46", "M153,98 C154,80 155,62 158,46"],
      stitches: [],
      folds: ["M68,60 C64,110 70,160 66,210", "M132,62 C136,112 130,162 134,210", "M100,50 C99,110 101,160 100,210"],
    },
  },
  hoodie: {
    front: {
      body: "M80,36 C88,47 112,47 120,36 L160,48 C164,54 165,62 165,72 L165,228 C141,233 59,233 35,228 L35,72 C35,62 36,54 40,48 Z",
      sleeves: ["M40,48 C30,54 25,64 24,80 L18,218 C24,223 35,224 43,221 L46,100 C45,82 43,64 40,48 Z", "M160,48 C170,54 175,64 176,80 L182,218 C176,223 165,224 157,221 L154,100 C155,82 157,64 160,48 Z"],
      hood: "M72,42 C64,28 68,12 86,8 L114,8 C132,12 136,28 128,42 C116,30 84,30 72,42 Z",
      under: "M78,38 C88,31 112,31 122,38 C112,48 88,48 78,38 Z",
      ribs: ["M35,213 L165,213 L165,228 C141,233 59,233 35,228 Z", "M19,205 L45,208 L43,221 C35,224 24,223 18,218 Z", "M181,205 L155,208 L157,221 C165,224 176,223 182,218 Z"],
      panels: [{ d: "M62,148 L138,148 L150,196 L50,196 Z", t: 0.035 }, { d: "M80,36 C76,46 80,56 92,60 L96,55 C88,52 84,45 85,38 Z", t: -0.12 }, { d: "M120,36 C124,46 120,56 108,60 L104,55 C112,52 116,45 115,38 Z", t: -0.12 }],
      seams: ["M62,148 L52,186", "M138,148 L148,186", "M46,100 C45,82 43,64 40,48", "M154,100 C155,82 157,64 160,48"],
      stitches: ["M64,151 L136,151", "M51,193 L149,193"],
      folds: ["M68,64 C64,110 70,140 66,148", "M132,66 C136,110 130,140 134,148", "M100,62 C98,100 102,130 100,148", "M31,84 C29,130 31,170 28,206", "M169,84 C171,130 169,170 172,206", "M76,198 C74,204 76,208 74,212", "M124,198 C126,204 124,208 126,212"],
      cords: ["M92,50 C91,72 89,88 90,104", "M108,50 C109,72 111,88 110,104"],
    },
    back: {
      body: "M80,36 C90,32 110,32 120,36 L160,48 C164,54 165,62 165,72 L165,228 C141,233 59,233 35,228 L35,72 C35,62 36,54 40,48 Z",
      sleeves: ["M40,48 C30,54 25,64 24,80 L18,218 C24,223 35,224 43,221 L46,100 C45,82 43,64 40,48 Z", "M160,48 C170,54 175,64 176,80 L182,218 C176,223 165,224 157,221 L154,100 C155,82 157,64 160,48 Z"],
      ribs: ["M35,213 L165,213 L165,228 C141,233 59,233 35,228 Z", "M19,205 L45,208 L43,221 C35,224 24,223 18,218 Z", "M181,205 L155,208 L157,221 C165,224 176,223 182,218 Z"],
      panels: [{ d: "M76,36 C66,50 64,82 80,110 C88,120 112,120 120,110 C136,82 134,50 124,36 C112,30 88,30 76,36 Z", t: -0.06 }],
      seams: ["M100,32 L100,118", "M46,100 C45,82 43,64 40,48", "M154,100 C155,82 157,64 160,48"],
      stitches: ["M80,108 C90,116 110,116 120,108"],
      folds: ["M70,120 C66,160 72,190 68,212", "M130,120 C134,160 128,190 132,212", "M31,84 C29,130 31,170 28,206", "M169,84 C171,130 169,170 172,206"],
    },
  },
  shirt: {
    front: {
      body: "M80,34 C88,40 112,40 120,34 L160,47 C164,53 165,60 165,70 L163,232 C150,244 124,242 100,238 C76,242 50,244 37,232 L35,70 C35,60 36,53 40,47 Z",
      sleeves: ["M40,47 C30,53 26,63 25,78 L21,204 L45,206 L47,98 C46,80 44,63 40,47 Z", "M160,47 C170,53 174,63 175,78 L179,204 L155,206 L153,98 C154,80 156,63 160,47 Z"],
      under: "M80,34 C90,29 110,29 120,34 L120,39 C110,34 90,34 80,39 Z",
      ribs: [],
      panels: [{ d: "M21,204 L45,206 L45,218 C37,220 28,220 21,217 Z", t: -0.05 }, { d: "M179,204 L155,206 L155,218 C163,220 172,220 179,217 Z", t: -0.05 }, { d: "M96,46 L104,46 L104,238 L96,238 Z", t: -0.03 }, { d: "M55,84 L87,84 L87,118 L71,124 L55,118 Z", t: 0.02 }, { d: "M113,84 L145,84 L145,118 L129,124 L113,118 Z", t: 0.02 }, { d: "M54,81 L88,81 L88,92 L71,96 L54,92 Z", t: -0.06 }, { d: "M112,81 L146,81 L146,92 L129,96 L112,92 Z", t: -0.06 }, { d: "M100,48 L80,34 C78,42 74,52 69,62 L90,64 Z", t: 0.04 }, { d: "M100,48 L120,34 C122,42 126,52 131,62 L110,64 Z", t: 0.04 }],
      seams: ["M96,64 L96,238", "M104,64 L104,238", "M47,98 C46,80 44,63 40,47", "M153,98 C154,80 156,63 160,47"],
      stitches: ["M57,116 L71,121 L85,116", "M115,116 L129,121 L143,116", "M39,230 C54,239 76,238 100,234 C124,238 146,239 161,230"],
      folds: ["M66,128 C62,170 68,200 62,234", "M134,128 C138,170 132,200 138,234", "M31,90 C29,130 31,170 28,200", "M169,90 C171,130 169,170 172,200"],
      buttons: [[100, 72], [100, 102], [100, 132], [100, 162], [100, 192], [100, 222], [71, 92], [129, 92]],
    },
    back: {
      body: "M80,34 C90,30 110,30 120,34 L160,47 C164,53 165,60 165,70 L163,232 C150,244 124,242 100,238 C76,242 50,244 37,232 L35,70 C35,60 36,53 40,47 Z",
      sleeves: ["M40,47 C30,53 26,63 25,78 L21,204 L45,206 L47,98 C46,80 44,63 40,47 Z", "M160,47 C170,53 174,63 175,78 L179,204 L155,206 L153,98 C154,80 156,63 160,47 Z"],
      ribs: [],
      panels: [{ d: "M21,204 L45,206 L45,218 C37,220 28,220 21,217 Z", t: -0.05 }, { d: "M179,204 L155,206 L155,218 C163,220 172,220 179,217 Z", t: -0.05 }, { d: "M80,34 C90,30 110,30 120,34 L122,41 C110,36 90,36 78,41 Z", t: 0.03 }, { d: "M40,47 L80,34 C90,30 110,30 120,34 L160,47 C162,56 163,62 164,68 C130,74 70,74 36,68 C37,62 38,56 40,47 Z", t: 0.025 }],
      seams: ["M36,68 C70,74 130,74 164,68", "M97,72 L97,238", "M103,72 L103,238"],
      stitches: ["M39,230 C54,239 76,238 100,234 C124,238 146,239 161,230"],
      folds: ["M70,90 C66,150 72,200 66,234", "M130,90 C134,150 128,200 134,234", "M31,90 C29,130 31,170 28,200", "M169,90 C171,130 169,170 172,200"],
    },
  },
  jacket: {
    front: {
      body: "M80,34 C88,40 112,40 120,34 L162,48 C166,54 167,61 167,72 L166,230 L34,230 L33,72 C33,61 34,54 38,48 Z",
      sleeves: ["M38,48 C28,54 24,64 23,80 L19,218 C26,222 37,222 44,219 L46,100 C45,82 42,64 38,48 Z", "M162,48 C172,54 176,64 177,80 L181,218 C174,222 163,222 156,219 L154,100 C155,82 158,64 162,48 Z"],
      under: "M80,34 C90,30 110,30 120,34 L122,40 C110,35 90,35 78,40 Z",
      ribs: [],
      panels: [{ d: "M100,58 L106,58 L106,230 L100,230 Z", t: -0.07 }, { d: "M112,86 L142,86 L142,118 L112,118 Z", t: 0.025 }, { d: "M46,152 L88,152 L88,198 L46,198 Z", t: 0.025 }, { d: "M112,152 L154,152 L154,198 L112,198 Z", t: 0.025 }, { d: "M100,58 L80,34 C72,40 64,50 58,64 L90,72 Z", t: -0.04 }, { d: "M100,58 L120,34 C128,40 136,50 142,64 L110,72 Z", t: -0.04 }],
      seams: ["M100,58 L100,230", "M46,100 C45,82 42,64 38,48", "M154,100 C155,82 158,64 162,48"],
      stitches: ["M114,88 L140,88 L140,116 L114,116 Z", "M48,154 L86,154 L86,196 L48,196 Z", "M114,154 L152,154 L152,196 L114,196 Z", "M35,224 L165,224", "M22,208 L44,210", "M178,208 L156,210"],
      folds: ["M70,74 C66,110 72,130 68,150", "M130,122 C134,136 130,146 132,150", "M68,200 C66,212 70,220 66,228", "M30,92 C28,140 30,180 27,214", "M170,92 C172,140 170,180 173,214"],
      buttons: [[106, 84], [106, 118], [106, 152], [106, 186], [106, 218]],
    },
    back: {
      body: "M80,34 C90,30 110,30 120,34 L162,48 C166,54 167,61 167,72 L166,230 L34,230 L33,72 C33,61 34,54 38,48 Z",
      sleeves: ["M38,48 C28,54 24,64 23,80 L19,218 C26,222 37,222 44,219 L46,100 C45,82 42,64 38,48 Z", "M162,48 C172,54 176,64 177,80 L181,218 C174,222 163,222 156,219 L154,100 C155,82 158,64 162,48 Z"],
      ribs: [],
      panels: [{ d: "M80,34 C90,30 110,30 120,34 L126,46 C110,39 90,39 74,46 Z", t: -0.04 }],
      seams: ["M36,76 C70,82 130,82 164,76", "M46,100 C45,82 42,64 38,48", "M154,100 C155,82 158,64 162,48"],
      stitches: ["M35,224 L165,224", "M36,80 C70,86 130,86 164,80"],
      folds: ["M70,90 C66,150 72,196 68,228", "M130,90 C134,150 128,196 132,228", "M30,92 C28,140 30,180 27,214", "M170,92 C172,140 170,180 173,214"],
    },
  },
  coat: {
    front: {
      body: "M80,34 C88,40 112,40 120,34 L164,50 C168,56 169,63 169,74 L174,294 L26,294 L31,74 C31,63 32,56 36,50 Z",
      sleeves: ["M36,50 C26,56 22,66 21,82 L16,240 C23,244 34,244 42,241 L45,104 C44,86 40,66 36,50 Z", "M164,50 C174,56 178,66 179,82 L184,240 C177,244 166,244 158,241 L155,104 C156,86 160,66 164,50 Z"],
      under: "M80,34 C90,28 110,28 120,34 L118,42 C110,37 90,37 82,42 Z",
      ribs: [],
      panels: [{ d: "M100,128 L106,128 L106,294 L100,294 Z", t: -0.06 }, { d: "M100,128 L80,34 C74,44 70,56 66,72 L76,78 L70,90 Z", t: 0.045 }, { d: "M100,128 L120,34 C126,44 130,56 134,72 L124,78 L130,90 Z", t: 0.045 }, { d: "M42,206 L84,206 L84,217 L42,217 Z", t: -0.05 }, { d: "M116,206 L158,206 L158,217 L116,217 Z", t: -0.05 }],
      seams: ["M100,128 L100,294", "M45,104 C44,86 40,66 36,50", "M155,104 C156,86 160,66 164,50", "M42,217 L84,217", "M116,217 L158,217"],
      stitches: ["M28,288 L172,288"],
      folds: ["M60,96 C56,170 64,230 54,292", "M140,96 C144,170 136,230 146,292", "M84,140 C82,200 86,250 82,292", "M28,96 C26,150 28,200 24,236", "M172,96 C174,150 172,200 176,236"],
      buttons: [[112, 146], [112, 180], [112, 214]],
    },
    back: {
      body: "M80,34 C90,30 110,30 120,34 L164,50 C168,56 169,63 169,74 L174,294 L26,294 L31,74 C31,63 32,56 36,50 Z",
      sleeves: ["M36,50 C26,56 22,66 21,82 L16,240 C23,244 34,244 42,241 L45,104 C44,86 40,66 36,50 Z", "M164,50 C174,56 178,66 179,82 L184,240 C177,244 166,244 158,241 L155,104 C156,86 160,66 164,50 Z"],
      ribs: [],
      panels: [{ d: "M80,34 C90,30 110,30 120,34 L124,48 C110,41 90,41 76,48 Z", t: 0.04 }, { d: "M100,232 L106,232 L106,294 L100,294 Z", t: -0.07 }],
      seams: ["M100,44 L100,294", "M45,104 C44,86 40,66 36,50", "M155,104 C156,86 160,66 164,50"],
      stitches: ["M28,288 L172,288"],
      folds: ["M62,96 C58,170 66,230 56,292", "M138,96 C142,170 134,230 144,292", "M28,96 C26,150 28,200 24,236", "M172,96 C174,150 172,200 176,236"],
    },
  },
} as const;

const KINDS = ["tee", "knit", "hoodie", "shirt", "jacket", "coat"] as const;

const SIDE = {
  tee: { hem: 240, long: false, hood: false, width: 0.23 },
  knit: { hem: 232, long: true, hood: false, width: 0.25 },
  hoodie: { hem: 234, long: true, hood: true, width: 0.33 },
  shirt: { hem: 244, long: true, hood: false, width: 0.25 },
  jacket: { hem: 234, long: true, hood: false, width: 0.27 },
  coat: { hem: 296, long: true, hood: false, width: 0.27 },
} as const;

function sideShapes(kind: GarmentKind) {
  const side = SIDE[kind];
  const hem = side.hem;
  const cuff = side.long ? hem - 24 : 104;
  const body = `M86,60 C85,96 88,132 85,168 C83,196 84,${hem - 18} 85,${hem} C92,${hem + 5} 109,${hem + 5} 116,${hem} C117,${hem - 18} 118,196 116,168 C113,132 116,96 114,60 Z`;
  const sleeve = `M84,56 C84,47 90,43 100,43 C110,43 116,47 116,56 C117,${Math.round(cuff * 0.62)} 119,${cuff - 14} 119,${cuff - 2} C119,${cuff + 4} 116,${cuff + 7} 111,${cuff + 7} C100,${cuff + 8} 90,${cuff + 6} 83,${cuff + 2} C80,${cuff - 1} 80,${cuff - 6} 81,${cuff - 10} C83,${cuff - 24} 83,70 84,56 Z`;
  const hood = side.hood ? "M110,46 C128,36 138,54 134,76 C130,90 118,94 113,86 C113,74 112,60 110,46 Z" : null;
  return { body, sleeve, hood, cuff };
}

function artFor(kind: GarmentKind, side: "front" | "back"): Art {
  const entry = ART[kind] as unknown as { front: Art; back: Art };
  return side === "front" ? entry.front : entry.back;
}

function silhouettePaths(art: Art) {
  return [art.body, ...art.sleeves, ...(art.hood ? [art.hood] : [])];
}

const maskCache = new Map();
function silhouetteMask(kind: GarmentKind, side: "front" | "back") {
  const key = `${kind}:${side}`;
  const cached = maskCache.get(key) as string | undefined;
  if (cached) return cached;
  const paths = silhouettePaths(artFor(kind, side)).map((d) => `<path d='${d}'/>`).join("");
  const url = `url("data:image/svg+xml,${encodeURIComponent(`<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 ${VB_W} ${VB_H}' preserveAspectRatio='xMidYMin meet'>${paths}</svg>`)}")`;
  maskCache.set(key, url);
  return url;
}

function mix(color: string, amount: number) {
  if (amount === 0) return color;
  const keep = Math.round((1 - Math.min(1, Math.abs(amount))) * 1000) / 10;
  return `color-mix(in oklab, ${color} ${keep}%, ${amount > 0 ? "white" : "black"})`;
}

function clamp(value: number, min: number, max: number) {
  return Math.max(min, Math.min(max, value));
}

function lambert(angle: number) {
  const r = (angle * Math.PI) / 180;
  const diffuse = Math.max(0, Math.sin(r) * 0.42 + Math.cos(r) * 0.91);
  return 0.66 + 0.34 * diffuse;
}

function Defs({ uid }: { uid: string }) {
  return (
    <svg aria-hidden="true" width="0" height="0" className="absolute" focusable="false">
      <defs>
        {KINDS.map((kind) => (["front", "back"] as const).map((side) => (
          <clipPath key={`${kind}-${side}`} id={`${uid}-clip-${kind}-${side}`}>
            {silhouettePaths(artFor(kind, side)).map((d) => <path key={d} d={d} />)}
          </clipPath>
        )))}
        <linearGradient id={`${uid}-volume`} x1="0" x2="1" y1="0" y2="0">
          <stop offset="0" stopColor="black" stopOpacity="0.34" />
          <stop offset="0.16" stopColor="black" stopOpacity="0.1" />
          <stop offset="0.42" stopColor="white" stopOpacity="0.07" />
          <stop offset="0.58" stopColor="white" stopOpacity="0.04" />
          <stop offset="0.84" stopColor="black" stopOpacity="0.12" />
          <stop offset="1" stopColor="black" stopOpacity="0.38" />
        </linearGradient>
        <linearGradient id={`${uid}-drape`} x1="0" x2="0" y1="0" y2="1">
          <stop offset="0" stopColor="white" stopOpacity="0.16" />
          <stop offset="0.22" stopColor="white" stopOpacity="0" />
          <stop offset="0.75" stopColor="black" stopOpacity="0.04" />
          <stop offset="1" stopColor="black" stopOpacity="0.2" />
        </linearGradient>
        <linearGradient id={`${uid}-sidevol`} gradientUnits="userSpaceOnUse" x1="80" x2="120" y1="0" y2="0">
          <stop offset="0" stopColor="white" stopOpacity="0.14" />
          <stop offset="0.28" stopColor="white" stopOpacity="0.04" />
          <stop offset="0.7" stopColor="black" stopOpacity="0.08" />
          <stop offset="0.95" stopColor="black" stopOpacity="0.3" />
          <stop offset="1" stopColor="black" stopOpacity="0.18" />
        </linearGradient>
        <filter id={`${uid}-cloth`} x="-12%" y="-4%" width="124%" height="108%">
          <feTurbulence type="fractalNoise" baseFrequency="0.016 0.028" numOctaves="2" seed="3" result="n" />
          <feDisplacementMap in="SourceGraphic" in2="n" scale="2.6" xChannelSelector="R" yChannelSelector="G" />
        </filter>
        {KINDS.map((kind) => (
          <React.Fragment key={`side-${kind}`}>
            <clipPath id={`${uid}-sb-${kind}`}><path d={sideShapes(kind).body} /></clipPath>
            <clipPath id={`${uid}-ss-${kind}`}><path d={sideShapes(kind).sleeve} /></clipPath>
          </React.Fragment>
        ))}
        <linearGradient id={`${uid}-topwood`} x1="0" x2="0" y1="0" y2="1">
          {WOOD_LIGHT.map(([c, at]) => <stop key={c} offset={at} stopColor={c} />)}
        </linearGradient>
        <linearGradient id={`${uid}-topedge`} x1="0" x2="1" y1="0" y2="0">
          {EDGE_WOOD_LIGHT.map(([c, at]) => <stop key={c} offset={at} stopColor={c} />)}
        </linearGradient>
        <clipPath id={`${uid}-topclip`}><path d={WOOD} /></clipPath>
        <linearGradient id={`${uid}-clipwood`} x1="0" x2="0" y1="0" y2="1">
          {CLIP_WOOD.map((c, i) => <stop key={c} offset={[0, 0.4, 1][i]} stopColor={c} />)}
        </linearGradient>
        <linearGradient id={`${uid}-clipsteel`} x1="0" x2="1" y1="0" y2="0">
          {CLIP_STEEL.map((c, i) => <stop key={c} offset={[0, 0.35, 0.65, 1][i]} stopColor={c} />)}
        </linearGradient>
        <linearGradient id={`${uid}-wood`} x1="0" x2="0" y1="0" y2="1">
          <stop offset="0" stopColor="color-mix(in oklab, sienna 55%, white)" />
          <stop offset="0.45" stopColor="color-mix(in oklab, sienna 80%, black)" />
          <stop offset="1" stopColor="color-mix(in oklab, sienna 45%, black)" />
        </linearGradient>
        <linearGradient id={`${uid}-woodgrain`} gradientUnits="userSpaceOnUse" spreadMethod="repeat" x1="0" x2="11" y1="0" y2="0.6">
          <stop offset="0" stopColor="black" stopOpacity="0" />
          <stop offset="0.45" stopColor="black" stopOpacity="0.16" />
          <stop offset="0.6" stopColor="white" stopOpacity="0.08" />
          <stop offset="1" stopColor="black" stopOpacity="0" />
        </linearGradient>
        <linearGradient id={`${uid}-chrome`} gradientUnits="userSpaceOnUse" x1="98.5" x2="101.7" y1="0" y2="0">
          <stop offset="0" stopColor="color-mix(in oklab, white 45%, gray)" />
          <stop offset="0.35" stopColor="white" />
          <stop offset="0.78" stopColor="color-mix(in oklab, gray 65%, black)" />
          <stop offset="1" stopColor="color-mix(in oklab, gray 75%, white)" />
        </linearGradient>
        <pattern id={`${uid}-rib`} width="2.6" height="8" patternUnits="userSpaceOnUse">
          <rect width="1.1" height="8" fill="black" fillOpacity="0.2" />
          <rect x="1.3" width="0.7" height="8" fill="white" fillOpacity="0.08" />
        </pattern>
        <pattern id={`${uid}-knit`} width="5" height="4" patternUnits="userSpaceOnUse">
          <path d="M0,0 L2.5,4 L5,0" fill="none" stroke="black" strokeOpacity="0.09" strokeWidth="0.7" />
        </pattern>
        <filter id={`${uid}-grain`} x="0" y="0" width="100%" height="100%">
          <feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="7" />
          <feColorMatrix type="saturate" values="0" />
          <feComponentTransfer>
            <feFuncA type="table" tableValues="0 0.55" />
          </feComponentTransfer>
        </filter>
        <filter id={`${uid}-soft`} x="-20%" y="-5%" width="140%" height="110%">
          <feGaussianBlur stdDeviation="2.4" />
        </filter>
      </defs>
    </svg>
  );
}

const HOOK = "M100,36 L100,-0.4 C100,-3.4 102.2,-4.2 103.9,-2.8 C104.9,-2 105.4,-1.2 105.6,-0.2";
const HOOK_HI = "M99.5,30 L99.5,-0.2 C99.5,-2.4 101,-3.2 102.4,-2.6";
const BAR = "M38,57 Q70,38 100,36 Q130,38 162,57";
/** The built-in trousers' hanger (scripts/draw-art.mjs), for the owner's own bottoms, shoes and watches (garment.dart HookPainter): a chrome hook over a
 *  straight wooden bar, behind the piece, and two steel clips, in front of it. */
export const CLIP_HOOK = "M99.85,32.9 L99.85,24.8 C99.85,19.8 106.7,18 106.7,11.8 C106.7,4.3 102.3,0.95 97.4,0.95 C93,0.95 90.2,4 90.2,7.75";
export const CLIP_BAR = { x: 46.5, y: 31, w: 107, h: 10.85, r: 5.4 };
export const CLIPS = [61.1, 127.4], CLIP = { y: 46.5, w: 11.2, h: 11.8, r: 2.2 }, CLIP_STEM = { y: 41.5, w: 3.8, h: 6 };
export const CLIP_WOOD = ["#ecc08a", "#cc9659", "#93622f"], CLIP_STEEL = ["#6b7178", "#f1f3f5", "#aab0b7", "#5a6068"];
/** The hanger in the built-in tops' pictures, traced, for the owner's own tops (garment.dart ShoulderHanger): its wood and its hook, from the front and edge on.
 *  The studio pictures' necks are cut open to this very wood (scripts/studio-templates.py). */
export const WOOD = "M100,22.3 C92.4,22.3 88.6,25.8 85.6,31.4 C82.4,37.4 79.6,40 75.2,42 L74.2,49.2 L100,35.4 L125.8,49.2 L124.8,42 C120.4,40 117.6,37.4 114.4,31.4 C111.4,25.8 107.6,22.3 100,22.3 Z";
export const WOOD_HOOK = "M90.2,6 C92,2.6 95,0.9 98.8,0.9 C103.6,0.9 106.9,4.4 106.9,8.4 C106.9,14.6 100,15 100,20 L100,23.5";
export const EDGE_WOOD = { x: 96.6, y: 22.3, w: 7.5, h: 28, r: 1.6 }, EDGE_WOOD_HOOK = "M95.2,6.6 C96,3 98.4,0.9 100.8,0.9 C103.4,0.9 104.2,4.2 103.2,8.4 C102.2,12.4 100.1,14.8 100.2,23.5";
/** Its light: down the front, and across its edge; the rim is drawn inside the front's shape. */
export const WOOD_LIGHT = [["#cf9f72", 0], ["#daad81", 0.45], ["#d5a87a", 1]] as const, EDGE_WOOD_LIGHT = [["#c8ac9c", 0], ["#f4cfb2", 0.35], ["#f8dbc4", 0.65], ["#d9c2b3", 1]] as const, WOOD_RIM = "rgba(147,107,66,.4)";
export const WOOD_LINE = "#3a3a3e", WOOD_SHINE = "#c4c4ca";
/** The same seen edge on, with a side picture (garment.dart's Face.side): the bar's end and one thin clip. */
export const EDGE_CLIP_BAR = { x: 93.3, y: 30.4, w: 13, h: 11.8, r: 3.7 }, EDGE_CLIP = { x: 98, w: 3.8 };

/** Where the owner's cut-out stands on the 200 × 310 canvas: its shoulders on the hanger's bar (a top), or under the clips. */
// A top sits where the built-in tops do on their canvas; a studio picture (closet/studio.ts) is exactly this box, 645 x 764;
// anything else hangs whole from the clips, where the built-in trousers do (their waist at 168 of 1000, their hems at 940). The app uses the same boxes (garment.dart onHangerBox / onHookBox).
export const cutBox = (onBar: boolean) => {
  const [left, right, top, bottom] = onBar ? [0, 100, 11.2, 87.6] : [10, 90, 16.8, 94];
  return { left: `${left}%`, width: `${right - left}%`, top: `${top}%`, height: `${bottom - top}%` };
};
const BAR_HI = "M40,54.5 Q71,35.5 100,33.5 Q129,35.5 160,54.5";

function Hook({ uid }: { uid: string }) {
  return (
    <>
      <path d={HOOK} fill="none" stroke="black" strokeOpacity="0.28" strokeWidth="3.4" strokeLinecap="round" transform="translate(0.9 1.1)" />
      <path d={HOOK} fill="none" stroke={`url(#${uid}-chrome)`} strokeWidth="2.6" strokeLinecap="round" />
      <path d={HOOK_HI} fill="none" stroke="white" strokeOpacity="0.6" strokeWidth="0.6" strokeLinecap="round" />
      <ellipse cx="105.9" cy="0.6" rx="1.9" ry="0.9" fill="black" fillOpacity="0.4" />
      <rect x="96" y="27" width="8" height="9" rx="2" fill={`url(#${uid}-chrome)`} />
      <rect x="97.2" y="28.2" width="2" height="6.6" rx="1" fill="white" fillOpacity="0.5" />
    </>
  );
}

function Hanger({ uid, side, kind, material }: { uid: string; side: "front" | "back"; kind: GarmentKind | null; material: "wood" | "matte" | "none" }) {
  const art = kind ? artFor(kind, side) : null;
  const bar = material === "wood" ? `url(#${uid}-wood)` : "currentColor";
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${VB_W} ${VB_H}`} preserveAspectRatio="xMidYMin meet" className={`absolute inset-0 size-full overflow-visible ${material === "matte" ? "text-foreground/85" : ""}`}>
      {art?.hood && <path d={art.hood} fill="var(--garment-color)" />}
      {art?.hood && <path d={art.hood} fill="black" fillOpacity="0.22" />}
      {art?.under && <path d={art.under} fill="var(--garment-under)" />}
      {material !== "none" && (
        <>
          <path d={BAR} fill="none" stroke="black" strokeOpacity="0.25" strokeWidth="9.5" strokeLinecap="round" transform="translate(0.6 1.6)" />
          <path d={BAR} fill="none" stroke={bar} strokeWidth="8.5" strokeLinecap="round" />
          {material === "wood" && <path d={BAR} fill="none" stroke={`url(#${uid}-woodgrain)`} strokeWidth="8.5" strokeLinecap="round" />}
          <path d={BAR_HI} fill="none" stroke="white" strokeOpacity={material === "wood" ? 0.3 : 0.14} strokeWidth="1.1" strokeLinecap="round" />
          <Hook uid={uid} />
        </>
      )}
    </svg>
  );
}

function ClipBar({ uid, edge = false }: { uid: string; edge?: boolean }) {
  const b = edge ? EDGE_CLIP_BAR : CLIP_BAR;
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${VB_W} ${VB_H}`} preserveAspectRatio="xMidYMin meet" className="absolute inset-0 size-full overflow-visible">
      <path d={CLIP_HOOK} fill="none" stroke={`url(#${uid}-chrome)`} strokeWidth="1.6" strokeLinecap="round" />
      <rect x={b.x} y={b.y + 1.5} width={b.w} height={b.h} rx={b.r} fill="black" fillOpacity="0.18" />
      <rect x={b.x} y={b.y} width={b.w} height={b.h} rx={b.r} fill={`url(#${uid}-clipwood)`} />
    </svg>
  );
}

/** The clips over the piece they hold. */
function Clips({ uid, edge }: { uid: string; edge: boolean }) {
  const w = edge ? EDGE_CLIP.w : CLIP.w;
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${VB_W} ${VB_H}`} preserveAspectRatio="xMidYMin meet" className="pointer-events-none absolute inset-0 size-full overflow-visible">
      {(edge ? [EDGE_CLIP.x] : CLIPS).map((x) => (
        <g key={x}>
          <rect x={x + (w - CLIP_STEM.w) / 2} y={CLIP_STEM.y} width={CLIP_STEM.w} height={CLIP_STEM.h} rx={0.9} fill="#9ea4ab" />
          <rect x={x} y={CLIP.y + 0.8} width={w} height={CLIP.h} rx={CLIP.r} fill="black" fillOpacity="0.25" />
          <rect x={x} y={CLIP.y} width={w} height={CLIP.h} rx={CLIP.r} fill={`url(#${uid}-clipsteel)`} />
          <rect x={x} y={CLIP.y + 7.8} width={w} height={0.7} fill="#2b3036" fillOpacity="0.7" />
        </g>
      ))}
    </svg>
  );
}

/** The built-in tops' hanger, drawn (`edge`: seen from the side). */
function WoodHanger({ uid, edge = false }: { uid: string; edge?: boolean }) {
  const hook = edge ? EDGE_WOOD_HOOK : WOOD_HOOK, e = EDGE_WOOD;
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${VB_W} ${VB_H}`} preserveAspectRatio="xMidYMin meet" className="absolute inset-0 size-full overflow-visible" fill="none" strokeLinecap="round">
      <path d={hook} stroke={WOOD_LINE} strokeWidth="1.3" />
      <path d={hook} stroke={WOOD_SHINE} strokeWidth="0.35" transform="translate(-0.2 0.1)" />
      {edge ? <rect x={e.x} y={e.y} width={e.w} height={e.h} rx={e.r} fill={`url(#${uid}-topedge)`} /> : <path d={WOOD} fill={`url(#${uid}-topwood)`} stroke={WOOD_RIM} strokeWidth="0.9" clipPath={`url(#${uid}-topclip)`} />}
    </svg>
  );
}

/** The owner's cut-out hanging like a built-in piece: a top on the wooden hanger, anything else from the clip bar; the hanger first, the piece over it, the clips over that.
 *  `face`: what is seen of it, and its hanger turns with it; `own`: the picture is of that face (a back without one is the front mirrored). */
function HungCutout({ uid, src, alt, onBar, face = "front", own = true }: { uid: string; src: string; alt: string; onBar: boolean; face?: "front" | "back" | "side"; own?: boolean }) {
  const turned = face === "back" ? { transform: "scaleX(-1)" } : undefined;
  return (
    <>
      <span className="absolute inset-0" style={turned}>
        {onBar ? <WoodHanger uid={uid} edge={face === "side"} /> : <ClipBar uid={uid} edge={face === "side"} />}
      </span>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={src} alt={alt} draggable={false} className="pointer-events-none absolute select-none object-contain object-top" style={{ ...cutBox(onBar), ...(own ? undefined : turned) }} />
      {!onBar && <Clips uid={uid} edge={face === "side"} />}
    </>
  );
}

function SideHanger({ uid, material }: { uid: string; material: "wood" | "matte" | "none" }) {
  if (material === "none") return null;
  const bar = material === "wood" ? `url(#${uid}-wood)` : "currentColor";
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${VB_W} ${VB_H}`} preserveAspectRatio="xMidYMin meet" className={`absolute inset-0 size-full overflow-visible ${material === "matte" ? "text-foreground/85" : ""}`}>
      <path d="M97.8,35 L102.2,35 L104.5,50 L95.5,50 Z" fill={bar} />
      <path d="M98.6,36 L100,36 L100,49 L97.3,49 Z" fill="white" fillOpacity="0.22" />
      <Hook uid={uid} />
    </svg>
  );
}

function Fabric({ uid, kind, side, color, trim }: { uid: string; kind: GarmentKind; side: "front" | "back"; color: string; trim: string }) {
  const art = artFor(kind, side);
  const clip = `url(#${uid}-clip-${kind}-${side})`;
  const knitted = kind === "knit";
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${VB_W} ${VB_H}`} preserveAspectRatio="xMidYMin meet" className="absolute inset-0 size-full overflow-visible">
      <path d={art.body} fill={color} />
      {art.sleeves.map((d) => <path key={d} d={d} fill={color} />)}
      <g clipPath={clip}>
        {knitted && <rect width={VB_W} height={VB_H} fill={`url(#${uid}-knit)`} />}
        {art.panels.map((panel) => <path key={panel.d} d={panel.d} fill={mix(color, panel.t)} />)}
        {art.ribs.map((d) => <path key={d} d={d} fill={mix(trim, 0)} />)}
        {art.ribs.map((d) => <path key={`${d}-rib`} d={d} fill={`url(#${uid}-rib)`} />)}
        <g filter={`url(#${uid}-soft)`} fill="none" strokeLinecap="round">
          {art.folds.map((d) => <path key={d} d={d} stroke="black" strokeOpacity="0.22" strokeWidth="4" />)}
          {art.folds.map((d) => <path key={`${d}-hi`} d={d} stroke="white" strokeOpacity="0.1" strokeWidth="2" transform="translate(2.2 0)" />)}
          {art.sleeves.map((d) => <path key={`${d}-edge`} d={d} stroke="black" strokeOpacity="0.2" strokeWidth="3" />)}
        </g>
        <rect width={VB_W} height={VB_H} fill={`url(#${uid}-volume)`} />
        <rect width={VB_W} height={VB_H} fill={`url(#${uid}-drape)`} />
        <rect width={VB_W} height={VB_H} filter={`url(#${uid}-grain)`} opacity="0.16" style={{ mixBlendMode: "multiply" }} />
      </g>
      <g fill="none" strokeLinecap="round" strokeLinejoin="round">
        {art.seams.map((d) => <path key={d} d={d} stroke="black" strokeOpacity="0.22" strokeWidth="0.8" />)}
        {art.stitches.map((d) => <path key={d} d={d} stroke={mix(color, 0.35)} strokeOpacity="0.5" strokeWidth="0.6" strokeDasharray="1.6 1.4" />)}
        {art.cords?.map((d) => <path key={d} d={d} stroke={trim} strokeWidth="1.8" />)}
      </g>
      {art.cords?.map((d) => {
        const end = d.trim().split(" ").at(-1)?.split(",").map(Number) ?? [0, 0];
        return <rect key={`${d}-tip`} x={(end[0] ?? 0) - 1.4} y={(end[1] ?? 0) - 1} width="2.8" height="6" rx="1" fill={mix(trim, -0.3)} />;
      })}
      {art.buttons?.map(([x, y]) => (
        <g key={`${x}-${y}`}>
          <circle cx={x} cy={y} r="2.6" fill={mix(trim, -0.15)} />
          <circle cx={(x ?? 0) - 0.6} cy={(y ?? 0) - 0.7} r="0.9" fill="white" fillOpacity="0.45" />
        </g>
      ))}
    </svg>
  );
}

function SideArt({ uid, kind, color, trim }: { uid: string; kind: GarmentKind; color: string; trim: string }) {
  const { body, sleeve, hood, cuff } = sideShapes(kind);
  const knitted = kind === "knit";
  const soft = `url(#${uid}-soft)`;
  const hem = SIDE[kind].hem;
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${VB_W} ${VB_H}`} preserveAspectRatio="xMidYMin meet" className="absolute inset-0 size-full overflow-visible">
      <g filter={`url(#${uid}-cloth)`}>
        {hood && <path d={hood} fill={mix(color, -0.14)} />}
        {hood && <path d={hood} fill="none" stroke="black" strokeOpacity="0.2" strokeWidth="1.2" />}
        <path d={body} fill={color} />
        <g clipPath={`url(#${uid}-sb-${kind})`}>
          {knitted && <rect width={VB_W} height={VB_H} fill={`url(#${uid}-knit)`} />}
          <g filter={soft} fill="none" strokeLinecap="round">
            <path d={`M90,${cuff + 10} C87,150 92,190 88,${hem - 4}`} stroke="black" strokeOpacity="0.24" strokeWidth="2.6" />
            <path d={`M92,${cuff + 10} C89,150 94,190 90,${hem - 4}`} stroke="white" strokeOpacity="0.14" strokeWidth="1.2" />
            <path d={`M106,${cuff + 6} C109,140 104,186 108,${hem - 2}`} stroke="black" strokeOpacity="0.17" strokeWidth="2.2" />
            <path d={`M107.6,${cuff + 6} C110.6,140 105.6,186 109.6,${hem - 2}`} stroke="white" strokeOpacity="0.1" strokeWidth="1" />
            <path d={`M99,${cuff + 30} C97,170 101,205 98,${hem - 2}`} stroke="black" strokeOpacity="0.1" strokeWidth="2" />
            <path d={`M112,${cuff + 40} C113,170 111,200 113,${hem - 10}`} stroke="black" strokeOpacity="0.12" strokeWidth="1.6" />
            <path d={`M84,${cuff + 50} C86,160 85,200 86,${hem - 6}`} stroke="white" strokeOpacity="0.2" strokeWidth="1.4" />
            <path d={`M80,${cuff + 6} C90,${cuff + 12} 110,${cuff + 12} 120,${cuff + 7}`} stroke="black" strokeOpacity="0.4" strokeWidth="6" />
            <path d={`M84,${hem + 1} C92,${hem + 6} 108,${hem + 6} 116,${hem + 1}`} stroke="black" strokeOpacity="0.32" strokeWidth="6" />
          </g>
          <rect width={VB_W} height={VB_H} fill={`url(#${uid}-sidevol)`} />
          <rect width={VB_W} height={VB_H} fill={`url(#${uid}-drape)`} />
          <rect width={VB_W} height={VB_H} filter={`url(#${uid}-grain)`} opacity="0.16" style={{ mixBlendMode: "multiply" }} />
        </g>
        <path d={sleeve} fill={color} />
        <g clipPath={`url(#${uid}-ss-${kind})`}>
          {knitted && <rect width={VB_W} height={VB_H} fill={`url(#${uid}-knit)`} />}
          <g filter={soft} fill="none" strokeLinecap="round">
            <path d={`M91,62 C88,78 90,${cuff - 14} 91,${cuff}`} stroke="black" strokeOpacity="0.16" strokeWidth="2.6" />
            <path d={`M92.6,62 C89.6,78 91.6,${cuff - 14} 92.6,${cuff}`} stroke="white" strokeOpacity="0.12" strokeWidth="1.1" />
            <path d={`M109,58 C112,76 110,${cuff - 14} 109,${cuff}`} stroke="black" strokeOpacity="0.2" strokeWidth="2.6" />
            <path d={`M86,72 C94,80 104,86 115,${cuff - 10}`} stroke="black" strokeOpacity="0.1" strokeWidth="2.4" />
            <path d="M84,53 C92,49 108,49 116,53" stroke="black" strokeOpacity="0.24" strokeWidth="3.6" />
            <path d={`M81,${cuff - 2} C92,${cuff + 4} 108,${cuff + 5} 119,${cuff + 2}`} stroke="black" strokeOpacity="0.34" strokeWidth="3.2" />
            <path d={`M85,60 C84,80 85,${cuff - 20} 85,${cuff - 4}`} stroke="white" strokeOpacity="0.22" strokeWidth="1.4" />
            <ellipse cx="94" cy="47.5" rx="6" ry="2.4" fill="white" fillOpacity="0.22" stroke="none" />
          </g>
          <rect width={VB_W} height={VB_H} fill={`url(#${uid}-sidevol)`} />
          <rect width={VB_W} height={VB_H} fill={`url(#${uid}-drape)`} />
          <rect width={VB_W} height={VB_H} filter={`url(#${uid}-grain)`} opacity="0.16" style={{ mixBlendMode: "multiply" }} />
        </g>
        <path d={`M82,${cuff + 1} C92,${cuff + 6} 108,${cuff + 7} 118,${cuff + 4}`} fill="none" stroke={mix(color, 0.35)} strokeOpacity="0.45" strokeWidth="0.6" strokeDasharray="1.6 1.4" />
        <path d={`M86,${hem - 3} C92,${hem + 1} 109,${hem + 1} 115,${hem - 3}`} fill="none" stroke={mix(color, 0.35)} strokeOpacity="0.4" strokeWidth="0.6" strokeDasharray="1.6 1.4" />
      </g>
      <ellipse cx="100" cy="46" rx="10" ry="3.2" fill={trim} />
      <ellipse cx="100" cy="46" rx="10" ry="3.2" fill={`url(#${uid}-rib)`} />
      <ellipse cx="100" cy="46" rx="10" ry="3.2" fill="none" stroke="black" strokeOpacity="0.2" strokeWidth="0.6" />
    </svg>
  );
}

/** Outline paths of a drawn piece (200 × 310 canvas), for a canvas picture. */
export const garmentPaths = (kind: GarmentKind) => silhouettePaths(artFor(kind, "front"));

/** The front of a drawn piece (no photo), without its hanger. */
export function GarmentDrawing({ piece }: { piece: RailGarment }) {
  const uid = React.useId().replace(/:/g, "");
  const color = piece.color ?? "#8a8f98";
  return (
    <>
      <Defs uid={uid} />
      <Fabric uid={uid} kind={piece.kind ?? "tee"} side="front" color={color} trim={piece.trim ?? mix(color, -0.12)} />
    </>
  );
}

/** Type, colour, pattern and fit, then the occasions. (app/lib/piece_detail.dart _about) */
function About({ item }: { item: RailGarment }) {
  const facts = [["Type", item.type], ["Colour", item.colour], ["Pattern", item.pattern], ["Fit", item.fit]].filter((f): f is [string, string] => !!f[1]);
  return (
    <>
      {facts.length > 0 && (
        <dl className="flex flex-wrap justify-center gap-x-6 gap-y-2 md:justify-start">
          {facts.map(([label, value]) => (
            <div key={label} className="text-left">
              <dt className="text-[11px] text-muted-foreground">{label}</dt>
              <dd className="flex items-center gap-1.5 text-sm font-medium">
                {label === "Colour" && COLOURS[value] && <span aria-hidden="true" className="size-2.5 rounded-full border border-foreground/20" style={{ background: COLOURS[value] }} />}
                {value}
              </dd>
            </div>
          ))}
        </dl>
      )}
      {!!item.tags?.length && (
        <ul aria-label="Occasions" className="flex flex-wrap justify-center gap-1.5 md:justify-start">
          {item.tags.map((t) => <li key={t} className="rounded-full bg-foreground/[.07] px-2.5 py-1 text-xs">{t}</li>)}
        </ul>
      )}
    </>
  );
}

function Photo({ src, alt, full }: { src: string; alt: string; full: boolean }) {
  // eslint-disable-next-line @next/next/no-img-element
  return <img src={src} alt={alt} draggable={false} className={`pointer-events-none absolute inset-x-0 bottom-0 size-auto w-full select-none object-contain object-top ${full ? "top-0 h-full" : "top-[8%] h-[92%]"}`} />;
}

type Sim = {
  x: number[]; vx: number[]; tx: number[]; px: number[];
  turn: number[]; vturn: number[]; tturn: number[];
  swing: number[]; vswing: number[];
  lift: number[];
  drag: number; grab: number; free: number; last: number; raf: number;
  /** Carousel: a finger holds the rail, so the pieces stand where it puts them. */
  held: boolean;
};

function emptySim(): Sim {
  return { x: [], vx: [], tx: [], px: [], turn: [], vturn: [], tturn: [], swing: [], vswing: [], lift: [], drag: -1, grab: 0, free: 0, last: 0, raf: 0, held: false };
}

// ponytail: an owner's photo is a data: URL of 100-300 KB; styles and src get a short blob: URL for it instead,
// made once, so a render compares and parses ~60 characters, not the photo. A removed photo's blob stays until reload.
const blobs = new Map<string, string>();
function short(url: string): string;
function short(url: string | undefined): string | undefined;
function short(url: string | undefined) {
  if (!url?.startsWith("data:") || typeof document === "undefined") return url;
  let blob = blobs.get(url);
  if (!blob) {
    const comma = url.indexOf(","), head = url.slice(5, comma);
    if (!head.endsWith(";base64")) return url;
    try {
      const text = atob(url.slice(comma + 1)), bytes = new Uint8Array(text.length);
      for (let i = 0; i < text.length; i++) bytes[i] = text.charCodeAt(i);
      blob = URL.createObjectURL(new Blob([bytes], { type: head.slice(0, -7) }));
    } catch {
      return url;
    }
    blobs.set(url, blob);
  }
  return blob;
}

function footprint(h: number, angle: number, sideW = 0.4) {
  const e = clamp(1 - angle / REST, 0, 1);
  const ease = e * e * (3 - 2 * e);
  return h * ASPECT * (sideW + (0.94 - sideW) * ease);
}

const BRUSHED = new Set<string>();

export function ClothingRailHero({
  items,
  top,
  show,
  eyebrow,
  heading,
  caption,
  action,
  autoplay = false,
  brushKey,
  interval = 2600,
  hanger = "wood",
  labels = DEFAULT_LABELS,
  onOpenChange,
  onRemove,
  onMove,
  actions,
  tops = false,
  className,
  ...rest
}: ClothingRailHeroProps) {
  const uid = React.useId().replace(/[^a-zA-Z0-9_-]/g, "");
  const count = items.length;
  const stageRef = React.useRef(null as HTMLDivElement | null);
  const slots = React.useRef([] as (HTMLButtonElement | null)[]);
  const swings = React.useRef([] as (HTMLSpanElement | null)[]);
  const turns = React.useRef([] as (HTMLSpanElement | null)[]);
  const sides = React.useRef([] as (HTMLSpanElement | null)[]);
  const drapes = React.useRef([] as (HTMLSpanElement | null)[]);
  const shades = React.useRef([] as (HTMLSpanElement | null)[]);
  const shadows = React.useRef([] as (HTMLSpanElement | null)[]);
  const grounds = React.useRef([] as (HTMLDivElement | null)[]); // each shadow's own slot, under all the pieces
  const sim = React.useRef(emptySim());
  const [size, setSize] = React.useState({ width: 0, h: 300, carousel: false });
  const [active, setActive] = React.useState(null as number | null);
  const [focusIndex, setFocusIndex] = React.useState(0);
  const [openIndex, setOpenIndex] = React.useState(null as number | null);
  const [reduced, setReduced] = React.useState(false);
  const [playing, setPlaying] = React.useState(autoplay);
  const [lifted, setLifted] = React.useState(null as number | null);
  const returnFocus = React.useRef(null as number | null);
  const pendingOpen = React.useRef(-1);
  const moveRef = React.useRef(onMove);
  moveRef.current = onMove;
  const removeRef = React.useRef(onRemove);
  removeRef.current = onRemove;
  const frozen = React.useRef(null as number | null); // carousel: the slot that stays in front while a piece is carried
  const hold = React.useRef(0);
  const pointer = React.useRef({ id: -1, index: -1, x: 0, y: 0, t: 0, moved: false, kind: "", swipe: 0, lastX: 0, lastT: 0, v: 0 });
  const sideWidths = React.useMemo(() => items.map((item): number => (item.image ? (item.sideImage ? 0.3 : 0.4) : SIDE[item.kind ?? "tee"].width)), [items]);
  const live = React.useRef({ active: null as number | null, size, reduced, count, openIndex: null as number | null, carouselIndex: 0, sideWidths });
  live.current = { ...live.current, active, size, reduced, count, openIndex, sideWidths };

  const carouselIndex = size.carousel ? (active ?? live.current.carouselIndex) : null;

  React.useEffect(() => {
    const media = window.matchMedia("(prefers-reduced-motion: reduce)");
    const update = () => setReduced(media.matches);
    update();
    media.addEventListener("change", update);
    return () => media.removeEventListener("change", update);
  }, []);

  React.useEffect(() => { setPlaying(autoplay); }, [autoplay]);

  React.useLayoutEffect(() => {
    const stage = stageRef.current;
    if (!stage) return;
    const measure = (width: number) => {
      // An empty rail is sized like a full one (ten pieces), so switching category doesn't make the page jump.
      const sideW = count ? live.current.sideWidths.reduce((sum, w) => sum + w, 0) / count : 0.3;
      const restK = footprint(1, REST, sideW) + GAP;
      const activeK = footprint(1, 0, sideW) + GAP;
      const fit = (width - 24) / ((count || 10) * restK + (activeK - restK));
      const carousel = fit < MIN_WIDE_H;
      const h = carousel ? Math.min(CAROUSEL_H, Math.max(220, width * 0.86)) : Math.min(MAX_H, fit);
      setSize((old) => (Math.abs(old.width - width) < 0.5 && old.carousel === carousel && Math.abs(old.h - h) < 0.5 ? old : { width, h: Math.round(h), carousel }));
    };
    measure(stage.clientWidth);
    const observer = new ResizeObserver((entries) => { const box = entries[0]; if (box) measure(box.contentRect.width); });
    observer.observe(stage);
    return () => observer.disconnect();
  }, [count]);

  const targets = React.useCallback((h: number, width: number, carousel: boolean, front: number | null) => {
    const sw = live.current.sideWidths;
    const feet = sw.map((w, i) => footprint(h, i === front ? 0 : REST, w) + h * GAP);
    if (carousel) {
      const centre = front ?? 0;
      const xs = feet.map(() => 0);
      xs[centre] = width / 2;
      for (let i = centre + 1; i < feet.length; i++) xs[i] = (xs[i - 1] ?? 0) + ((feet[i - 1] ?? 0) + (feet[i] ?? 0)) / 2;
      for (let i = centre - 1; i >= 0; i--) xs[i] = (xs[i + 1] ?? 0) - ((feet[i + 1] ?? 0) + (feet[i] ?? 0)) / 2;
      return xs;
    }
    const total = feet.reduce((sum, f) => sum + f, 0);
    let cursor = (width - total) / 2;
    return feet.map((f) => { const x = cursor + f / 2; cursor += f; return x; });
  }, []);

  /** The slot that faces front right now. */
  const frontNow = () => (live.current.size.carousel ? (frozen.current ?? live.current.active ?? live.current.carouselIndex) : live.current.active);

  const retarget = React.useCallback(() => {
    const s = sim.current;
    const { h, width, carousel } = live.current.size;
    const front = frontNow();
    const xs = targets(h, width, carousel, front);
    for (let i = 0; i < live.current.count; i++) {
      s.tx[i] = (xs[i] ?? 0) + (carousel ? pointer.current.swipe : 0);
      s.tturn[i] = i === front ? 0 : REST;
    }
  }, [targets]);

  const paint = React.useCallback((i: number) => {
    const s = sim.current;
    const { h } = live.current.size;
    const w = h * ASPECT;
    const slot = slots.current[i];
    if (!slot) return;
    const angle = s.turn[i] ?? REST;
    const swing = s.swing[i] ?? 0;
    slot.style.transform = `translate3d(${((s.x[i] ?? 0) - w / 2).toFixed(2)}px,${(-(s.lift[i] ?? 0) * h * 0.04).toFixed(2)}px,0)`;
    const sw = swings.current[i];
    if (sw) sw.style.transform = `rotate(${swing.toFixed(3)}deg)`;
    const e = clamp(1 - angle / REST, 0, 1);
    const tu = turns.current[i];
    const sd = sides.current[i];
    // The side picture and the front change places outright, just after the turn starts, where they are nearly as wide as
    // each other. Cross-faded half way (as it was until 2 Dec 2026) both were see-through for a frame, one a thin line and
    // the other almost full width: the grey flash in the owner's recording of the phone. Far above the turn spring's
    // leftover wobble at rest (about 0.0002), so it can't flicker.
    const facing = !sd || e > 0.06;
    if (tu) {
      tu.style.transform = `perspective(${PERSPECTIVE}px) rotateY(${angle.toFixed(2)}deg)`;
      tu.style.opacity = facing ? "1" : "0";
    }
    if (sd) {
      sd.style.opacity = facing ? "0" : "1";
      sd.style.transform = `perspective(${PERSPECTIVE}px) rotateY(${(Math.min(1, e * 2) * -84).toFixed(2)}deg)`;
    }
    // a piece at rest with a side picture shows only that: its hidden face needs no drape or shade (each write restyles it)
    if (facing) {
      const lag = clamp(-(s.vswing[i] ?? 0) * 0.018, -5, 5);
      const dr = drapes.current[i];
      if (dr) dr.style.setProperty("--drape", `${lag.toFixed(3)}deg`);
      const sh = shades.current[i];
      // the side picture has no shade, so the front takes its own on as it comes round: no jump in brightness at the swap
      if (sh) sh.style.setProperty("--shade", ((1 - lambert(angle)) * (sd ? e : 1)).toFixed(3));
    }
    // the shadow stands under every piece (its own layer, below), and moves as its piece does; a carried piece keeps its
    // shadow right under itself, over the others
    const ground = grounds.current[i];
    if (ground) {
      ground.style.transform = slot.style.transform;
      ground.style.zIndex = i === s.drag ? slot.style.zIndex : "";
      const turner = ground.firstElementChild as HTMLElement | null;
      if (turner) turner.style.transform = `rotate(${swing.toFixed(3)}deg)`;
    }
    // 2D, so the blurred shadow is drawn once into the swing's own layer and the swing only turns that layer
    const shadow = shadows.current[i];
    if (shadow) shadow.style.transform = `translate(${(w * 0.05).toFixed(1)}px, ${(h * 0.035).toFixed(1)}px) scaleX(${Math.max(0.12, Math.abs(Math.cos((angle * Math.PI) / 180))).toFixed(3)})`;
  }, []);

  const step = React.useCallback((now: number) => {
    const s = sim.current;
    const n = live.current.count;
    const dt = s.last ? clamp((now - s.last) / 1000, 0.001, 0.034) : 1 / 60; // never 0: two frames can carry one timestamp
    s.last = now;
    const { h, width, carousel } = live.current.size;
    let busy = false;
    const sub = 2;
    const sdt = dt / sub;
    for (let k = 0; k < sub; k++) {
      for (let i = 0; i < n; i++) {
        const before = s.vx[i] ?? 0;
        if (i !== s.drag && !s.held) {
          const restoring = now > s.free;
          const stiff = restoring ? 130 : 0;
          const damp = restoring ? 2 * Math.sqrt(130) * 0.86 : 3.2;
          const ax = -stiff * ((s.x[i] ?? 0) - (s.tx[i] ?? 0)) - damp * before;
          s.vx[i] = before + ax * sdt;
          s.x[i] = (s.x[i] ?? 0) + (s.vx[i] ?? 0) * sdt;
        }
        const accel = ((s.vx[i] ?? 0) - before) / sdt;
        const ta = -150 * ((s.turn[i] ?? 0) - (s.tturn[i] ?? 0)) - 2 * Math.sqrt(150) * 0.78 * (s.vturn[i] ?? 0);
        s.vturn[i] = (s.vturn[i] ?? 0) + ta * sdt;
        s.turn[i] = (s.turn[i] ?? 0) + (s.vturn[i] ?? 0) * sdt;
        const sa = -24 * (s.swing[i] ?? 0) - 2.1 * (s.vswing[i] ?? 0) - clamp(accel, -6000, 6000) * 0.0045;
        s.vswing[i] = (s.vswing[i] ?? 0) + sa * sdt;
        s.swing[i] = clamp((s.swing[i] ?? 0) + (s.vswing[i] ?? 0) * sdt, -12, 12);
        s.lift[i] = (s.lift[i] ?? 0) + ((i === s.drag && moveRef.current ? 1 : 0) - (s.lift[i] ?? 0)) * Math.min(1, sdt * 18);
      }
      for (let pass = 0; pass < 2; pass++) {
        for (let i = 0; i < n - 1; i++) {
          const a = s.x[i] ?? 0;
          const b = s.x[i + 1] ?? 0;
          const minGap = (footprint(h, s.turn[i] ?? REST, live.current.sideWidths[i]) + footprint(h, s.turn[i + 1] ?? REST, live.current.sideWidths[i + 1])) / 2 + h * 0.012;
          const overlap = minGap - (b - a);
          if (overlap <= 0 || (moveRef.current && (i === s.drag || i + 1 === s.drag))) continue; // a lifted piece passes over the others
          if (i === s.drag) s.x[i + 1] = b + overlap;
          else if (i + 1 === s.drag) s.x[i] = a - overlap;
          else { s.x[i] = a - overlap / 2; s.x[i + 1] = b + overlap / 2; }
          const va = s.vx[i] ?? 0;
          const vb = s.vx[i + 1] ?? 0;
          if (va > vb) {
            const shared = (va + vb) / 2;
            if (i !== s.drag) s.vx[i] = shared;
            if (i + 1 !== s.drag) s.vx[i + 1] = shared;
          }
        }
      }
      if (!carousel && n > 0) {
        const edge = h * 0.06;
        const first = edge + footprint(h, s.turn[0] ?? REST, live.current.sideWidths[0]) / 2;
        const last = width - edge - footprint(h, s.turn[n - 1] ?? REST, live.current.sideWidths[n - 1]) / 2;
        if ((s.x[0] ?? 0) < first) { s.x[0] = first; s.vx[0] = Math.abs(s.vx[0] ?? 0) * 0.3; }
        if ((s.x[n - 1] ?? 0) > last) { s.x[n - 1] = last; s.vx[n - 1] = -Math.abs(s.vx[n - 1] ?? 0) * 0.3; }
      }
    }
    for (let i = 0; i < n; i++) {
      paint(i);
      // the swing stops where it can no longer be seen (0.15° is under a pixel at the hem): the long tail kept the loop going ~6 s
      if (Math.abs((s.vx[i] ?? 0)) > 0.4 || (now > s.free && Math.abs((s.x[i] ?? 0) - (s.tx[i] ?? 0)) > 0.25) || Math.abs((s.turn[i] ?? 0) - (s.tturn[i] ?? 0)) > 0.05 || Math.abs(s.vturn[i] ?? 0) > 0.05 || Math.abs(s.swing[i] ?? 0) > 0.15 || Math.abs(s.vswing[i] ?? 0) > 1.5 || Math.abs((s.lift[i] ?? 0) - (i === s.drag && moveRef.current ? 1 : 0)) > 0.01) busy = true;
    }
    if (s.drag >= 0 || now < s.free) busy = true;
    if (busy) s.raf = requestAnimationFrame(step);
    else {
      s.raf = 0; s.last = 0;
      // the swing is left where it is (under 0.15°), not snapped upright
      for (let i = 0; i < n; i++) { if (now > s.free) s.x[i] = s.tx[i] ?? 0; s.vswing[i] = 0; s.lift[i] = 0; paint(i); }
    }
  }, [paint]);

  const kick = React.useCallback(() => {
    const s = sim.current;
    if (live.current.reduced) {
      for (let i = 0; i < live.current.count; i++) { s.x[i] = s.tx[i] ?? 0; s.turn[i] = s.tturn[i] ?? REST; s.vx[i] = 0; s.vturn[i] = 0; s.swing[i] = 0; s.vswing[i] = 0; paint(i); }
      return;
    }
    if (!s.raf) { s.last = 0; s.raf = requestAnimationFrame(step); }
  }, [paint, step]);

  const impulse = React.useCallback((i: number, amount: number) => {
    const s = sim.current;
    if (live.current.reduced || i < 0 || i >= live.current.count) return;
    s.vswing[i] = (s.vswing[i] ?? 0) + amount;
    kick();
  }, [kick]);

  React.useLayoutEffect(() => {
    if (!size.width) return;
    const s = sim.current;
    const fresh = s.x.length !== count;
    retarget();
    for (let i = 0; i < count; i++) {
      if (fresh || reduced) {
        s.x[i] = s.tx[i] ?? 0; s.vx[i] = 0; s.px[i] = 0;
        s.turn[i] = s.tturn[i] ?? REST; s.vturn[i] = 0;
        s.swing[i] = s.swing[i] ?? 0; s.vswing[i] = s.vswing[i] ?? 0;
      }
    }
    if (fresh) { s.x.length = count; for (let i = 0; i < count; i++) paint(i); }
    kick();
  }, [size, active, count, reduced, sideWidths, retarget, paint, kick]);

  const brushed = React.useRef(false);
  React.useEffect(() => {
    if (!size.width || brushed.current || reduced) return;
    brushed.current = true;
    if (brushKey && BRUSHED.has(brushKey)) return; // coming back to the Wardrobe doesn't replay it
    if (brushKey) BRUSHED.add(brushKey);
    const timers = items.map((_, i) => window.setTimeout(() => impulse(i, 46 - i * 2.5), 120 + i * 55));
    return () => timers.forEach((t) => window.clearTimeout(t));
  }, [size.width, reduced, items, impulse, brushKey]);

  React.useEffect(() => () => { cancelAnimationFrame(sim.current.raf); sim.current.raf = 0; window.clearTimeout(hold.current); }, []);

  React.useLayoutEffect(() => {
    if (openIndex !== null || lifted !== null || returnFocus.current === null) return;
    const index = returnFocus.current;
    returnFocus.current = null;
    slots.current[index]?.focus({ preventScroll: true });
  }, [openIndex, lifted]);

  const choose = React.useCallback((index: number | null) => {
    setActive((old) => {
      if (old === index) return old;
      if (index !== null) { impulse(index - 1, -30); impulse(index + 1, 30); }
      if (old !== null && old !== index) { impulse(old - 1, 14); impulse(old + 1, -14); }
      if (index !== null) live.current.carouselIndex = index;
      return index;
    });
  }, [impulse]);

  const stop = React.useCallback(() => setPlaying(false), []);

  // a piece just added turns to the front, once
  const presented = React.useRef<string | null>(null);
  React.useEffect(() => {
    if (!show || presented.current === show || !size.width) return;
    const i = items.findIndex((g) => g.id === show);
    if (i < 0) return;
    presented.current = show;
    stop();
    choose(i);
  }, [show, items, size.width, stop, choose]);

  React.useEffect(() => {
    if (!playing || reduced || openIndex !== null || count === 0 || !size.width) return;
    const first = window.setTimeout(function advance() {
      const current = live.current.active;
      choose(current === null ? 0 : (current + 1) % live.current.count);
      timer = window.setTimeout(advance, interval);
    }, active === null ? 1100 : interval);
    let timer = first;
    return () => window.clearTimeout(timer);
  }, [playing, reduced, openIndex, count, interval, size.width, choose, active]);

  const open = React.useCallback((index: number) => {
    stop();
    setActive(index);
    setOpenIndex(index);
    onOpenChange?.(index);
  }, [onOpenChange, stop]);

  const close = React.useCallback(() => {
    setOpenIndex(null);
    onOpenChange?.(null);
  }, [onOpenChange]);

  // Detail view moved to another piece: keep the rail in step behind it, so closing
  // flies the piece back to its own hanger.
  const navigate = React.useCallback((index: number) => {
    choose(index);
    setOpenIndex(index);
    setLifted(index);
    onOpenChange?.(index);
  }, [choose, onOpenChange]);

  /** Lift piece i off the rail (phones: after a long press; desktop: as soon as it is dragged). */
  const liftPiece = (i: number, clientX: number) => {
    const stage = stageRef.current;
    const s = sim.current;
    if (!stage) return;
    window.clearTimeout(hold.current);
    s.drag = i;
    s.grab = clientX - stage.getBoundingClientRect().left - (s.x[i] ?? 0);
    if (live.current.size.carousel) frozen.current = live.current.active ?? live.current.carouselIndex;
    kick();
  };

  /** Carry the lifted piece to x; past the midpoint to a neighbour it swaps places with it (the parent reorders). */
  const carry = (x: number) => {
    const s = sim.current;
    const move = moveRef.current;
    if (!move || s.drag < 0) return;
    s.x[s.drag] = x;
    const slack = footprint(live.current.size.h, REST) * 0.25;
    for (let guard = 0; guard < 20; guard++) {
      const d = s.drag;
      const dx = s.x[d] ?? 0;
      const to = d < live.current.count - 1 && dx > ((s.tx[d] ?? 0) + (s.tx[d + 1] ?? 0)) / 2 + slack ? d + 1 : d > 0 && dx < ((s.tx[d] ?? 0) + (s.tx[d - 1] ?? 0)) / 2 - slack ? d - 1 : d;
      if (to === d) break;
      const lists = [s.x, s.vx, s.px, s.turn, s.vturn, s.swing, s.vswing, s.lift, slots.current, swings.current, turns.current, sides.current, drapes.current, shades.current, shadows.current, grounds.current] as unknown[][];
      for (const list of lists) { const t = list[d]; list[d] = list[to]; list[to] = t; }
      const sw = [...live.current.sideWidths];
      [sw[d], sw[to]] = [sw[to] as number, sw[d] as number];
      live.current.sideWidths = sw;
      const was = live.current.active;
      if (was === d || was === to) { const next = was === d ? to : d; live.current.active = next; setActive(next); }
      s.drag = to;
      retarget();
      move(d, to);
    }
    kick();
  };

  const dropPiece = () => {
    const s = sim.current;
    if (s.drag < 0) return;
    const d = s.drag;
    s.drag = -1;
    if (frozen.current !== null) {
      frozen.current = null;
      live.current.carouselIndex = d; // the carried piece comes round to face you
      live.current.active = d;
      setActive(d);
    }
    retarget();
    kick();
  };

  function nearest(clientX: number, clientY: number) {
    const stage = stageRef.current;
    if (!stage) return null;
    const box = stage.getBoundingClientRect();
    const x = clientX - box.left;
    const y = clientY - box.top;
    const { h } = live.current.size;
    if (y < 0 || y > h + 46) return null;
    const s = sim.current;
    let best = null as number | null;
    let distance = Infinity;
    for (let i = 0; i < live.current.count; i++) {
      const half = footprint(h, s.turn[i] ?? REST, live.current.sideWidths[i]) / 2 + 4;
      const d = Math.abs(x - (s.x[i] ?? 0));
      if (d < half && d < distance) { best = i; distance = d; }
    }
    return best;
  }

  const onPointerMove = (event: React.PointerEvent) => {
    const p = pointer.current;
    const s = sim.current;
    const stage = stageRef.current;
    if (p.id === event.pointerId && stage) {
      const dx = event.clientX - p.x;
      const now = performance.now();
      if (!p.moved && Math.abs(dx) > 6 && Math.abs(dx) > Math.abs(event.clientY - p.y)) {
        p.moved = true;
        stop();
        if (stage.isConnected) stage.setPointerCapture(event.pointerId);
        if (!live.current.size.carousel && p.index >= 0) {
          if (moveRef.current) liftPiece(p.index, p.x); // from where it was pressed: a fast drag loses nothing
          else {
            s.drag = p.index;
            s.grab = (event.clientX - stage.getBoundingClientRect().left) - (s.x[p.index] ?? 0);
          }
        }
      }
      else if (!p.moved && Math.hypot(dx, event.clientY - p.y) > 10) window.clearTimeout(hold.current); // scrolling, not holding
      if (p.moved) {
        const v = (event.clientX - p.lastX) / Math.max(1, now - p.lastT);
        p.v = p.v * 0.6 + v * 0.4;
        p.lastX = event.clientX; p.lastT = now;
        if (s.drag >= 0) {
          const x = event.clientX - stage.getBoundingClientRect().left - s.grab;
          s.vx[s.drag] = p.v * 1000;
          if (moveRef.current) carry(x);
          else {
            s.x[s.drag] = x;
            s.free = now + 900;
            kick();
          }
        } else if (live.current.size.carousel) {
          // the rail stays under the finger, at its speed (a spring chasing it trailed 0.15 s behind)
          p.swipe = dx;
          s.held = true;
          retarget();
          const nv = p.v * 1000;
          for (let i = 0; i < live.current.count; i++) {
            // the sway step() gives a change of speed, with its cap on acceleration (6000 px/s², a frame at a time)
            s.vswing[i] = (s.vswing[i] ?? 0) - clamp(nv - (s.vx[i] ?? 0), -100, 100) * 0.0045;
            s.vx[i] = nv;
            s.x[i] = s.tx[i] ?? 0;
          }
          kick();
        }
      }
      return;
    }
    if (event.pointerType !== "mouse" || live.current.size.carousel || live.current.openIndex !== null) return;
    const hit = nearest(event.clientX, event.clientY);
    const current = live.current.active;
    if (current !== null && hit !== current) {
      const box = stage?.getBoundingClientRect();
      const keep = box ? Math.abs(event.clientX - box.left - (s.x[current] ?? 0)) < footprint(live.current.size.h, 0) / 2 + 14 : false;
      if (keep && (hit === null || Math.abs(event.clientY - (box?.top ?? 0)) < live.current.size.h + 40)) return;
    }
    if (hit !== null) { stop(); choose(hit); }
  };

  const onPointerDown = (event: React.PointerEvent) => {
    if (event.button !== 0) return;
    const hit = nearest(event.clientX, event.clientY);
    const now = performance.now();
    pendingOpen.current = -1;
    pointer.current = { id: event.pointerId, index: hit ?? -1, x: event.clientX, y: event.clientY, t: now, moved: false, kind: event.pointerType, swipe: 0, lastX: event.clientX, lastT: now, v: 0 };
    window.clearTimeout(hold.current);
    if (moveRef.current && hit !== null && event.pointerType !== "mouse" && live.current.size.carousel) {
      const id = event.pointerId;
      hold.current = window.setTimeout(() => {
        const p = pointer.current;
        const stage = stageRef.current;
        if (p.id !== id || p.moved || !stage?.isConnected) return;
        p.moved = true;
        stop();
        stage.setPointerCapture(id);
        liftPiece(hit, p.x);
        navigator.vibrate?.(15);
      }, 420);
    }
  };

  const finishPointer = (event: React.PointerEvent, cancelled: boolean) => {
    const p = pointer.current;
    if (p.id !== event.pointerId) return;
    const s = sim.current;
    s.held = false; // the finger lets go of the carousel (even if the rail changed mode meanwhile)
    const stage = stageRef.current;
    if (stage?.hasPointerCapture(event.pointerId)) stage.releasePointerCapture(event.pointerId);
    pointer.current = { ...p, id: -1 };
    window.clearTimeout(hold.current);
    if (s.drag >= 0) {
      if (moveRef.current) { dropPiece(); return; }
      s.drag = -1;
      s.free = performance.now() + 700;
      kick();
      return;
    }
    if (p.moved && live.current.size.carousel) {
      const dx = event.clientX - p.x;
      const current = live.current.active ?? live.current.carouselIndex;
      const step = Math.abs(dx) > 40 || Math.abs(p.v) > 0.45 ? (dx < 0 ? 1 : -1) : 0;
      const next = clamp(current + step, 0, live.current.count - 1);
      const v = performance.now() - p.lastT < 80 ? p.v * 1000 : 0; // a finger that stopped before it let go hands over no speed
      pointer.current.swipe = 0;
      for (let i = 0; i < live.current.count; i++) s.vx[i] = v; // the spring carries on from the finger's speed
      retarget(); // also when the front stays the same: the swipe's offset must go
      choose(next);
      for (let i = next - 2; i <= next + 2; i++) impulse(i, clamp(-p.v * 22, -30, 30)); // only the pieces in view
      kick();
      return;
    }
    // a press that slid away (up or down the page: the browser mostly cancels those itself) is not a tap (rail.dart _onUp)
    if (cancelled || p.moved || p.index < 0 || Math.hypot(event.clientX - p.x, event.clientY - p.y) > 10) return;
    stop();
    const touch = p.kind !== "mouse";
    if (touch && live.current.active !== p.index) choose(p.index);
    else pendingOpen.current = p.index;
  };

  const onKeyDown = (event: React.KeyboardEvent) => {
    const keys = ["ArrowRight", "ArrowLeft", "Home", "End"];
    if (!keys.includes(event.key)) return;
    event.preventDefault();
    stop();
    const from = active ?? focusIndex;
    const next = event.key === "Home" ? 0 : event.key === "End" ? count - 1 : clamp(from + (event.key === "ArrowRight" ? 1 : -1), 0, count - 1);
    setFocusIndex(next);
    choose(next);
    slots.current[next]?.focus({ preventScroll: true });
  };

  const current = active === null ? null : items[active];
  const h = size.h;
  const boxW = h * ASPECT;
  const railY = Math.round(h * 0.07) + 10;
  const railR = Math.max(3, Math.round((RAIL_R / VB_H) * h * 10) / 10);
  const bottom = count ? Math.max(...items.map((item) => (item.image ? VB_H : SIDE[item.kind ?? "tee"].hem + 8))) / VB_H : 1;

  return (
    <section
      {...rest}
      data-slot="clothing-rail-hero"
      data-mode={size.carousel ? "carousel" : "rail"}
      data-active={active ?? ""}
      aria-roledescription="clothing rail"
      className={`relative isolate w-full overflow-hidden bg-background text-foreground ${className ?? ""}`}
    >
      <Defs uid={uid} />
      <div aria-hidden="true" className="pointer-events-none absolute inset-0 -z-10" style={{ background: "radial-gradient(120% 70% at 18% 0%, color-mix(in oklab, var(--color-foreground) 7%, transparent), transparent 62%), linear-gradient(to bottom, transparent 55%, color-mix(in oklab, var(--color-foreground) 5%, transparent))" }} />
      {top}
      {(eyebrow || heading) && (
        <header className="relative z-10 flex flex-col items-center gap-2 px-6 pt-5 text-center">
          {eyebrow && <p className="text-[11px] font-medium uppercase tracking-[0.28em] text-muted-foreground">{eyebrow}</p>}
          {heading && <h2 className="text-balance text-2xl font-medium tracking-tight sm:text-3xl">{heading}</h2>}
        </header>
      )}

      <div
        ref={stageRef}
        data-stage
        role="group"
        aria-label={heading ?? "Clothing rail"}
        className="relative mt-5 w-full touch-pan-y select-none"
        style={{ height: Math.round(railY + h * bottom + h * 0.05 + 12), overflowX: "clip" }}
        onPointerMove={onPointerMove}
        onPointerDown={onPointerDown}
        onPointerUp={(event) => finishPointer(event, false)}
        onPointerCancel={(event) => finishPointer(event, true)}
        onPointerLeave={(event) => { if (event.pointerType === "mouse" && pointer.current.id < 0 && !size.carousel && !document.activeElement?.matches("[data-garment]:focus-visible")) choose(null); }}
        onKeyDown={onKeyDown}
      >
        <div aria-hidden="true" data-rail className="pointer-events-none absolute inset-x-0 z-0" style={{ top: railY - railR, height: railR * 2 }}>
          <div className="absolute inset-x-0 h-3 rounded-full bg-foreground/10 blur-[5px]" style={{ top: railR * 2 + 1 }} />
          <div className="absolute inset-0 rounded-full" style={{ background: "linear-gradient(to bottom, color-mix(in oklab, var(--color-muted-foreground) 35%, white) 0%, white 18%, color-mix(in oklab, var(--color-muted-foreground) 70%, white) 38%, var(--color-muted-foreground) 62%, color-mix(in oklab, var(--color-muted-foreground) 55%, black) 100%)", boxShadow: "0 1px 0 color-mix(in oklab, var(--color-foreground) 18%, transparent)" }} />
          <div className="absolute inset-0 rounded-full opacity-40 mix-blend-overlay" style={{ background: "repeating-linear-gradient(90deg, transparent 0 2px, color-mix(in oklab, white 40%, transparent) 2px 3px, transparent 3px 7px)" }} />
          {[0, 1].map((side) => (
            <div key={side} className="absolute top-1/2 h-7 w-4 -translate-y-1/2 rounded-[3px]" style={{ [side ? "right" : "left"]: 6, background: "linear-gradient(to right, color-mix(in oklab, var(--color-muted-foreground) 60%, white), var(--color-muted-foreground) 55%, color-mix(in oklab, var(--color-muted-foreground) 60%, black))", boxShadow: "0 3px 6px color-mix(in oklab, var(--color-foreground) 18%, transparent)" }}>
              <span className="absolute left-1/2 top-1 size-1 -translate-x-1/2 rounded-full bg-foreground/35" />
              <span className="absolute bottom-1 left-1/2 size-1 -translate-x-1/2 rounded-full bg-foreground/35" />
            </div>
          ))}
        </div>

        {/* the shadows, under all the pieces: in its piece's own box the front piece's shadow (drawn over the others, so it
            stands before them) darkened its neighbour while it turned. The same boxes as the pieces' below. */}
        {items.map((item, i) => {
          const mask = item.image ? `url("${short(item.image)}")` : silhouetteMask(item.kind ?? "tee", "front");
          const cut = item.cutout && item.image ? cutBox(onHanger(item, tops)) : undefined;
          return (
            <div
              key={item.id}
              ref={(node) => { grounds.current[i] = node; }}
              aria-hidden="true"
              data-shadow={i}
              className="pointer-events-none absolute left-0 z-[5]"
              style={{ top: railY - (HOOK_TOP / VB_H) * h, width: boxW, height: h, visibility: lifted === i || !size.width ? "hidden" : undefined, transform: `translate3d(${((sim.current.x[i] ?? 0) - boxW / 2).toFixed(2)}px,${(-(sim.current.lift[i] ?? 0) * h * 0.04).toFixed(2)}px,0)` }}
            >
              <span className="absolute inset-0" style={{ transformOrigin: `50% ${(HOOK_TOP / VB_H) * 100}%`, willChange: "transform" }}>
                <span className="absolute inset-0" style={{ filter: `blur(${Math.max(3, h * 0.022).toFixed(1)}px)` }}>
                  <span ref={(node) => { shadows.current[i] = node; }} className={`absolute block bg-black opacity-[0.16] dark:opacity-60 ${cut ? "" : item.image && hanger !== "none" ? "inset-x-0 bottom-0 top-[8%]" : "inset-0"}`} style={{ ...cut, WebkitMask: `${mask} top center / contain no-repeat`, mask: `${mask} top center / contain no-repeat` }} />
                </span>
              </span>
            </div>
          );
        })}

        {items.map((item, i) => {
          const kind = item.kind ?? "tee";
          const color = item.color ?? "var(--color-muted-foreground)";
          const trim = item.trim ?? mix(color, -0.12);
          const turned = active === i;
          const photoBox = hanger === "none" ? "inset-0" : "inset-x-0 bottom-0 top-[8%]";
          const cut = item.cutout && item.image ? cutBox(onHanger(item, tops)) : undefined; // its masks stand where the cut-out does
          return (
            <button
              key={item.id}
              ref={(node) => { slots.current[i] = node; }}
              type="button"
              data-garment={i}
              data-front={turned || undefined}
              tabIndex={i === (active ?? Math.min(focusIndex, count - 1)) ? 0 : -1}
              aria-label={item.name}
              aria-describedby={`${uid}-caption`}
              aria-pressed={turned}
              className="absolute left-0 cursor-pointer rounded-xl outline-none focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-ring"
              style={{ top: railY - (HOOK_TOP / VB_H) * h, width: boxW, height: h, zIndex: turned ? 30 : 10 + i, visibility: lifted === i || !size.width ? "hidden" : undefined, transform: `translate3d(${((sim.current.x[i] ?? 0) - boxW / 2).toFixed(2)}px,${(-(sim.current.lift[i] ?? 0) * h * 0.04).toFixed(2)}px,0)` }}
              onFocus={() => { setFocusIndex(i); if (pointer.current.id < 0) { stop(); choose(i); } }}
              onClick={(event) => { const pending = pendingOpen.current; pendingOpen.current = -1; if (event.detail === 0 || pending === i) open(i); }}
            >
              <span ref={(node) => { swings.current[i] = node; }} className="absolute inset-0" style={{ transformOrigin: `50% ${(HOOK_TOP / VB_H) * 100}%`, willChange: "transform" }}>
                {(item.sideImage || !item.image) && (
                  <span ref={(node) => { sides.current[i] = node; }} data-face="side" className="absolute inset-0" style={{ transform: `perspective(${PERSPECTIVE}px) rotateY(0deg)` }}>
                    <SideHanger uid={uid} material={hanger} />
                    {item.sideImage && cut ? <HungCutout uid={uid} src={short(item.sideImage)} alt="" onBar={onHanger(item, tops)} face="side" /> : item.sideImage ? <Photo src={short(item.sideImage)} alt="" full={hanger === "none"} /> : <SideArt uid={uid} kind={kind} color={color} trim={trim} />}
                  </span>
                )}
                <span ref={(node) => { turns.current[i] = node; }} data-turn className="absolute inset-0 rounded-lg [transform-style:preserve-3d]" style={{ transform: `perspective(${PERSPECTIVE}px) rotateY(${REST}deg)`, opacity: item.image && !item.sideImage ? 1 : 0 }}>
                  {(["front", "back"] as const).map((side) => (
                    <span key={side} data-face={side} className="absolute inset-0 [backface-visibility:hidden]" style={{ transform: side === "back" ? "rotateY(180deg)" : undefined, ["--garment-color" as string]: color, ["--garment-under" as string]: mix(color, -0.42) }}>
                      <Hanger uid={uid} side={side} kind={item.image ? null : kind} material={hanger} />
                      <span ref={side === "front" ? (node) => { drapes.current[i] = node; } : undefined} data-drape className="absolute inset-0 origin-top [transform:skewX(var(--drape,0deg))]" style={side === "back" ? { transform: "skewX(calc(var(--drape, 0deg) * -1))" } : undefined}>
                        {cut && item.image
                          ? <HungCutout uid={uid} src={short((side === "back" ? item.backImage : undefined) ?? item.image)} alt="" onBar={onHanger(item, tops)} face={side} own={side === "front" || !!item.backImage} />
                          : item.image
                          ? <Photo src={short((side === "back" ? item.backImage : undefined) ?? item.image)} alt="" full={hanger === "none"} />
                          : <Fabric uid={uid} kind={kind} side={side} color={color} trim={trim} />}
                        <span ref={side === "front" ? (node) => { shades.current[i] = node; } : undefined} className={`pointer-events-none absolute bg-black ${cut ? "" : item.image ? photoBox : "inset-0"}`} style={{ ...cut, opacity: "var(--shade, 0.2)", WebkitMask: `${item.image ? `url("${short((side === "back" ? item.backImage : undefined) ?? item.image)}")` : silhouetteMask(kind, side)} top center / contain no-repeat`, mask: `${item.image ? `url("${short((side === "back" ? item.backImage : undefined) ?? item.image)}")` : silhouetteMask(kind, side)} top center / contain no-repeat` }} />
                      </span>
                    </span>
                  ))}
                </span>
              </span>
            </button>
          );
        })}
      </div>

      {size.carousel && count > 1 && (
        <div className="relative z-10 mt-1 flex h-1.5 justify-center gap-1.5 [contain:size_layout]" role="group" aria-label={labels.show}>
          {items.map((item, i) => (
            <button key={item.id} type="button" aria-label={`${labels.show} ${item.name}`} aria-current={carouselIndex === i} onClick={() => { stop(); choose(i); }} className={`h-1.5 rounded-full outline-none transition-[width,background-color] duration-300 focus-visible:ring-2 focus-visible:ring-ring ${carouselIndex === i ? "w-6 bg-foreground" : "w-1.5 bg-foreground/25 hover:bg-foreground/45"}`} />
          ))}
        </div>
      )}

      <div className="relative z-10 flex flex-col items-center gap-4 px-6 pb-8 pt-4 text-center">
        <div id={`${uid}-caption`} aria-live="polite" className="min-h-[4.75rem]">
          <p key={current?.id ?? "caption"} className={`animate-in fade-in text-sm font-medium [animation-duration:300ms] motion-reduce:animate-none ${current ? "truncate" : ""}`}>{current ? current.name : caption}</p>
          {current?.description && <p key={`${current.id}-d`} className="mx-auto mt-1 line-clamp-2 max-w-[42ch] text-[13px] leading-relaxed text-muted-foreground">{current.description}</p>}
        </div>
        {action}
      </div>

      {openIndex !== null && items[openIndex] && (
        <Detail
          uid={uid}
          item={items[openIndex]}
          index={openIndex}
          total={count}
          hanger={hanger}
          labels={labels}
          reduced={reduced}
          source={() => turns.current[openIndex]?.getBoundingClientRect() ?? null}
          onLift={(lift) => setLifted(lift ? openIndex : null)}
          onPrev={openIndex > 0 ? () => navigate(openIndex - 1) : undefined}
          onNext={openIndex < count - 1 ? () => navigate(openIndex + 1) : undefined}
          actions={actions}
          tops={tops}
          onClose={() => { const index = openIndex; returnFocus.current = index; close(); impulse(index, (index % 2 ? 1 : -1) * 44); }}
          onRemove={onRemove ? () => {
            const index = openIndex;
            const s = sim.current;
            for (const list of [s.x, s.vx, s.tx, s.px, s.turn, s.vturn, s.tturn, s.swing, s.vswing, s.lift]) list.splice(index, 1);
            setOpenIndex(null);
            setActive(null);
            setFocusIndex(0);
            live.current.carouselIndex = 0;
            onOpenChange?.(null);
            onRemove(index);
          } : undefined}
        />
      )}
    </section>
  );
}

/** A piece's page on its own, without a rail behind it (from the chair, the wash or a search). */
export function PieceDialog({ item, onClose, onRemove, actions, tops = false }: { item: RailGarment; onClose: () => void; onRemove?: () => void; actions?: PieceActions; tops?: boolean }) {
  const uid = React.useId().replace(/[^a-zA-Z0-9_-]/g, "");
  const [reduced, setReduced] = React.useState(false);
  React.useEffect(() => setReduced(window.matchMedia("(prefers-reduced-motion: reduce)").matches), []);
  return (
    <>
      <Defs uid={uid} />
      <Detail uid={uid} item={item} index={0} total={1} hanger="none" labels={DEFAULT_LABELS} reduced={reduced} source={() => null} onLift={() => {}} onClose={onClose} onRemove={onRemove} actions={actions} tops={tops} />
    </>
  );
}

function Detail({ uid, item, index, total, hanger, labels, reduced, source, onLift, onClose, onRemove, onPrev, onNext, actions, tops = false }: {
  uid: string;
  item: RailGarment;
  index: number;
  total: number;
  hanger: "wood" | "matte" | "none";
  labels: ClothingRailHeroLabels;
  reduced: boolean;
  source: () => DOMRect | null;
  onLift: (lifted: boolean) => void;
  onClose: () => void;
  onRemove?: () => void;
  /** Absent at the first / last piece. */
  onPrev?: () => void;
  onNext?: () => void;
  actions?: PieceActions;
  /** It hangs on the tops' rail (see onHanger). */
  tops?: boolean;
}) {
  const dialogRef = React.useRef(null as HTMLDivElement | null);
  const figureRef = React.useRef(null as HTMLDivElement | null);
  const slideRef = React.useRef(null as HTMLDivElement | null);
  const spinRef = React.useRef(null as HTMLDivElement | null);
  const closeRef = React.useRef(null as HTMLButtonElement | null);
  const sourceRef = React.useRef(source);
  const onLiftRef = React.useRef(onLift);
  sourceRef.current = source;
  onLiftRef.current = onLift;
  const dirRef = React.useRef(0);
  const [side, setSide] = React.useState("front" as "front" | "back");
  const [shown, setShown] = React.useState(false);
  // how far it is turned: carried by a drag, then by its own speed, to a target, or round and round
  const angle = React.useRef({ value: 0, target: null as number | null, velocity: 0, auto: false, raf: 0, last: 0, dragging: false, moved: false, startX: 0, startAngle: 0, lastX: 0, lastT: 0 });
  const closing = React.useRef(false);
  const [auto, setAuto] = React.useState(false);
  const { standing, hang, w: picW, h: picH } = spinPictures(item, tops), lying = picW > picH; // a shoe: wider than it is tall
  const body = useSpinBody(item, tops);
  const bodyRef = React.useRef(body);
  bodyRef.current = body;
  // a cut-out's hanger is drawn flat on the canvas but in chrome on the page: it keeps the canvas, as before
  const standingRef = React.useRef(standing || !!hang);
  standingRef.current = standing || !!hang;
  const canvasRef = React.useRef(null as HTMLCanvasElement | null);
  const turnRef = React.useRef(null as HTMLDivElement | null);
  const knobRef = React.useRef(null as SVGCircleElement | null);
  const kind = item.kind ?? "tee";
  const color = item.color ?? "var(--color-muted-foreground)";
  const trim = item.trim ?? mix(color, -0.12);
  const titleId = `${uid}-detail-title`;

  /** Draw it as it is turned now: its body once built (and drawn), until then the flat front and back. */
  const show = React.useCallback(() => {
    const a = angle.current, facing = ((a.value % 360) + 360) % 360, made = bodyRef.current, canvas = canvasRef.current;
    // A top or trousers at rest straight front or back is its own picture, sharper than the body (451 × 700, drawn
    // larger on a phone): the body shows only while it is turned. Shoes and watches stand off the hanger, so always theirs.
    const flat = !standingRef.current && facing % 180 === 0 && !a.raf && !a.auto && !a.dragging;
    // the frame is drawn off the page's thread; drawn once at rest too, so it is ready the moment a turn starts
    if (made && canvas && (!flat || !spinShown(canvas, made))) paintSpin(canvas, made, facing, show);
    const turned = made && canvas && !flat ? spinShown(canvas, made) : false;
    if (canvas) canvas.style.visibility = turned ? "visible" : "";
    if (spinRef.current) {
      spinRef.current.style.transform = `rotateY(${a.value.toFixed(2)}deg)`;
      spinRef.current.style.visibility = turned ? "hidden" : "";
    }
    const r = (facing * Math.PI) / 180;
    knobRef.current?.setAttribute("cx", (100 + 92 * Math.sin(r)).toFixed(1));
    knobRef.current?.setAttribute("cy", (16 + 11 * Math.cos(r)).toFixed(1));
    turnRef.current?.setAttribute("aria-valuenow", String(Math.round(facing) % 360));
    setSide(facing > 90 && facing < 270 ? "back" : "front");
  }, []);

  const run = React.useCallback(() => {
    const a = angle.current;
    if (reduced) {
      if (a.target !== null) a.value = a.target;
      a.target = null;
      show();
      return;
    }
    const loop = (now: number) => {
      const dt = a.last ? Math.min(0.034, (now - a.last) / 1000) : 1 / 60;
      a.last = now;
      let still = false;
      if (a.auto) a.value += 72 * dt;
      else if (a.target !== null) {
        a.velocity += (-90 * (a.value - a.target) - 2 * Math.sqrt(90) * 0.82 * a.velocity) * dt;
        a.value += a.velocity * dt;
        if (Math.abs(a.value - a.target) < 0.05 && Math.abs(a.velocity) < 0.05) { a.value = a.target; a.target = null; still = true; }
      } else {
        a.velocity *= Math.exp(-2.4 * dt);
        a.value += a.velocity * dt;
        still = Math.abs(a.velocity) < 3;
      }
      if (still) { a.raf = 0; a.last = 0; a.velocity = 0; }
      show(); // after raf is cleared on the last frame: a turn that ends on a face shows its own picture
      if (!still) a.raf = requestAnimationFrame(loop);
    };
    if (!a.raf) { a.last = 0; a.raf = requestAnimationFrame(loop); }
  }, [reduced, show]);

  const halt = React.useCallback(() => {
    const a = angle.current;
    cancelAnimationFrame(a.raf);
    Object.assign(a, { raf: 0, last: 0, velocity: 0, target: null, auto: false });
    setAuto(false);
  }, []);

  const turnTo = React.useCallback((next: "front" | "back") => {
    const a = angle.current;
    halt();
    let to = Math.round(a.value / 360) * 360 + (next === "back" ? 180 : 0);
    if (Math.abs(to - a.value) > 180) to -= 360 * Math.sign(to - a.value);
    a.target = to;
    run();
  }, [halt, run]);

  /** The 360° button: round and round until it is touched or pressed again. */
  const spinRound = React.useCallback(() => {
    const a = angle.current, on = !a.auto;
    halt();
    if (reduced) { a.value += 45; show(); return; }
    if (!on) return;
    a.auto = true;
    setAuto(true);
    run();
  }, [halt, reduced, run, show]);

  // its body is ready: show that instead
  React.useEffect(() => { if (body) show(); }, [body, show]);

  // Lift off the rail once, on open. (Reads source/onLift through refs: the parent passes new
  // closures on every render, and re-running this would replay the lift on each navigation.)
  React.useLayoutEffect(() => {
    const figure = figureRef.current;
    const from = sourceRef.current();
    closeRef.current?.focus({ preventScroll: true });
    // a class, not an inline style: a Base UI dialog closing as this opens (a search) puts back the inline styles it found
    const root = document.documentElement;
    root.classList.add("piece-open");
    let animation = null as Animation | null;
    if (figure && from && !reduced && from.width > 0) {
      const to = figure.getBoundingClientRect();
      const scale = from.height / to.height;
      const dx = from.left + from.width / 2 - (to.left + to.width / 2);
      const dy = from.top - to.top;
      const lift = Math.min(90, Math.abs(dy) * 0.25 + 30);
      onLiftRef.current(true);
      animation = figure.animate([
        { transform: `translate(${dx}px, ${dy}px) scale(${scale})` },
        { transform: `translate(${dx * 0.4}px, ${dy * 0.4 - lift}px) scale(${(scale + 1) / 2 * 1.03}) rotate(${dx > 0 ? -2.5 : 2.5}deg)`, offset: 0.5 },
        { transform: "none" },
      ], { duration: 680, easing: "cubic-bezier(.22,.85,.3,1)" });
    }
    const raf = requestAnimationFrame(() => setShown(true));
    const spin = angle.current;
    return () => { cancelAnimationFrame(raf); animation?.cancel(); root.classList.remove("piece-open"); cancelAnimationFrame(spin.raf); onLiftRef.current(false); };
  }, [reduced]);

  // Another piece came into hand: face it front and slide it in from the side it came from.
  const shownId = React.useRef(item.id);
  React.useLayoutEffect(() => {
    if (shownId.current === item.id) return;
    shownId.current = item.id;
    const a = angle.current;
    cancelAnimationFrame(a.raf);
    Object.assign(a, { value: 0, target: null, velocity: 0, raf: 0, last: 0, auto: false });
    setAuto(false);
    show();
    if (!reduced) slideRef.current?.animate(
      [{ transform: `translateX(${dirRef.current * 45}%)`, opacity: 0 }, { transform: "none", opacity: 1 }],
      { duration: 340, easing: "cubic-bezier(.22,.85,.3,1)" },
    );
  }, [item.id, reduced, show]);

  const go = React.useCallback((dir: -1 | 1) => {
    const move = dir < 0 ? onPrev : onNext;
    if (!move) return;
    dirRef.current = dir;
    move();
  }, [onPrev, onNext]);

  const dismiss = React.useCallback(() => {
    if (closing.current) return;
    closing.current = true;
    setShown(false);
    const figure = figureRef.current;
    const to = source();
    if (!figure || !to || reduced || to.width === 0) { onClose(); return; }
    const from = figure.getBoundingClientRect();
    const scale = to.height / from.height;
    const dx = to.left + to.width / 2 - (from.left + from.width / 2);
    const dy = to.top - from.top;
    const animation = figure.animate([
      { transform: spinRef.current ? "none" : "none" },
      { transform: `translate(${dx * 0.6}px, ${dy * 0.6 - 30}px) scale(${(scale + 1) / 2})`, offset: 0.55 },
      { transform: `translate(${dx}px, ${dy}px) scale(${scale})` },
    ], { duration: 560, easing: "cubic-bezier(.45,0,.55,1)", fill: "forwards" });
    animation.onfinish = () => onClose();
  }, [source, reduced, onClose]);
  usePage(dismiss); // the browser's Back and the arrow put it back on the rail

  React.useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      const dialog = dialogRef.current, target = event.target as Element | null;
      if (!dialog || dialog.contains(target) || target?.closest?.('[role="dialog"]')) return;
      if (event.key === "Escape") { event.preventDefault(); dismiss(); }
      else if (event.key === "ArrowLeft" || event.key === "ArrowRight") go(event.key === "ArrowLeft" ? -1 : 1);
      else if (event.key === "Tab") { const first = dialog.querySelector("button"); if (first) { event.preventDefault(); first.focus(); } }
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [dismiss, go]);

  const onKeyDown = (event: React.KeyboardEvent) => {
    if (event.key === "Escape") { event.preventDefault(); dismiss(); return; }
    if (event.key === "ArrowLeft" || event.key === "ArrowRight") { event.preventDefault(); go(event.key === "ArrowLeft" ? -1 : 1); return; }
    if (event.key !== "Tab") return;
    const controls = [...(dialogRef.current?.querySelectorAll<HTMLButtonElement | HTMLAnchorElement>("button:enabled, a[href]") ?? [])];
    const first = controls[0];
    const last = controls.at(-1);
    if (!first || !last) return;
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  };

  const stage = (
    <div ref={figureRef} className="relative mx-auto aspect-[200/310] h-[min(56vh,520px,calc((100vw_-_8.5rem)_*_1.55))] max-h-full shrink-0 origin-top">
      <div aria-hidden="true" className={`absolute left-1/2 top-[-40vh] h-[40vh] w-[3px] -translate-x-1/2 rounded-full transition-opacity duration-200 ${standing && body ? "opacity-0" : ""}`} style={{ background: "linear-gradient(to right, color-mix(in oklab, var(--color-muted-foreground) 50%, white), var(--color-muted-foreground), color-mix(in oklab, var(--color-muted-foreground) 50%, black))", top: `calc(-40vh + ${(HOOK_TOP / VB_H) * 100}%)` }} />
      {/* Drag the piece to turn it all the way round (a real 360°); a tap turns it front/back. The arrows beside it change piece. */}
      <div
        ref={turnRef}
        role="slider"
        tabIndex={0}
        aria-label={`Turn ${item.name}`}
        aria-valuemin={0}
        aria-valuemax={359}
        aria-valuenow={0}
        aria-valuetext={side === "front" ? labels.front : labels.back}
        className="absolute inset-0 cursor-grab touch-pan-y select-none rounded-2xl outline-none focus-visible:ring-2 focus-visible:ring-ring active:cursor-grabbing"
        style={{ perspective: "1400px" }}
        onKeyDown={(event) => {
          if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return;
          event.preventDefault();
          event.stopPropagation(); // here the arrows turn it
          const to = Math.round(angle.current.value / 15) * 15 + (event.key === "ArrowRight" ? 15 : -15);
          halt();
          angle.current.value = to;
          show();
        }}
        onPointerDown={(event) => {
          const a = angle.current;
          halt();
          Object.assign(a, { dragging: true, moved: false, startX: event.clientX, startAngle: a.value, lastX: event.clientX, lastT: performance.now() });
          event.currentTarget.setPointerCapture(event.pointerId);
        }}
        onPointerMove={(event) => {
          const a = angle.current;
          if (!a.dragging) return;
          const dx = event.clientX - a.startX, now = performance.now();
          if (Math.abs(dx) > 6) a.moved = true;
          a.velocity = a.velocity * 0.6 + ((event.clientX - a.lastX) / Math.max(1, now - a.lastT)) * 600 * 0.4;
          a.lastX = event.clientX;
          a.lastT = now;
          a.value = a.startAngle + dx * 0.6;
          show();
        }}
        onPointerUp={() => {
          const a = angle.current;
          if (!a.dragging) return;
          a.dragging = false;
          if (!a.moved) turnTo(side === "front" ? "back" : "front");
          else if (performance.now() - a.lastT < 80) run(); // it keeps turning a little after you let go
          else show(); // came to rest where it was let go (perhaps on a face: then the sharp picture)
        }}
        onPointerCancel={() => { angle.current.dragging = false; show(); }}
      >
        <div ref={slideRef} className="absolute inset-0">
          {/* show() hides these while the body (the canvas) is shown */}
          <div ref={spinRef} className="absolute inset-0 [transform-style:preserve-3d]">
            {(["front", "back"] as const).map((face) => (
              <div key={face} className="absolute inset-0 [backface-visibility:hidden]" style={{ transform: face === "back" ? "rotateY(180deg)" : undefined, ["--garment-color" as string]: color, ["--garment-under" as string]: mix(color, -0.42) }}>
                {item.cutout && item.image ? (
                  <HungCutout uid={uid} src={short((face === "back" ? item.backImage : undefined) ?? item.image)} alt={face === "front" ? item.name : ""} onBar={onHanger(item, tops)} face={face} own={face === "front" || !!item.backImage} />
                ) : (
                  <>
                    <Hanger uid={uid} side={face} kind={item.image ? null : kind} material={hanger} />
                    {item.image
                      ? <Photo src={short((face === "back" ? item.backImage : undefined) ?? item.image)} alt={face === "front" ? item.name : ""} full={hanger === "none"} />
                      : <Fabric uid={uid} kind={kind} side={face} color={color} trim={trim} />}
                  </>
                )}
              </div>
            ))}
          </div>
          <canvas ref={canvasRef} aria-hidden="true" className={`invisible pointer-events-none absolute inset-0 size-full object-contain ${lying ? "scale-[1.35]" : standing ? "" : "object-top"}`} />
        </div>
        {/* which way it faces */}
        <svg aria-hidden="true" viewBox="0 0 200 32" className={`pointer-events-none absolute inset-x-[4%] text-foreground transition-opacity duration-300 ${lying ? "bottom-[21%]" : "bottom-[-2%]"} ${body ? "opacity-100" : "opacity-0"}`}>
          <ellipse cx="100" cy="16" rx="92" ry="11" fill="none" stroke="currentColor" strokeOpacity=".22" strokeWidth="1.2" strokeDasharray="2 4" />
          <circle ref={knobRef} cx="100" cy="27" r="4" fill="currentColor" />
        </svg>
      </div>
    </div>
  );

  // under the piece, so it never covers it
  const spinButton = (
    <button
      type="button"
      aria-label={labels.spin}
      aria-pressed={auto}
      title={labels.spin}
      onClick={spinRound}
      className={`relative z-10 flex h-11 items-center gap-1.5 rounded-full border px-3 text-[13px] font-semibold shadow-lg outline-none backdrop-blur-md transition-[opacity,background-color,color] duration-200 focus-visible:ring-2 focus-visible:ring-ring active:scale-95 motion-reduce:transition-none ${auto ? "border-foreground bg-foreground text-background" : "border-foreground/15 bg-background/80 text-foreground hover:bg-background"} ${shown ? "opacity-100" : "opacity-0"}`}
    >
      <Rotate3d aria-hidden="true" className="size-[18px]" />360°
    </button>
  );

  const arrow = (dir: -1 | 1) => (
    <button
      type="button"
      aria-label={(dir < 0 ? labels.prev : labels.next) ?? (dir < 0 ? "Previous piece" : "Next piece")}
      disabled={!(dir < 0 ? onPrev : onNext)}
      onClick={() => go(dir)}
      className={`relative z-10 inline-flex size-11 shrink-0 items-center justify-center rounded-full border border-foreground/15 text-foreground outline-none transition-[opacity,background-color] duration-300 hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring disabled:pointer-events-none disabled:opacity-25 motion-reduce:transition-none ${shown ? "opacity-100" : "opacity-0"}`}
    >
      {dir < 0 ? <ChevronLeft aria-hidden="true" className="size-5" /> : <ChevronRight aria-hidden="true" className="size-5" />}
    </button>
  );

  return createPortal(
    <div ref={dialogRef} role="dialog" aria-modal="true" aria-labelledby={titleId} tabIndex={-1} className="fixed inset-0 z-50 flex outline-none items-start justify-center overflow-y-auto p-6 text-foreground" onKeyDown={onKeyDown}>
      <div aria-hidden="true" className={`fixed inset-0 bg-background/95 transition-opacity duration-300 motion-reduce:transition-none ${shown ? "opacity-100" : "opacity-0"}`} onClick={dismiss} />
      <div className={`absolute left-2 top-2 z-10 transition-opacity duration-300 motion-reduce:transition-none ${shown ? "opacity-100" : "opacity-0"}`} style={{ marginTop: "env(safe-area-inset-top)" }}><BackArrow label="Back to the wardrobe" /></div>{/* "Back" here is the piece's other side */}
      <div className="absolute right-5 top-5 z-10 flex items-center gap-1">
        {onRemove && (
          <button type="button" onClick={onRemove} className={`inline-flex items-center gap-2 rounded-full px-3 py-1.5 text-xs font-medium tracking-wide text-red-600 outline-none transition-[opacity,color] duration-300 hover:text-red-500 focus-visible:ring-2 focus-visible:ring-ring motion-reduce:transition-none dark:text-red-400 ${shown ? "opacity-100" : "opacity-0"}`}>
            Remove
          </button>
        )}
        {actions && (
          <button type="button" onClick={async () => { if ((await actions.edit(item)) === "moved") dismiss(); }} className={`inline-flex items-center gap-2 rounded-full px-3 py-1.5 text-xs font-medium tracking-wide text-foreground outline-none transition-opacity duration-300 hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring motion-reduce:transition-none ${shown ? "opacity-100" : "opacity-0"}`}>
            <Pencil aria-hidden="true" className="size-3.5" /> Edit
          </button>
        )}
      <button ref={closeRef} type="button" onClick={dismiss} className={`inline-flex items-center gap-2 rounded-full px-3 py-1.5 text-xs font-medium tracking-wide text-muted-foreground outline-none transition-[opacity,color] duration-300 hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring motion-reduce:transition-none ${shown ? "opacity-100" : "opacity-0"}`}>
        {labels.close}
        <svg aria-hidden="true" viewBox="0 0 16 16" className="size-3.5" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round"><path d="M3 3l10 10M13 3L3 13" /></svg>
      </button>
      </div>
      <div className="relative my-auto grid w-full max-w-5xl items-center gap-10 pt-10 md:grid-cols-[minmax(0,1fr)_minmax(0,22rem)]">
        <div className="flex flex-col items-center gap-4">
          <div className="flex items-center justify-center gap-2 sm:gap-4">
            {arrow(-1)}
            {stage}
            {arrow(1)}
          </div>
          {spinButton}
        </div>
        <div className={`flex flex-col gap-4 text-center transition-[opacity,transform] delay-150 duration-500 motion-reduce:transition-none md:text-left ${shown ? "translate-y-0 opacity-100" : "translate-y-2 opacity-0"}`}>
          <div key={item.id} aria-live="polite" className="flex flex-col gap-4 animate-in fade-in [animation-duration:250ms] motion-reduce:animate-none">
            <p className="font-mono text-[11px] tracking-[0.2em] text-muted-foreground">{String(index + 1).padStart(2, "0")} / {String(total).padStart(2, "0")}</p>
            <h3 id={titleId} className="text-2xl font-medium tracking-tight sm:text-3xl">{item.name}</h3>
            {item.description && <p className="text-sm leading-relaxed text-muted-foreground">{item.description}</p>}
            {item.details && item.details.length > 0 && (
              <ul className="flex flex-wrap justify-center gap-2 md:justify-start">
                {item.details.map((detail) => <li key={detail} className="rounded-full border border-border px-3 py-1 text-xs text-muted-foreground">{detail}</li>)}
              </ul>
            )}
            <About item={item} />
          </div>
          <div role="group" aria-label={`${labels.front} / ${labels.back}`} className="mt-2 inline-flex justify-center gap-6 md:justify-start">
            {(["front", "back"] as const).map((face) => (
              <button key={face} type="button" aria-pressed={side === face} onClick={() => turnTo(face)} className={`relative pb-1.5 text-sm outline-none transition-colors focus-visible:ring-2 focus-visible:ring-ring ${side === face ? "text-foreground" : "text-muted-foreground hover:text-foreground"}`}>
                {face === "front" ? labels.front : labels.back}
                <span aria-hidden="true" className={`absolute inset-x-0 bottom-0 h-px origin-left bg-foreground transition-transform duration-300 motion-reduce:transition-none ${side === face ? "scale-x-100" : "scale-x-0"}`} />
              </button>
            ))}
          </div>
          <p className="text-xs text-muted-foreground">Drag the piece to turn it all the way round</p>
          {actions && (
            <>
              <button type="button" onClick={() => actions.style(item)} className="mt-1 inline-flex min-h-[46px] cursor-pointer items-center justify-center gap-2 rounded-full border border-foreground/20 px-5 text-sm font-medium outline-none hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring">
                <Layers aria-hidden="true" className="size-[18px]" /> What goes with this?
              </button>
              {actions.like && (
                <button type="button" onClick={() => actions.like!(item)} className="inline-flex min-h-[46px] cursor-pointer items-center justify-center gap-2 rounded-full border border-foreground/20 px-5 text-sm font-medium outline-none hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring">
                  <ImageIcon aria-hidden="true" className="size-[18px]" /> Find something like this
                </button>
              )}
              {item.status === "arriving" ? (
                <div className="flex flex-col gap-2">
                  <p className="text-[13px] text-muted-foreground">{STATUS_LABELS.arriving}</p>
                  <button type="button" onClick={() => { actions.setStatus(item, "available"); dialogRef.current?.focus(); }} className="inline-flex min-h-12 cursor-pointer items-center justify-center gap-2 rounded-full bg-foreground px-5 text-sm font-semibold text-background outline-none hover:opacity-90 focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2">
                    <Check aria-hidden="true" className="size-5" /> It’s here
                  </button>
                </div>
              ) : <div role="group" aria-label="Where it is" className="grid grid-cols-2 gap-2">
                {STATUSES.filter((s) => s !== "arriving").map((s) => {
                  const on = statusOf(item) === s;
                  return (
                    <button key={s} type="button" aria-pressed={on} onClick={() => { if (!on) actions.setStatus(item, s); }} className={`inline-flex min-h-11 cursor-pointer items-center justify-center gap-1.5 rounded-full border text-[13.5px] font-medium outline-none transition-colors focus-visible:ring-2 focus-visible:ring-ring ${on ? "border-foreground bg-foreground text-background" : "border-foreground/20 text-foreground/75 hover:text-foreground"}`}>
                      {on && <Check aria-hidden="true" className="size-4" />}{STATUS_LABELS[s]}
                    </button>
                  );
                })}
              </div>}
            </>
          )}
          {httpsLink(item.link) && (
            <a href={item.link} target="_blank" rel="noopener noreferrer" className="-mt-1 inline-flex min-h-12 items-center justify-center gap-1.5 self-center rounded-full px-4 text-sm font-medium outline-none hover:bg-foreground/5 focus-visible:ring-2 focus-visible:ring-ring">
              <ArrowUpRight aria-hidden="true" className="size-[17px]" /> View on store
            </a>
          )}
        </div>
      </div>
    </div>,
    document.body,
  );
}

export default ClothingRailHero;
