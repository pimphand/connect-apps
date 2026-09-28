export interface LatLng {
  lat: number;
  lng: number;
}

const EARTH_RADIUS_METERS = 6_371_000;

function toRadians(degrees: number): number {
  return (degrees * Math.PI) / 180;
}

/**
 * v1 belum memakai mesin rute, jadi jarak dihitung dengan haversine (garis lurus).
 * Kalau nanti ada penyedia rute, ganti di sini saja — pemanggil tidak perlu berubah.
 */
export function distanceMeters(from: LatLng, to: LatLng): number {
  assertCoordinate(from);
  assertCoordinate(to);

  const dLat = toRadians(to.lat - from.lat);
  const dLng = toRadians(to.lng - from.lng);
  const lat1 = toRadians(from.lat);
  const lat2 = toRadians(to.lat);

  const a =
    Math.sin(dLat / 2) ** 2 + Math.sin(dLng / 2) ** 2 * Math.cos(lat1) * Math.cos(lat2);

  return Math.round(2 * EARTH_RADIUS_METERS * Math.asin(Math.min(1, Math.sqrt(a))));
}

function assertCoordinate(point: LatLng): void {
  const valid =
    Number.isFinite(point.lat) &&
    Number.isFinite(point.lng) &&
    point.lat >= -90 &&
    point.lat <= 90 &&
    point.lng >= -180 &&
    point.lng <= 180;

  if (!valid) {
    throw new Error('Koordinat tidak valid.');
  }
}
