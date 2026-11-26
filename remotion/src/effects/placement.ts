// Keeps pop-up graphics off the speaker's face and out of the caption area.
// `band` = [top, bottom] of the main face as fractions of the frame height (from pipeline/reframe.py), or null.
// Returns the top edge (fraction of frame height) for a graphic `h` tall: the preferred spot if it is clear
// of the face, otherwise the first free alternative, otherwise whichever overlaps the face least.
// `captionTop` = where the captions start (fraction of frame height); graphics are always kept above it.
const MARGIN = 0.04; // face boxes from the detector cover eyes→chin, not forehead/hair
export const CAPTION_TOP = 0.62; // default caption position 0.70 → captions start around here

/** Top edge of the caption block for a given caption position (0..1). */
export const captionTopFor = (position: number) => Math.max(0.3, position - 0.08);

export const placeTop = (
  band: [number, number] | null | undefined,
  preferred: number,
  h: number,
  captionTop: number = CAPTION_TOP,
): number => {
  const fits = (top: number) => top >= 0 && top + h <= captionTop;
  const above = Math.max(0.02, captionTop - h); // lowest spot that still clears the captions
  if (!band) return fits(preferred) ? preferred : above;
  const lo = band[0] - MARGIN * 1.5;
  const hi = band[1] + MARGIN;
  const overlap = (top: number) => Math.max(0, Math.min(top + h, hi) - Math.max(top, lo));
  // alternatives: preferred, just above the captions, the top strip, then the upper-middle
  const options = [preferred, above, 0.05, 0.3].filter((t, i, a) => fits(t) && a.indexOf(t) === i);
  let best = above;
  let bestOverlap = Infinity;
  for (const top of options) {
    const o = overlap(top);
    if (o === 0) return top;
    if (o < bestOverlap) {
      best = top;
      bestOverlap = o;
    }
  }
  return best;
};
