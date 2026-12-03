// The Ambara mark: cloth draped over a hanger. Same path as web/scripts/draw-logo.mjs (MARK, on a 64-unit square),
// app/lib/logo.dart and the app's launcher icon: change all four together.
const MARK = "M27 13a5 5 0 1 1 5 5v3M32 21L13 36H51ZM19 36Q17.5 43 15 50Q23.5 54 32 50Q40.5 46 49 50Q46.5 43 45 36";

/** The mark on its tile, as the app icon draws it; follows the theme (black tile by day, white by night). */
export function AmbaraTile({ size = 32 }: { size?: number }) {
  return (
    <svg aria-hidden="true" width={size} height={size} viewBox="0 0 64 64" className="shrink-0">
      <rect width="64" height="64" rx="15" className="fill-foreground" />
      <path d={MARK} transform="translate(0 2)" fill="none" className="stroke-background" strokeWidth="3.2" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}
