// Map projections. Every projection maps (lat, lon) <-> plot pixels (x, y)
// inside a plot rectangle {x0, y0, w, h}.
//   ll : equirectangular, equal degrees in x and y, centred on lonc
//   np/sp : Lambert azimuthal equal-area about the pole, lonc pointing down
const D2R = Math.PI / 180;

export function makeProjection(st, rect) {
  return st.proj === 'np' || st.proj === 'sp' ? polar(st, rect) : latlon(st, rect);
}

function latlon(st, rect) {
  const z = st.mapzoom && st.mapzoom.length === 4 ? st.mapzoom : [-90, 90, st.lonc - 180, st.lonc + 180];
  let [la0, la1, lo0, lo1] = z;
  // fit the extent into the rectangle with equal degrees per pixel
  const sx = rect.w / (lo1 - lo0), sy = rect.h / (la1 - la0);
  const s = Math.min(sx, sy);
  const w = (lo1 - lo0) * s, h = (la1 - la0) * s;
  const x0 = rect.x0 + (rect.w - w) / 2, y0 = rect.y0 + (rect.h - h) / 2;
  const lonc = (lo0 + lo1) / 2;
  return {
    kind: 'll', extent: [la0, la1, lo0, lo1], frame: { x0, y0, w, h },
    // lon is brought to the copy nearest the view centre
    forward(lat, lon) {
      const L = lon + 360 * Math.round((lonc - lon) / 360);
      return [x0 + (L - lo0) * s, y0 + (la1 - lat) * s];
    },
    inverse(x, y) {
      if (x < x0 || x > x0 + w || y < y0 || y > y0 + h) return null;
      return [la1 - (y - y0) / s, lo0 + (x - x0) / s];
    },
    // unwrapped longitude for a pixel (for boxes that cross the seam)
    lonAt(x) { return lo0 + (x - x0) / s; },
    contains(x, y) { return x >= x0 && x <= x0 + w && y >= y0 && y <= y0 + h; },
  };
}

function polar(st, rect) {
  const north = st.proj === 'np';
  const sgn = north ? 1 : -1;
  const edge = Math.max(1, Math.min(89, st.pedge || 20));
  const rhoEdge = 2 * Math.sin((90 - edge) / 2 * D2R);       // rho at the outer latitude (edge N for np, edge S for sp)
  const rhoMax = st.mapzoom && st.mapzoom.length === 1 ? st.mapzoom[0] : rhoEdge;
  const R = Math.min(rect.w, rect.h) / 2;
  const cx = rect.x0 + rect.w / 2, cy = rect.y0 + rect.h / 2;
  const s = R / rhoMax;
  const lonc = st.lonc;
  const rhoOf = (lat) => 2 * Math.sin((90 - sgn * lat) / 2 * D2R);
  return {
    kind: st.proj, frame: { x0: cx - R, y0: cy - R, w: 2 * R, h: 2 * R }, cx, cy, R, s, rhoEdge,
    forward(lat, lon) {
      const rho = rhoOf(lat) * s;
      const th = (lon - lonc) * D2R * sgn;
      return [cx + rho * Math.sin(th), cy + rho * Math.cos(th)];
    },
    inverse(x, y) {
      const dx = (x - cx) / s, dy = (y - cy) / s;
      const rho = Math.hypot(dx, dy);
      if (rho > rhoMax || rho > rhoEdge + 1e-9 || rho > 2) return null;
      const lat = sgn * (90 - 2 * Math.asin(rho / 2) / D2R);
      const lon = lonc + sgn * Math.atan2(dx, dy) / D2R;
      return [lat, lon];
    },
    contains(x, y) { return Math.hypot(x - cx, y - cy) <= Math.min(R, rhoEdge * s); },
  };
}
