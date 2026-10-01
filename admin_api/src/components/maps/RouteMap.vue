<script setup lang="ts">
// Peta rute bersama: dipakai halaman /simulasi (menggerakkan driver) dan detail order
// dashboard (baca saja).
//
// Catatan: `leaflet/dist/leaflet.css` dimuat oleh halaman yang memakainya, tidak dari dalam
// komponen — island `client:only` tidak menautkan CSS-nya. Halaman baru yang memakai komponen
// ini wajib mengimpor CSS itu juga, kalau tidak peta tampil tanpa kendali zoom dan ubinnya
// saling tumpang tindih.
import { onBeforeUnmount, onMounted, ref, watch } from 'vue';

interface LatLng {
  lat: number;
  lng: number;
}

/**
 * Satu driver di lapisan armada (halaman `/simulasi`).
 *
 * Terpisah dari `driver` (marker tunggal yang sedang digerakkan): lapisan ini boleh berisi
 * banyak driver sekaligus, masing-masing dengan lingkaran radius tawarannya sendiri.
 */
interface MapDriver {
  id: string;
  lat: number;
  lng: number;
  /** Nama yang muncul di tooltip. */
  label?: string;
  isOnline?: boolean;
  /** Radius jangkauan dalam meter; `null`/0 = tidak digambar. */
  radiusMeters?: number | null;
  /** Sedang dipilih di daftar armada — digambar dengan warna berbeda. */
  selected?: boolean;
}

const props = defineProps<{
  /** Geometri rute yang sedang dipakai (null = belum ada rute). */
  routePoints?: LatLng[] | null;
  /** Penanda identitas rute (`computed_at`). Garis digambar ulang hanya kalau ini berubah. */
  routeKey?: string | null;
  driver?: LatLng | null;
  pickup?: LatLng | null;
  drop?: LatLng | null;
  center: LatLng;
  /** Ikuti pergerakan driver (peta menggeser sendiri saat marker mendekati tepi). */
  follow?: boolean;
  /** Mode pemilihan titik di peta: `pickup` / `drop` / `driver` / `fleet`. */
  pickMode?: string | null;
  /** Lapisan armada: semua driver beserta lingkaran radius tawarannya. */
  drivers?: MapDriver[] | null;
}>();

const emit = defineEmits<{
  pick: [position: { lat: number; lng: number }];
  /** Sebuah marker driver di lapisan armada diklik. */
  driverClick: [id: string];
}>();

const container = ref<HTMLDivElement | null>(null);
const ready = ref(false);
/**
 * Tile gagal dimuat (CSP, jaringan, atau pembatas OSM). Dulu kegagalan ini hanya terlihat
 * di konsol — peta tampak kotak abu-abu tanpa penjelasan. Sekarang UI mengatakannya,
 * karena peta yang diam tanpa pesan lebih membingungkan daripada pesan galat yang jelas.
 */
const tileError = ref(false);

/**
 * Leaflet diimpor saat komponen benar-benar jalan di browser, bukan saat modul dibaca.
 * Dengan begitu halaman tetap bisa di-build/di-render tanpa `window` — peta hanya bagian
 * dari halaman, bukan syarat berdirinya halaman.
 */
type Leaflet = typeof import('leaflet');

let L: Leaflet | null = null;
let map: import('leaflet').Map | null = null;
let tiles: import('leaflet').TileLayer | null = null;
let routeLine: import('leaflet').Polyline | null = null;
let driverMarker: import('leaflet').Marker | null = null;
let pickupMarker: import('leaflet').CircleMarker | null = null;
let dropMarker: import('leaflet').CircleMarker | null = null;
/** Kunci rute terakhir yang sudah digambar — mencegah garis digambar ulang tiap detik. */
let drawnRouteKey: string | null = null;

const DRIVER_ICON_HTML = `<div style="width:34px;height:34px;border-radius:9999px;background:#2563eb;border:3px solid #ffffff;box-shadow:0 2px 8px rgba(15,23,42,.4);display:flex;align-items:center;justify-content:center;font-size:17px;line-height:1">🛵</div>`;

/** Warna lapisan armada: dipilih > online > offline. */
const FLEET_SELECTED_COLOR = '#2563eb';
const FLEET_ONLINE_COLOR = '#16a34a';
const FLEET_OFFLINE_COLOR = '#64748b';

let fleetLayer: import('leaflet').LayerGroup | null = null;
/** Marker + lingkaran radius per id driver, dibedakan agar bisa digeser tanpa dibuat ulang. */
const fleetEntries = new Map<
  string,
  { marker: import('leaflet').Marker; circle: import('leaflet').Circle | null }
>();

function fleetColor(driver: MapDriver): string {
  if (driver.selected) return FLEET_SELECTED_COLOR;
  return driver.isOnline ? FLEET_ONLINE_COLOR : FLEET_OFFLINE_COLOR;
}

function driverFleetIcon(driver: MapDriver): import('leaflet').DivIcon | null {
  if (!L) return null;

  const color = fleetColor(driver);

  return L.divIcon({
    className: '',
    html: `<div style="width:26px;height:26px;border-radius:9999px;background:${color};border:3px solid #ffffff;box-shadow:0 2px 6px rgba(15,23,42,.4);display:flex;align-items:center;justify-content:center;font-size:13px;line-height:1">🛵</div>`,
    iconSize: [26, 26],
    iconAnchor: [13, 13],
  });
}

/**
 * Menggambar ulang lapisan armada dari data terbaru.
 *
 * Marker & lingkaran digeser/diperbarui, bukan dibuat ulang, supaya tidak berkedip; hanya
 * driver yang benar-benar hilang dari daftar yang dibuang. Radiusnya datang dari data
 * (pengaturan dashboard) — peta tidak menghitung jangkauan sendiri.
 */
function drawFleet(drivers: MapDriver[] | null) {
  if (!L || !map) return;
  if (!fleetLayer) fleetLayer = L.layerGroup().addTo(map);

  const list = drivers ?? [];
  const present = new Set(list.map((driver) => driver.id));

  for (const [id, entry] of fleetEntries) {
    if (present.has(id)) continue;
    entry.marker.remove();
    entry.circle?.remove();
    fleetEntries.delete(id);
  }

  for (const driver of list) {
    const latlng: [number, number] = [driver.lat, driver.lng];
    const icon = driverFleetIcon(driver);
    let entry = fleetEntries.get(driver.id);

    if (!entry) {
      const marker = L.marker(latlng, {
        icon: icon ?? undefined,
        zIndexOffset: 300,
        keyboard: false,
        // Klik marker tidak boleh ikut terhitung sebagai klik peta — kalau tidak,
        // memilih driver langsung "memindahkannya" ke titiknya sendiri.
        bubblingMouseEvents: false,
      });
      marker.on('click', () => emit('driverClick', driver.id));
      marker.addTo(fleetLayer);
      entry = { marker, circle: null };
      fleetEntries.set(driver.id, entry);
    } else {
      entry.marker.setLatLng(latlng);
      if (icon) entry.marker.setIcon(icon);
    }

    const radius = driver.radiusMeters ?? 0;
    const color = fleetColor(driver);

    if (radius > 0) {
      if (entry.circle) {
        entry.circle.setLatLng(latlng);
        entry.circle.setRadius(radius);
        entry.circle.setStyle({ color, fillColor: color });
      } else {
        entry.circle = L.circle(latlng, {
          radius,
          color,
          weight: 1,
          opacity: 0.5,
          fillColor: color,
          fillOpacity: 0.07,
        }).addTo(fleetLayer);
      }
    } else if (entry.circle) {
      entry.circle.remove();
      entry.circle = null;
    }

    entry.marker.bindTooltip(
      `${driver.label ?? 'Driver'} · ${driver.isOnline ? 'online' : 'offline'}${
        radius > 0 ? ` · radius ${(radius / 1000).toFixed(1)} km` : ''
      }`,
      { direction: 'top', offset: [0, -10] },
    );
  }
}

function setPoint(kind: 'pickup' | 'drop', position: LatLng | null) {
  if (!L || !map) return;

  const existing = kind === 'pickup' ? pickupMarker : dropMarker;
  const color = kind === 'pickup' ? '#16a34a' : '#dc2626';
  const label = kind === 'pickup' ? 'Titik jemput' : 'Titik tujuan';

  if (!position) {
    existing?.remove();
    if (kind === 'pickup') pickupMarker = null;
    else dropMarker = null;
    return;
  }

  if (existing) {
    existing.setLatLng([position.lat, position.lng]);
    return;
  }

  const marker = L.circleMarker([position.lat, position.lng], {
    radius: 8,
    color: '#ffffff',
    weight: 3,
    fillColor: color,
    fillOpacity: 1,
  })
    .bindTooltip(label, { direction: 'top', offset: [0, -6] })
    .addTo(map);

  if (kind === 'pickup') pickupMarker = marker;
  else dropMarker = marker;
}

function setDriver(position: LatLng | null) {
  if (!L || !map) return;

  if (!position) {
    driverMarker?.remove();
    driverMarker = null;
    return;
  }

  if (!driverMarker) {
    driverMarker = L.marker([position.lat, position.lng], {
      icon: L.divIcon({
        className: '',
        html: DRIVER_ICON_HTML,
        iconSize: [34, 34],
        iconAnchor: [17, 17],
      }),
      zIndexOffset: 500,
      keyboard: false,
    }).addTo(map);
    return;
  }

  // Marker digeser, bukan dibuat ulang: membuat ulang setiap detik membuat ikon
  // berkedip dan animasi peta terputus ("patah").
  driverMarker.setLatLng([position.lat, position.lng]);
}

function drawRoute(points: LatLng[] | null) {
  if (!L || !map) return;

  routeLine?.remove();
  routeLine = null;

  if (!points || points.length < 2) return;

  routeLine = L.polyline(
    points.map((point) => [point.lat, point.lng] as [number, number]),
    { color: '#2563eb', weight: 5, opacity: 0.85, lineJoin: 'round' },
  ).addTo(map);

  map.fitBounds(routeLine.getBounds(), { padding: [40, 40], maxZoom: 16 });
}

/** Peta menggeser sendiri kalau driver keluar dari kotak tengah — mengikuti tanpa tersentak. */
function keepDriverInView(position: LatLng) {
  if (!map || !props.follow) return;

  const bounds = map.getBounds();
  if (!bounds.isValid()) return;

  if (bounds.pad(-0.25).contains([position.lat, position.lng])) return;

  map.panTo([position.lat, position.lng], { animate: true, duration: 0.6 });
}

onMounted(async () => {
  const leaflet = (await import('leaflet')).default;
  L = leaflet;

  if (!container.value) return;

  map = leaflet.map(container.value, {
    center: [props.center.lat, props.center.lng],
    zoom: 14,
    zoomControl: true,
    attributionControl: true,
  });

  tiles = leaflet.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
    maxZoom: 19,
    attribution: '&copy; OpenStreetMap',
  });

  tiles.on('tileerror', () => {
    tileError.value = true;
  });

  tiles.addTo(map);

  map.on('click', (event: import('leaflet').LeafletMouseEvent) => {
    if (!props.pickMode) return;
    emit('pick', {
      lat: Number(event.latlng.lat.toFixed(6)),
      lng: Number(event.latlng.lng.toFixed(6)),
    });
  });

  ready.value = true;

  setPoint('pickup', props.pickup ?? null);
  setPoint('drop', props.drop ?? null);
  setDriver(props.driver ?? null);
  drawnRouteKey = props.routeKey ?? null;
  drawRoute(props.routePoints ?? null);
  drawFleet(props.drivers ?? null);
});

watch(
  () => props.routeKey,
  (key) => {
    if (key === drawnRouteKey) return;
    drawnRouteKey = key ?? null;
    drawRoute(props.routePoints ?? null);
  },
);

watch(
  () => props.pickup,
  (value) => setPoint('pickup', value ?? null),
  { deep: true },
);
watch(
  () => props.drop,
  (value) => setPoint('drop', value ?? null),
  { deep: true },
);

watch(
  () => props.driver,
  (value) => {
    setDriver(value ?? null);
    if (value) keepDriverInView(value);
  },
  { deep: true },
);

watch(
  () => props.drivers,
  (value) => drawFleet(value ?? null),
  { deep: true },
);

function retryTiles() {
  tileError.value = false;
  tiles?.redraw();
}

onBeforeUnmount(() => {
  map?.remove();
  map = null;
  tiles = null;
  routeLine = null;
  driverMarker = null;
  pickupMarker = null;
  dropMarker = null;
  fleetLayer = null;
  fleetEntries.clear();
});
</script>

<template>
  <!--
    `isolate` bukan hiasan: pane Leaflet memakai z-index 200–1000, sedangkan dialog dan
    dropdown di halaman dashboard `z-50`. Selama wadah peta tidak membentuk stacking context
    sendiri,
    pane itu ikut bertarung di akar dokumen dan **menutupi sebagian dialog** — gejalanya persis:
    klik "Batalkan order", dialognya muncul tetapi separuhnya tertutup peta. Dengan `isolate`,
    seluruh z-index Leaflet terkunci di dalam wadah ini.

    Catatan: cacat ini tidak terlihat lewat hit-testing (`document.elementFromPoint`) karena
    pane Leaflet memakai `pointer-events: none`, jadi ia dilewati pemeriksaan itu.
  -->
  <div class="relative isolate">
    <div ref="container" class="h-[26rem] w-full rounded-lg border bg-muted" />

    <p
      v-if="!ready"
      class="absolute inset-0 flex items-center justify-center rounded-lg border bg-card/90 text-sm text-muted-foreground"
    >
      Menyiapkan peta…
    </p>
    <p
      v-if="pickMode"
      class="absolute top-2 left-2 rounded-md bg-primary px-2 py-1 text-xs font-medium text-primary-foreground shadow"
    >
      Klik peta untuk menetapkan
      {{
        pickMode === 'pickup'
          ? 'titik jemput'
          : pickMode === 'drop'
            ? 'titik tujuan'
            : pickMode === 'fleet'
              ? 'lokasi driver'
              : 'titik awal driver'
      }}
    </p>

    <div
      v-if="tileError"
      role="alert"
      class="absolute top-2 right-2 left-2 rounded-md border border-destructive/40 bg-destructive/10 px-2.5 py-1.5 text-xs text-destructive shadow"
    >
      Gambar peta (OpenStreetMap) gagal dimuat — rute dan posisi tetap akurat, hanya latarnya
      kosong.
      <button type="button" class="font-medium underline" @click="retryTiles">Coba lagi</button>
    </div>
  </div>
</template>
