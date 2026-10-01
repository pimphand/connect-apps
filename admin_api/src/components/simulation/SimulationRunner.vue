<script setup lang="ts">
import { Ban, BellRing, ImagePlus, Loader2, Pause, Play, Plus, Send, Wallet } from '@lucide/vue';
import { computed, nextTick, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue';

import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import {
  SIMULATION_STEPS,
  SIMULATION_ARRIVAL_METERS,
  SIMULATION_REPORT_MS,
  SIMULATION_SPEED_MAX_MPS,
  SIMULATION_SPEED_MIN_MPS,
  SIMULATION_SPEED_MPS,
  SIMULATION_TICK_MS,
  advanceAlongPath,
  clampSimulationSpeedMps,
  simulationReportDue,
} from '@/lib/simulation';
import { formatRupiah } from '@/lib/money';
import type {
  SimulationDriverOptionDTO,
  SimulationEligibleDriverDTO,
  SimulationOptionsDTO,
  SimulationStateDTO,
} from '@/server/simulation.service';
import { CHAT_MESSAGE_MAX_LENGTH, CHAT_WRITABLE_STATUSES } from '@/types/chat';
import type { ChatMessageDTO } from '@/types/chat';
import type { ChannelEvent } from '@/types/realtime';
import type { SimulationRequestDTO } from '@/types/simulation';

import RouteMap from '@/components/maps/RouteMap.vue';

interface LatLng {
  lat: number;
  lng: number;
}

interface LogEntry {
  at: string;
  text: string;
  kind: 'info' | 'action' | 'error';
}

type ChannelStatus = 'idle' | 'connecting' | 'connected' | 'offline';

const options = ref<SimulationOptionsDTO | null>(null);
const state = ref<SimulationStateDTO | null>(null);
const requests = ref<SimulationRequestDTO[]>([]);
const requestsError = ref('');
const errorMessage = ref('');
const busy = ref(false);
const loading = ref(true);

/** Posisi driver yang dipakai peta. Selama simulasi berjalan, browser yang jadi acuannya. */
const localDriver = ref<LatLng | null>(null);
const running = ref(false);
const legArrived = ref(false);
const traveled = ref(0);

/**
 * Percakapan dengan penumpang. Isinya pesan order yang sama dengan yang dilihat penumpang —
 * hanya sudut pandangnya yang berbeda: halaman ini bicara sebagai **driver**.
 */
const messages = ref<ChatMessageDTO[]>([]);
const messageDraft = ref('');
const chatError = ref('');
const chatSending = ref(false);
const chatLoading = ref(false);
/** Order yang percakapannya sudah punya snapshot — dibandingkan supaya tidak memuat ulang. */
const chatOrderId = ref<string | null>(null);
const chatScroll = ref<HTMLElement | null>(null);
const imageInput = ref<HTMLInputElement | null>(null);

const channelStatus = ref<ChannelStatus>('idle');
/** Status kanal feed permintaan — kanal inilah yang menggantikan penyegaran berkala. */
const feedStatus = ref<ChannelStatus>('idle');
const logs = ref<LogEntry[]>([]);

const pickMode = ref<'pickup' | 'drop' | 'driver' | 'fleet' | null>(null);

/**
 * Driver yang sedang ditunjuk lokasinya lewat peta (alur "klik Lokasi → klik peta").
 * Diisi saat pickMode = 'fleet', dikosongkan lagi lewat tombol Batal.
 */
const fleetPickDriverId = ref<string | null>(null);
/** Id driver yang sedang menyimpan perubahan (online/lokasi) — mencegah klik ganda. */
const fleetBusyId = ref<string | null>(null);
/** Id driver yang notifikasi ujinya sedang dikirim — mencegah kiriman ganda saat tombol diklik dua kali. */
const pushTestingId = ref<string | null>(null);
/**
 * Siapa saja yang bisa mengambil pesanan yang sedang masuk (dihitung server dengan aturan
 * `driverAcceptOrder`). `null` = belum ada pesanan yang bisa diambil, jadi panel tidak
 * menampilkan penilaian kelayakan.
 */
const eligibleDrivers = ref<SimulationEligibleDriverDTO[] | null>(null);

/**
 * Kecepatan pergerakan driver (meter/detik), bisa diubah staf.
 *
 * Disimpan di **localStorage**, bukan basis data: ini setelan tampilan/uji coba per perangkat,
 * bukan data yang perlu ikut di audit atau dilihat staf lain. Nilai yang tidak masuk akal
 * dijepit lewat `clampSimulationSpeedMps` saat dibaca.
 */
const SPEED_STORAGE_KEY = 'connect.simulation.speed_mps';
const speedMps = ref(SIMULATION_SPEED_MPS);

const form = reactive({
  customerId: '',
  serviceType: 'ojek',
  paymentMethod: 'connectpay',
  pickupAddress: '',
  pickupLat: 0,
  pickupLng: 0,
  dropAddress: '',
  dropLat: 0,
  dropLng: 0,
  voucherCode: '',
});

const driverChoice = reactive({ driverId: '', lat: 0, lng: 0 });
const cancelReason = ref('');
const topUp = reactive({ target: 'driver' as 'driver' | 'customer', amount: '100000' });

const stage = computed(() => state.value?.stage ?? null);
const order = computed(() => state.value?.order ?? null);
const routePoints = computed<LatLng[] | null>(() => state.value?.route?.points ?? null);
const routeKey = computed(() =>
  state.value?.route ? `${state.value.route.leg}:${state.value.route.computed_at}` : null,
);

const canMove = computed(() => stage.value === 'to_pickup' || stage.value === 'to_drop');
const selectedDriver = computed(
  () => options.value?.drivers.find((driver) => driver.id === driverChoice.driverId) ?? null,
);

const remainingMeters = computed(() => {
  const points = routePoints.value;
  if (!points || points.length < 2) return state.value?.progress?.remaining_meters ?? null;

  const advance = advanceAlongPath({ points, traveledMeters: traveled.value, meters: 0 });
  return Math.round(advance.remaining_meters);
});

const driverMarker = computed<LatLng | null>(() => {
  if (running.value && localDriver.value) return localDriver.value;
  return localDriver.value ?? state.value?.driver_location ?? null;
});

/**
 * Lapisan armada untuk peta: semua driver aktif yang sudah punya posisi, kecuali driver yang
 * sedang digerakkan simulasi (itu punya marker sendiri) supaya tidak ada dua ikon bertumpuk.
 *
 * Radius datang dari pengaturan dashboard (`offer_radius_meters`) — satu angka untuk semua
 * driver, karena radius tawaran memang berlaku global, bukan per driver.
 */
const fleetMapDrivers = computed(() => {
  const radiusMeters = options.value?.offer_radius_meters ?? null;
  const simulatedDriverId = order.value?.driver?.id ?? null;

  return (options.value?.drivers ?? [])
    .filter(
      (driver) =>
        driver.id !== simulatedDriverId && driver.last_lat !== null && driver.last_lng !== null,
    )
    .map((driver) => ({
      id: driver.id,
      lat: driver.last_lat as number,
      lng: driver.last_lng as number,
      label: `${driver.name} · ${driver.plate_number}`,
      isOnline: driver.is_online,
      radiusMeters,
      selected: driver.id === fleetPickDriverId.value,
    }));
});

/** Kelayakan per id driver, supaya baris daftar bisa mencarinya tanpa loop bersarang. */
const eligibleById = computed(() => {
  const map = new Map<string, SimulationEligibleDriverDTO>();
  for (const entry of eligibleDrivers.value ?? []) map.set(entry.driver_id, entry);
  return map;
});

const eligibleCount = computed(
  () => (eligibleDrivers.value ?? []).filter((entry) => entry.eligible).length,
);

/** Akhiran pada opsi driver di langkah 2: tandai siapa yang bisa mengambil pesanan ini. */
function eligibilitySuffix(driverId: string): string {
  const entry = eligibleById.value.get(driverId);
  if (!entry) return '';
  return entry.eligible ? ' · bisa ambil' : ' · tidak bisa ambil';
}

/**
 * Baris panel armada: driver beserta kelayakannya untuk pesanan yang sedang masuk.
 *
 * Ketika ada penilaian, daftar diurutkan seperti balasan server (yang layak dulu, lalu
 * terdekat) supaya staf langsung melihat siapa yang bisa mengambil; tanpa pesanan, urutannya
 * kembali alfabetis dari `options.drivers`.
 */
const fleetRows = computed<
  { driver: SimulationDriverOptionDTO; eligibility: SimulationEligibleDriverDTO | null }[]
>(() => {
  if (eligibleDrivers.value === null) {
    return (options.value?.drivers ?? []).map((driver) => ({ driver, eligibility: null }));
  }

  // Urutan dari server dipertahankan (layak dulu, lalu terdekat); hasil ini juga membuang
  // driver yang tidak lagi ada di daftar opsi.
  return eligibleDrivers.value.flatMap((entry) => {
    const driver = options.value?.drivers.find((candidate) => candidate.id === entry.driver_id);
    return driver ? [{ driver, eligibility: entry }] : [];
  });
});

/** Kalimat singkat kelayakan seorang driver untuk pesanan yang sedang masuk. */
function eligibilityLabel(entry: SimulationEligibleDriverDTO): string {
  if (entry.eligible) {
    return entry.distance_meters !== null
      ? `bisa ambil · ${(entry.distance_meters / 1000).toFixed(1)} km`
      : 'bisa ambil';
  }

  switch (entry.reason) {
    case 'position_unknown':
      return 'tidak bisa · posisi belum ada';
    case 'position_stale':
      return 'tidak bisa · posisi basi';
    case 'out_of_range':
      return entry.distance_meters !== null
        ? `tidak bisa · ${(entry.distance_meters / 1000).toFixed(1)} km (luar radius)`
        : 'tidak bisa · luar radius';
    default:
      return 'tidak bisa';
  }
}

/** Urutan langkah yang sudah dilalui — dipakai untuk menandai daftar langkah di UI. */
const activeStep = computed(() => state.value?.current_step ?? null);

/**
 * Kanal mana yang relevan ditampilkan: saat sebuah order dijalankan yang penting kanal order
 * itu, saat masih memilih yang penting kanal feed permintaan.
 */
const realtimeStatus = computed<ChannelStatus>(() =>
  state.value ? channelStatus.value : feedStatus.value,
);

const realtimeLabel = computed(() => {
  switch (realtimeStatus.value) {
    case 'connected':
      return 'tersambung';
    case 'connecting':
      return 'menyambung…';
    case 'offline':
      return 'terputus';
    default:
      return 'belum aktif';
  }
});

/* ------------------------------ chat penumpang ------------------------------ */

/**
 * Boleh menulis sekarang? Cerminan `CHAT_WRITABLE_STATUSES` di server: percakapan hidup
 * sejak ada driver sampai perjalanan selesai. Server tetap yang memutuskan; ini hanya supaya
 * kotak pesannya tidak tampak bisa dipakai saat memang sudah ditutup.
 */
const chatWritable = computed(() => {
  const current = order.value;
  if (!current?.driver || !current.status) return false;

  return CHAT_WRITABLE_STATUSES.includes(current.status);
});

function messageTime(createdAt: string): string {
  return new Date(createdAt).toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' });
}

async function scrollChatToLatest() {
  await nextTick();
  const element = chatScroll.value;
  if (element) element.scrollTop = element.scrollHeight;
}

/** Menambahkan satu pesan dari kanal/HTTP, membuang duplikatnya (pengirim menerima event sendiri). */
function appendMessage(message: ChatMessageDTO) {
  if (messages.value.some((existing) => existing.id === message.id)) return;

  messages.value = [...messages.value, message];
  void scrollChatToLatest();
}

/**
 * Penumpang membaca percakapan → tandai pesan driver sampai id itu sudah dibaca.
 *
 * Satu event untuk satu pengambilan daftar (bukan satu per pesan), sama seperti yang dipakai
 * aplikasi penumpang untuk mengganti centangnya.
 */
function applyChatRead(lastReadMessageId: string, readAt: string) {
  const index = messages.value.findIndex((message) => message.id === lastReadMessageId);
  if (index < 0) return;

  messages.value = messages.value.map((message, position) =>
    position <= index && message.sender_role === 'driver' && !message.read_at
      ? { ...message, read_at: readAt }
      : message,
  );
}

/**
 * Snapshot percakapan — diambil saat driver pertama kali ada dan setiap kali kanal order
 * tersambung, bukan berkala. Kanal tidak menyimpan riwayat, jadi satu pengambilan inilah yang
 * menutup pesan yang lewat saat sambungan putus; setelah itu `chat.message` yang menjaga.
 */
async function loadMessages() {
  const orderId = state.value?.order.id;
  // Belum ada driver = belum ada lawan bicara (server membalas 409): bukan kesalahan,
  // cukup tampilkan percakapan kosong.
  if (!orderId || !state.value?.order.driver) {
    messages.value = [];
    return;
  }

  chatLoading.value = true;

  try {
    const snapshot = await request<ChatMessageDTO[]>(
      `/api/v1/admin/simulation/orders/${orderId}/messages?limit=50`,
    );

    // Digabung, bukan ditimpa: event bisa tiba saat permintaan ini masih di jalan, dan
    // snapshot yang lebih tua tidak boleh menghapus pesan yang sudah tampil. Urutannya dari
    // `created_at` supaya sama seperti urutan server (lama → baru).
    const merged = new Map(messages.value.map((message) => [message.id, message]));
    for (const message of snapshot) merged.set(message.id, { ...message });
    messages.value = [...merged.values()].sort((a, b) => a.created_at.localeCompare(b.created_at));

    chatError.value = '';
    void scrollChatToLatest();
  } catch (error) {
    chatError.value = error instanceof Error ? error.message : 'Gagal memuat percakapan.';
  } finally {
    chatLoading.value = false;
  }
}

/** Mengirim pesan **atas nama driver yang di-ACC** (lihat `simulation.service.ts`). */
async function sendMessage() {
  const orderId = state.value?.order.id;
  const body = messageDraft.value.trim();
  if (!orderId || body.length === 0 || chatSending.value) return;

  chatSending.value = true;
  chatError.value = '';

  try {
    const message = await request<ChatMessageDTO>(
      `/api/v1/admin/simulation/orders/${orderId}/messages`,
      { method: 'POST', body: JSON.stringify({ body }) },
    );

    messageDraft.value = '';
    appendMessage(message);
  } catch (error) {
    chatError.value = error instanceof Error ? error.message : 'Pesan gagal dikirim.';
  } finally {
    chatSending.value = false;
  }
}

/**
 * Mengunggah satu berkas sebagai `multipart/form-data`.
 *
 * Terpisah dari `request` karena `request` menuliskan `Content-Type: application/json` sendiri —
 * multipart butuh boundary yang dibuat browser, jadi header itu tidak boleh diisi tangan.
 */
async function uploadFile<T>(path: string, file: File): Promise<T> {
  const form = new FormData();
  form.append('image', file);

  const response = await fetch(path, { method: 'POST', body: form });
  const body = (await response.json().catch(() => null)) as {
    data?: T;
    error?: { message?: string };
  } | null;

  if (!response.ok || !body?.data) {
    throw new Error(body?.error?.message ?? 'Gambar gagal dikirim. Coba lagi.');
  }

  return body.data;
}

/** Membuka pemilih berkas milik browser (tidak ada dialog bawaan di HTML). */
function pickImage() {
  imageInput.value?.click();
}

/**
 * Mengirim gambar **atas nama driver yang di-ACC**, sama seperti `sendMessage`.
 *
 * Klien penumpang yang mengompres fotonya jadi WebP ±70% sebelum mengunggah; halaman ini
 * mengirim berkas apa adanya. Server tetap memeriksa sendiri format dan dimensinya, jadi
 * tidak ada jalur yang bisa menyelundupkan berkas di luar batas.
 */
async function sendImage(file: File | null | undefined) {
  const orderId = state.value?.order.id;
  if (!orderId || !file || chatSending.value) return;

  chatSending.value = true;
  chatError.value = '';

  try {
    const message = await uploadFile<ChatMessageDTO>(
      `/api/v1/admin/simulation/orders/${orderId}/messages/image`,
      file,
    );

    appendMessage(message);
  } catch (error) {
    chatError.value = error instanceof Error ? error.message : 'Gambar gagal dikirim.';
  } finally {
    chatSending.value = false;
  }
}

function onImagePicked(event: Event) {
  const input = event.target as HTMLInputElement;
  const file = input.files?.[0];

  // Nilainya dikosongkan supaya memilih berkas yang sama dua kali tetap memicu `change`.
  input.value = '';
  void sendImage(file);
}

function log(text: string, kind: LogEntry['kind'] = 'info') {
  logs.value = [{ at: new Date().toLocaleTimeString('id-ID'), text, kind }, ...logs.value].slice(
    0,
    40,
  );
}

/**
 * "12 detik lalu" / "3 menit lalu" — umur permintaan yang sedang menunggu.
 *
 * Dihitung dari `created_at` saat dirender, bukan dari `waiting_seconds` yang dibekukan
 * saat snapshot diambil: daftar ini sekarang hanya diperbarui oleh event, jadi angka yang
 * dipakai harus selalu dihitung ulang dari jam sekarang.
 */
function waitingLabel(createdAt: string): string {
  const seconds = Math.max(0, Math.round((Date.now() - new Date(createdAt).getTime()) / 1_000));

  if (seconds < 60) return `${seconds} detik lalu`;
  if (seconds < 3_600) return `${Math.floor(seconds / 60)} menit lalu`;
  return `${Math.floor(seconds / 3_600)} jam lalu`;
}

/** Bentuk permintaan yang sempit dan eksplisit — island ini hanya perlu GET & POST JSON. */
interface ApiRequest {
  method?: 'GET' | 'POST';
  body?: string;
}

async function request<T>(path: string, init: ApiRequest = {}): Promise<T> {
  const response = await fetch(path, {
    method: init.method ?? 'GET',
    ...(init.body ? { body: init.body } : {}),
    headers: {
      Accept: 'application/json',
      ...(init.body ? { 'Content-Type': 'application/json' } : {}),
    },
  });

  const body = (await response.json().catch(() => null)) as {
    data?: T;
    error?: { message?: string };
  } | null;

  if (!response.ok || !body?.data) {
    throw new Error(body?.error?.message ?? 'Permintaan gagal diproses. Coba lagi.');
  }

  return body.data;
}

function applyState(next: SimulationStateDTO, note?: string) {
  const previousStatus = state.value?.order.status;
  state.value = next;

  localDriver.value = next.driver_location
    ? { lat: next.driver_location.lat, lng: next.driver_location.lng }
    : null;
  traveled.value = next.progress?.traveled_meters ?? 0;
  // "Sudah sampai" ditentukan server (jarak sisa pada leg aktif) supaya penyegaran state
  // tidak menghapus tombol konfirmasi yang baru saja muncul karena kedatangan driver.
  legArrived.value =
    next.order.status === 'driver_arrived' ||
    (next.progress?.remaining_meters ?? Number.POSITIVE_INFINITY) <= SIMULATION_ARRIVAL_METERS;
  pickMode.value = null;

  // Percakapan baru bisa dimulai setelah ada driver: snapshotnya diambil saat itu (dan sekali
  // lagi tiap kanal tersambung), bukan berkala.
  if (next.order.driver && chatOrderId.value !== next.order.id) {
    chatOrderId.value = next.order.id;
    void loadMessages();
  }

  if (note) log(note, 'action');
  if (previousStatus && previousStatus !== next.order.status) {
    log(`Status order: ${previousStatus} → ${next.order.status}`);
  }

  // Pesanan baru masuk (atau status berubah) → perbarui siapa saja yang bisa mengambilnya.
  void refreshEligibleDrivers();
}

/** Langkah yang belum tercapai — dipakai untuk meredupkan daftar langkah di UI. */
function isStepPending(id: number): boolean {
  const current = activeStep.value;
  return current === null || id > current;
}

function resetSimulation() {
  stopEngine();
  disconnectChannel();

  state.value = null;
  localDriver.value = null;
  traveled.value = 0;
  legArrived.value = false;
  channelStatus.value = 'idle';
  errorMessage.value = '';
  cancelReason.value = '';
  messages.value = [];
  messageDraft.value = '';
  chatError.value = '';
  chatOrderId.value = null;
  driverChoice.driverId = '';
  driverChoice.lat = 0;
  driverChoice.lng = 0;
  fleetPickDriverId.value = null;
  eligibleDrivers.value = null;

  void loadOptions();
}

/* ---------------------- langkah 1: permintaan dari aplikasi mobile ---------------------- */

/**
 * Snapshot daftar permintaan yang dikirim penumpang dari ponselnya.
 *
 * Dipanggil saat halaman dibuka, saat kanal feed tersambung (termasuk setelah putus), dan
 * saat staf menekan "Muat ulang" — **bukan** berkala. Setelah itu perubahan daftar datang
 * sendiri sebagai event `request.available` / `request.removed`.
 */
async function loadRequests() {
  try {
    const data = await request<SimulationRequestDTO[]>(
      '/api/v1/admin/simulation/requests?limit=20',
    );
    requests.value = data;
    requestsError.value = '';
  } catch (error) {
    requestsError.value = error instanceof Error ? error.message : 'Gagal memuat permintaan masuk.';
  }
}

/**
 * Permintaan baru masuk (dikirim penumpang dari ponselnya).
 *
 * Ditaruh di depan dan diurutkan ulang dari `created_at` supaya permintaan yang datang saat
 * halaman sedang terbuka berada di posisi yang sama seperti kalau diambil lewat snapshot.
 */
function applyRequestAvailable(request: SimulationRequestDTO) {
  const others = requests.value.filter((item) => item.id !== request.id);

  requests.value = [request, ...others].sort((a, b) => b.created_at.localeCompare(a.created_at));
  requestsError.value = '';
}

/** Permintaan diambil orang lain, dibatalkan penumpang, atau sudah dapat driver. */
function applyRequestRemoved(orderId: string) {
  requests.value = requests.value.filter((item) => item.id !== orderId);
}

/** Langkah 1: tempelkan simulasi ke satu permintaan penumpang. */
async function attachRequest(orderId: string) {
  if (busy.value) return;
  busy.value = true;
  errorMessage.value = '';

  try {
    const data = await request<SimulationStateDTO>(
      `/api/v1/admin/simulation/requests/${orderId}/attach`,
      {
        method: 'POST',
      },
    );

    applyState(
      data,
      `Permintaan ${data.order.code} dari aplikasi penumpang diambil untuk disimulasikan.`,
    );
    connectChannel();
    void loadRequests();
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal mengambil permintaan ini.';
    log(errorMessage.value, 'error');
    void loadRequests();
  } finally {
    busy.value = false;
  }
}

/* ----------------------------------- opsi & form ----------------------------------- */

async function loadOptions() {
  loading.value = true;

  try {
    const data = await request<SimulationOptionsDTO>('/api/v1/admin/simulation/options');
    options.value = data;

    form.customerId ||= data.customers[0]?.id ?? '';
    form.pickupLat = data.default_center.lat;
    form.pickupLng = data.default_center.lng;
    form.pickupAddress ||= `Titik jemput simulasi (${data.default_center.lat.toFixed(5)}, ${data.default_center.lng.toFixed(5)})`;
    form.dropLat ||= Number((data.default_center.lat + 0.012).toFixed(6));
    form.dropLng ||= Number((data.default_center.lng + 0.008).toFixed(6));
    form.dropAddress ||= `Titik tujuan simulasi (${form.dropLat.toFixed(5)}, ${form.dropLng.toFixed(5)})`;

    log(
      data.default_center.source === 'fallback'
        ? 'Titik pangkal peta dari cadangan: belum ada posisi driver/order yang bisa dipakai.'
        : `Titik pangkal peta diambil dari ${data.default_center.source === 'driver' ? 'posisi driver terakhir' : 'order terbaru'}.`,
    );
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal memuat pilihan simulasi.';
  } finally {
    loading.value = false;
  }
}

async function createOrder() {
  if (busy.value) return;
  busy.value = true;
  errorMessage.value = '';

  try {
    const data = await request<SimulationStateDTO>('/api/v1/admin/simulation/orders', {
      method: 'POST',
      body: JSON.stringify({
        customer_id: form.customerId,
        service_type: form.serviceType,
        payment_method: form.paymentMethod,
        pickup: {
          address: form.pickupAddress,
          lat: Number(form.pickupLat),
          lng: Number(form.pickupLng),
        },
        drop: { address: form.dropAddress, lat: Number(form.dropLat), lng: Number(form.dropLng) },
        ...(form.voucherCode.trim().length >= 3 ? { voucher_code: form.voucherCode.trim() } : {}),
      }),
    });

    applyState(data, `Permintaan ${data.order.code} dibuat atas nama penumpang.`);
    connectChannel();
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal membuat permintaan.';
    log(errorMessage.value, 'error');
  } finally {
    busy.value = false;
  }
}

/* ------------------------------ langkah 2 & aksi ------------------------------ */

async function act<T>(body: Record<string, unknown>): Promise<T> {
  return request<T>(`/api/v1/admin/simulation/orders/${state.value?.order.id}/actions`, {
    method: 'POST',
    body: JSON.stringify(body),
  });
}

async function assignDriver() {
  if (busy.value || !state.value) return;
  busy.value = true;
  errorMessage.value = '';

  try {
    const data = await act<SimulationStateDTO>({
      action: 'assign_driver',
      driver_id: driverChoice.driverId,
      position: { lat: Number(driverChoice.lat), lng: Number(driverChoice.lng) },
    });

    applyState(data, `Driver ${selectedDriver.value?.name ?? ''} di-ACC untuk order ini.`);
    // Langkah 3 berjalan otomatis: driver menuju titik jemput tanpa perlu dipicu lagi.
    startEngine();
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal menugaskan driver.';
    log(errorMessage.value, 'error');
  } finally {
    busy.value = false;
  }
}

async function confirmPickup() {
  if (busy.value) return;
  busy.value = true;
  errorMessage.value = '';

  try {
    stopEngine();
    const data = await act<SimulationStateDTO>({ action: 'pickup' });
    applyState(data, 'Penjemputan dikonfirmasi — pengantaran dimulai.');
  } catch (error) {
    errorMessage.value =
      error instanceof Error ? error.message : 'Gagal mengonfirmasi penjemputan.';
    log(errorMessage.value, 'error');
  } finally {
    busy.value = false;
  }
}

async function completeTrip() {
  if (busy.value) return;
  busy.value = true;
  errorMessage.value = '';

  try {
    stopEngine();
    const data = await act<{ state: SimulationStateDTO }>({ action: 'complete' });
    applyState(data.state, 'Perjalanan selesai dan uang sudah dibukukan.');
    if (state.value?.money?.settlement_state === 'settled') {
      log(
        `Saldo penumpang ${formatRupiah(state.value.money.customer_balance)} · saldo driver ${formatRupiah(state.value.money.driver_balance)}`,
        'action',
      );
    }
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal menyelesaikan perjalanan.';
    log(errorMessage.value, 'error');
    // Saldo kurang bukan kegagalan simulasi: order tetap berjalan dan bisa dilanjutkan
    // setelah top up (aturan produk: driver harus top up dulu).
    await refreshState();
  } finally {
    busy.value = false;
  }
}

async function cancelOrder() {
  if (busy.value || cancelReason.value.trim().length < 5) return;
  busy.value = true;
  errorMessage.value = '';

  try {
    stopEngine();
    const data = await act<SimulationStateDTO>({
      action: 'cancel',
      reason: cancelReason.value.trim(),
    });
    applyState(data, 'Simulasi dibatalkan.');
    cancelReason.value = '';
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal membatalkan order.';
    log(errorMessage.value, 'error');
  } finally {
    busy.value = false;
  }
}

async function submitTopUp() {
  if (busy.value) return;

  const amount = Number.parseInt(topUp.amount.replace(/[^\d]/g, ''), 10);
  if (!Number.isFinite(amount) || amount < 1_000) {
    errorMessage.value = 'Nominal top up minimal Rp1.000.';
    return;
  }

  const id = topUp.target === 'driver' ? selectedDriver.value?.id : form.customerId;
  if (!id) {
    errorMessage.value =
      topUp.target === 'driver'
        ? 'Pilih driver lebih dulu di langkah 2 sebelum mengisi saldonya.'
        : 'Pilih penumpang lebih dulu.';
    return;
  }

  busy.value = true;
  errorMessage.value = '';

  try {
    const result = await request<{ target: string; balance: number }>(
      '/api/v1/admin/simulation/topup',
      {
        method: 'POST',
        body: JSON.stringify({ target: topUp.target, id, amount }),
      },
    );

    log(
      `Top up ${topUp.target === 'driver' ? 'driver' : 'penumpang'} ${formatRupiah(amount)} — saldo kini ${formatRupiah(result.balance)}.`,
      'action',
    );
    await loadOptions();
    await refreshState();
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal melakukan top up.';
    log(errorMessage.value, 'error');
  } finally {
    busy.value = false;
  }
}

/* --------------------------- mesin pergerakan (browser) --------------------------- */

let timer: ReturnType<typeof setInterval> | null = null;
let tickInFlight = false;
/** Kapan posisi terakhir benar-benar dilaporkan ke server (epoch ms). */
let lastReportAt = 0;

function startEngine() {
  stopEngine();
  if (!state.value) return;

  const points = routePoints.value;
  if (!points || points.length < 2) {
    errorMessage.value =
      'Rute belum tersedia sehingga driver tidak bisa digerakkan. Muat ulang state sebentar lagi.';
    return;
  }

  legArrived.value = false;
  running.value = true;
  log(
    `Driver mulai bergerak: ${speedMps.value} meter per detik. Posisi dilaporkan ke server tiap ${
      SIMULATION_REPORT_MS / 1_000
    } detik supaya peta penumpang ikut bergerak.`,
  );
  lastReportAt = Date.now();
  // Timer ini menggerakkan peta di browser; jaringannya hanya dikirim saat jatuh tempo
  // laporan (lihat tick()).
  timer = setInterval(() => void tick(), SIMULATION_TICK_MS);
}

function stopEngine() {
  if (timer) clearInterval(timer);
  timer = null;
  running.value = false;
}

/**
 * Satu langkah pergerakan: peta di layar digerakkan lokal, dan posisinya dilaporkan ke server
 * saat jatuh tempo (tiap [SIMULATION_REPORT_MS]) atau saat driver tiba.
 *
 * Laporan berkala itu bukan hiasan: **penumpang hanya tahu posisi driver dari laporan ini.**
 * Server menyimpan posisi terakhir lalu menyiarkannya sebagai `driver.location` ke kanal
 * order, jadi ikon di aplikasi penumpang bergerak di rute yang sama. Dulu laporannya tiap
 * detik, lalu sempat dihapus sama sekali — yang benar adalah irama 5 detik seperti aplikasi
 * driver asli: cukup segar untuk peta penumpang, jauh lebih hemat dari satu permintaan/detik.
 */
function tick() {
  if (!state.value) return;

  const points = routePoints.value;
  if (!points || points.length < 2) {
    stopEngine();
    return;
  }

  const advance = advanceAlongPath({
    points,
    traveledMeters: traveled.value,
    meters: speedMps.value,
  });
  traveled.value = advance.traveled_meters;
  localDriver.value = advance.point;

  if (advance.arrived) {
    stopEngine();
    legArrived.value = true;
    log(
      stage.value === 'to_pickup'
        ? 'Driver tiba di titik jemput — konfirmasi penjemputan untuk melanjutkan.'
        : 'Driver tiba di titik tujuan — selesaikan perjalanan untuk membukukan uangnya.',
      'action',
    );
    void reportPosition(advance.point, { arrived: true });
    return;
  }

  if (simulationReportDue({ nowMs: Date.now(), lastReportMs: lastReportAt, arrived: false })) {
    void reportPosition(advance.point, { arrived: false });
  }
}

/**
 * Mengirim satu laporan posisi ke server.
 *
 * Server tetap yang memutuskan status: `move` menaikkan `driver_assigned → driver_arriving`
 * lalu `→ driver_arrived` bila sisa jarak ≤ ambang tiba (lihat `moveSimulationDriver`), jadi
 * `order_events` dan kanal penumpang tetap melihat transisi yang sah. Setiap laporan juga
 * disiarkan server sebagai `driver.location` ke kanal order — inilah yang menggerakkan ikon
 * di aplikasi penumpang.
 *
 * State lengkap hanya diambil ulang **saat tiba** (saat status bisa berubah lebih dari satu
 * tingkat karena satu panggilan); laporan berkala tidak perlu menarik seluruh state tiap 5
 * detik karena `move` sudah membalas status + sisa jaraknya.
 */
async function reportPosition(position: LatLng, options: { arrived: boolean }) {
  if (tickInFlight || !state.value) return;
  tickInFlight = true;
  lastReportAt = Date.now();

  try {
    await act<{ status: string; remaining_meters: number; arrived: boolean }>({
      action: 'move',
      position,
    });

    if (options.arrived) await refreshState();
  } catch (error) {
    stopEngine();
    errorMessage.value = error instanceof Error ? error.message : 'Gagal mengirim posisi driver.';
    log(errorMessage.value, 'error');
  } finally {
    tickInFlight = false;
  }
}

/* ------------------------------- state & realtime ------------------------------- */

async function refreshState() {
  if (!state.value) return;

  try {
    // Selama mesin pergerakan berjalan, posisi & jarak lokal yang dipakai: server baru tahu
    // posisi terakhir saat driver tiba, jadi angka server tidak boleh menarik marker mundur.
    const localTraveled = running.value ? traveled.value : null;
    const localPosition = running.value ? localDriver.value : null;

    const data = await request<SimulationStateDTO>(
      `/api/v1/admin/simulation/orders/${state.value.order.id}`,
    );
    applyState(data);

    if (localTraveled !== null) traveled.value = localTraveled;
    if (localPosition) localDriver.value = localPosition;
  } catch (error) {
    log(error instanceof Error ? error.message : 'Gagal menyegarkan state.', 'error');
  }
}

let socket: WebSocket | null = null;
let heartbeat: ReturnType<typeof setInterval> | null = null;
let reconnectTimer: ReturnType<typeof setTimeout> | null = null;
let reconnectAttempts = 0;
let unmounted = false;

let feedSocket: WebSocket | null = null;
let feedHeartbeat: ReturnType<typeof setInterval> | null = null;
let feedReconnect: ReturnType<typeof setTimeout> | null = null;
let feedAttempts = 0;

/** Berapa lama menunggu sebelum mencoba menyambung ulang, dibatasi 15 detik. */
function retryDelay(attempts: number): number {
  return Math.min(2 ** attempts * 1_000, 15_000);
}

/**
 * Menyambung ke kanal realtime order (WebSocket) memakai **tiket staf** berumur 60 detik.
 *
 * Kanal ini bukan lagi pelengkap: ia satu-satunya sumber pembaruan selain kanal feed. Karena
 * itu **setiap kali tersambung** — termasuk setelah putus dan menyambung ulang — state
 * disamakan sekali lewat snapshot. Kanal tidak menyimpan riwayat, jadi event yang terlewat
 * saat koneksi mati hanya bisa ditutup oleh satu pengambilan itu; tidak ada penyegaran
 * berkala yang menyelamatkannya diam-diam.
 */
async function connectChannel() {
  if (!state.value || unmounted) return;

  disconnectChannel();
  channelStatus.value = 'connecting';

  try {
    const ticket = await request<{ url: string; ticket: string; ticket_query_param: string }>(
      `/api/v1/admin/orders/${state.value.order.id}/channel-ticket`,
      { method: 'POST' },
    );

    const target = `${ticket.url}?${ticket.ticket_query_param}=${encodeURIComponent(ticket.ticket)}`;
    const next = new WebSocket(target);
    socket = next;

    next.onopen = () => {
      channelStatus.value = 'connected';
      reconnectAttempts = 0;
      log('Kanal realtime order tersambung.', 'action');
      // Satu snapshot per sambungan — inilah yang menggantikan penyegaran berkala.
      void refreshState();
      // Percakapan juga: pesan yang lewat saat sambungan putus hanya bisa ditutup snapshot.
      void loadMessages();
      heartbeat = setInterval(() => {
        if (next.readyState === WebSocket.OPEN) next.send(JSON.stringify({ type: 'ping' }));
      }, 30_000);
    };

    next.onmessage = (message) => {
      let event: ChannelEvent;
      try {
        event = JSON.parse(String(message.data)) as ChannelEvent;
      } catch {
        return;
      }

      if (event.type === 'order.status') {
        void refreshState();
        return;
      }

      if (event.type === 'driver.location') {
        // Browser adalah penggerak driver di simulasi ini, jadi posisi lokal tidak
        // ditimpa laporan yang datang belakangan — kecuali kita memang tidak sedang
        // menggerakkan (mis. dibuka dari perangkat lain).
        if (!running.value) {
          localDriver.value = { lat: event.driver_location.lat, lng: event.driver_location.lng };
        }

        // Leg berpindah (mis. penjemputan selesai) berarti geometri yang digambar sekarang
        // sudah bukan geometri leg yang benar — ambil sekali, jangan tunggu berkala.
        const nextRouteKey = event.route ? `${event.route.leg}:${event.route.computed_at}` : null;
        if (nextRouteKey && nextRouteKey !== routeKey.value) void refreshState();
      }

      if (event.type === 'chat.message') {
        appendMessage(event.message);
        return;
      }

      if (event.type === 'chat.read') {
        // `reader: 'driver'` adalah pengambilan daftar dari halaman ini sendiri, jadi yang
        // mengubah tampilan hanya bacaan penumpang.
        if (event.reader === 'customer') applyChatRead(event.last_read_message_id, event.read_at);
      }
    };

    next.onclose = () => {
      channelStatus.value = 'offline';
      if (unmounted) return;

      reconnectAttempts += 1;
      if (reconnectAttempts > 5) return;

      reconnectTimer = setTimeout(() => void connectChannel(), retryDelay(reconnectAttempts));
    };

    next.onerror = () => {
      channelStatus.value = 'offline';
    };
  } catch (error) {
    channelStatus.value = 'offline';
    log(error instanceof Error ? error.message : 'Kanal realtime tidak tersedia.', 'error');
  }
}

function disconnectChannel() {
  if (heartbeat) clearInterval(heartbeat);
  heartbeat = null;
  if (reconnectTimer) clearTimeout(reconnectTimer);
  reconnectTimer = null;

  if (socket) {
    socket.onclose = null;
    socket.onmessage = null;
    socket.onerror = null;
    socket.close();
    socket = null;
  }
}

/**
 * Menyambung ke kanal **feed permintaan** (tiket staf, berumur 60 detik).
 *
 * Satu kanal untuk seluruh staf: daftar permintaan masuk bukan milik satu orang. Begitu
 * penumpang memesan, event `request.available` membawa kartunya lengkap; begitu permintaan
 * diambil (oleh staf lain, driver, atau dibatalkan penumpang), `request.removed` membuangnya.
 * Halaman ini **tidak pernah** memanggil daftar permintaan berkala.
 */
async function connectRequestsFeed() {
  if (unmounted) return;

  const channel = options.value?.requests_channel;
  if (!channel) return;

  disconnectRequestsFeed();
  feedStatus.value = 'connecting';

  try {
    const ticket = await request<{
      url: string;
      ticket: string;
      ticket_query_param: string;
      heartbeat_seconds: number;
    }>(channel.ticket_path, { method: 'POST' });

    const target = `${ticket.url}?${ticket.ticket_query_param}=${encodeURIComponent(ticket.ticket)}`;
    const next = new WebSocket(target);
    feedSocket = next;

    next.onopen = () => {
      feedStatus.value = 'connected';
      feedAttempts = 0;
      log('Kanal permintaan masuk tersambung.', 'action');
      // Snapshot sekali per sambungan: event yang lewat saat koneksi mati tidak bisa
      // diambil dari kanal, jadi daftar disamakan dulu. Ini bukan penyegaran berkala.
      void loadRequests();
      feedHeartbeat = setInterval(
        () => {
          if (next.readyState === WebSocket.OPEN) next.send(JSON.stringify({ type: 'ping' }));
        },
        (ticket.heartbeat_seconds || 30) * 1_000,
      );
    };

    next.onmessage = (message) => {
      let event: ChannelEvent;
      try {
        event = JSON.parse(String(message.data)) as ChannelEvent;
      } catch {
        return;
      }

      if (event.type === 'request.available') {
        applyRequestAvailable(event.request);
        return;
      }

      if (event.type === 'request.removed') {
        applyRequestRemoved(event.request_id);
      }
    };

    next.onclose = () => {
      feedStatus.value = 'offline';
      if (unmounted) return;

      feedAttempts += 1;
      if (feedAttempts > 5) return;

      feedReconnect = setTimeout(() => void connectRequestsFeed(), retryDelay(feedAttempts));
    };

    next.onerror = () => {
      feedStatus.value = 'offline';
    };
  } catch (error) {
    feedStatus.value = 'offline';
    requestsError.value =
      error instanceof Error ? error.message : 'Kanal permintaan masuk tidak tersedia.';
  }
}

function disconnectRequestsFeed() {
  if (feedHeartbeat) clearInterval(feedHeartbeat);
  feedHeartbeat = null;
  if (feedReconnect) clearTimeout(feedReconnect);
  feedReconnect = null;

  if (feedSocket) {
    feedSocket.onclose = null;
    feedSocket.onmessage = null;
    feedSocket.onerror = null;
    feedSocket.close();
    feedSocket = null;
  }
}

/* --------------------------------- armada driver --------------------------------- */

/**
 * Menyegarkan daftar opsi tanpa menyentuh formulir.
 *
 * Dipisah dari `loadOptions` karena perubahan armada (online/lokasi) hanya perlu data driver
 * yang baru — memanggil `loadOptions` akan mengulang pesan log titik pangkal dan menyalakan
 * kembali indikator "memuat".
 */
async function refreshOptions() {
  try {
    options.value = await request<SimulationOptionsDTO>('/api/v1/admin/simulation/options');
  } catch (error) {
    log(error instanceof Error ? error.message : 'Gagal menyegarkan daftar driver.', 'error');
  }
}

/** Status order yang pesanannya masih "terbuka" — inilah saat kelayakan driver relevan. */
const OFFERABLE_STATUSES: ReadonlySet<string> = new Set(['pending', 'searching_driver']);

/**
 * Memuat daftar driver yang **bisa mengambil** pesanan yang sedang simulasi.
 *
 * Dihitung server (`eligible-drivers`) dengan aturan `driverAcceptOrder` yang sama — jarak
 * radius aktif, posisi diketahui & tidak basi — jadi penilaian di daftar ini tidak pernah
 * berbeda dari apa yang benar-benar diterima saat order di-ACC. Tanpa pesanan yang bisa
 * diambil, penilaian dikosongkan (panel kembali menampilkan daftar biasa).
 */
async function refreshEligibleDrivers() {
  const current = state.value?.order;
  if (!current || !OFFERABLE_STATUSES.has(current.status)) {
    eligibleDrivers.value = null;
    return;
  }

  try {
    const data = await request<{ drivers: SimulationEligibleDriverDTO[] }>(
      `/api/v1/admin/simulation/orders/${current.id}/eligible-drivers`,
    );
    eligibleDrivers.value = data.drivers;
  } catch (error) {
    eligibleDrivers.value = null;
    log(
      error instanceof Error ? error.message : 'Gagal memuat driver yang bisa mengambil pesanan.',
      'error',
    );
  }
}

/**
 * Mengirim perubahan satu driver (status online dan/atau posisi) lalu menyegarkan daftarnya.
 * Mengembalikan `true` hanya kalau server menerimanya — pemanggil memakai itu untuk memutuskan
 * apakah pesan sukses layak dicatat di log.
 */
async function updateFleetDriver(
  driverId: string,
  body: Record<string, unknown>,
): Promise<boolean> {
  if (fleetBusyId.value) return false;
  fleetBusyId.value = driverId;

  try {
    await request(`/api/v1/admin/simulation/drivers/${driverId}`, {
      method: 'POST',
      body: JSON.stringify(body),
    });
    await refreshOptions();
    // Posisi/status online berubah → siapa yang bisa mengambil pesanan juga bisa berubah.
    await refreshEligibleDrivers();
    return true;
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal memperbarui driver.';
    log(errorMessage.value, 'error');
    return false;
  } finally {
    fleetBusyId.value = null;
  }
}

function startFleetPick(driverId: string) {
  fleetPickDriverId.value = driverId;
  pickMode.value = 'fleet';
}

function cancelFleetPick() {
  fleetPickDriverId.value = null;
  pickMode.value = null;
}

/** Klik marker driver di peta = pilih dia sebagai sasaran titik lokasi berikutnya. */
function onFleetDriverClick(driverId: string) {
  startFleetPick(driverId);
}

async function toggleDriverOnline(driver: SimulationDriverOptionDTO, next: boolean) {
  const ok = await updateFleetDriver(driver.id, { is_online: next });
  if (ok)
    log(`${driver.name} (${driver.plate_number}) → ${next ? 'online' : 'offline'}.`, 'action');
}

/**
 * Mengirim satu notifikasi percobaan ke perangkat driver ini.
 *
 * Notifikasi yang tidak muncul tidak meninggalkan galat di mana pun, jadi balasan server
 * diterjemahkan menjadi kalimat yang menunjuk penyebabnya: kredensial FCM di server belum diisi,
 * driver belum punya perangkat terdaftar, atau pengirimannya ditolak. Tanpa pemisahan ini,
 * "notifikasi tidak muncul" hanya bisa dijawab dengan menebak.
 */
async function testDriverPush(driver: SimulationDriverOptionDTO) {
  if (pushTestingId.value) return;
  pushTestingId.value = driver.id;

  const label = `${driver.name} (${driver.plate_number})`;

  try {
    const result = await request<{
      configured: boolean;
      device_count: number;
      delivered: number;
    }>(`/api/v1/admin/simulation/drivers/${driver.id}/notify`, { method: 'POST' });

    if (!result.configured) {
      errorMessage.value =
        'Server belum punya kredensial FCM (FCM_SERVICE_ACCOUNT), jadi tidak ada notifikasi yang bisa dikirim.';
      log(`${label}: ${errorMessage.value}`, 'error');
      return;
    }

    if (result.device_count === 0) {
      errorMessage.value = `${label} belum punya perangkat notifikasi terdaftar. Minta driver membuka aplikasinya (dan masuk) lebih dulu.`;
      log(errorMessage.value, 'error');
      return;
    }

    if (result.delivered < result.device_count) {
      errorMessage.value = `Notifikasi uji ke ${label} hanya terkirim ke ${result.delivered} dari ${result.device_count} perangkat.`;
      log(errorMessage.value, 'error');
      return;
    }

    errorMessage.value = '';
    log(`Notifikasi uji terkirim ke ${label} (${result.delivered} perangkat).`, 'action');
  } catch (error) {
    errorMessage.value = error instanceof Error ? error.message : 'Gagal mengirim notifikasi uji.';
    log(`${label}: ${errorMessage.value}`, 'error');
  } finally {
    pushTestingId.value = null;
  }
}

async function onMapPick(position: LatLng) {
  if (pickMode.value === 'pickup') {
    form.pickupLat = position.lat;
    form.pickupLng = position.lng;
    form.pickupAddress = `Titik jemput simulasi (${position.lat.toFixed(5)}, ${position.lng.toFixed(5)})`;
  } else if (pickMode.value === 'drop') {
    form.dropLat = position.lat;
    form.dropLng = position.lng;
    form.dropAddress = `Titik tujuan simulasi (${position.lat.toFixed(5)}, ${position.lng.toFixed(5)})`;
  } else if (pickMode.value === 'driver') {
    driverChoice.lat = position.lat;
    driverChoice.lng = position.lng;
  } else if (pickMode.value === 'fleet' && fleetPickDriverId.value) {
    const target = fleetPickDriverId.value;
    const name = options.value?.drivers.find((driver) => driver.id === target)?.name ?? 'Driver';

    pickMode.value = null;

    const ok = await updateFleetDriver(target, { position });
    if (ok) {
      log(
        `Lokasi ${name} ditetapkan ke ${position.lat.toFixed(5)}, ${position.lng.toFixed(5)}.`,
        'action',
      );
    }
    return;
  }

  pickMode.value = null;
}

onMounted(async () => {
  // Kecepatan simulasi tersimpan per perangkat di browser; ini setelan tampilan, bukan data
  // yang perlu ikut di audit atau dibagi ke staf lain. Dibaca saat mount (bukan saat setup)
  // supaya island yang dirender tanpa `window` tidak menyentuh localStorage.
  try {
    const stored = window.localStorage.getItem(SPEED_STORAGE_KEY);
    if (stored !== null) speedMps.value = clampSimulationSpeedMps(Number.parseInt(stored, 10));
  } catch {
    // localStorage bisa diblokir (mode privat); kecepatan bawaan tetap dipakai.
  }

  // Opsi (penumpang/driver) dan permintaan masuk dari aplikasi penumpang dimuat bersamaan:
  // keduanya dibutuhkan sebelum langkah 1 bisa dikerjakan. Setelahnya kanal feed yang
  // menjaga daftar permintaan tetap segar — tidak ada timer yang memanggil server.
  await Promise.all([loadOptions(), loadRequests()]);
  void connectRequestsFeed();
});

// Setiap perubahan kecepatan langsung disimpan, dan nilainya selalu dijepit ke rentang sah —
// jadi mengetik angka aneh di form tidak bisa membuat driver melesat di luar batas.
watch(speedMps, (value) => {
  const clamped = clampSimulationSpeedMps(Number(value));
  if (clamped !== value) speedMps.value = clamped;

  try {
    window.localStorage.setItem(SPEED_STORAGE_KEY, String(clamped));
  } catch {
    // Tanpa localStorage pun simulasi tetap berjalan; hanya tidak diingat antar-muat.
  }
});

onBeforeUnmount(() => {
  unmounted = true;
  stopEngine();
  disconnectChannel();
  disconnectRequestsFeed();
});
</script>

<template>
  <div class="grid gap-6 xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
    <!-- Peta + kendali pergerakan -->
    <section class="space-y-3">
      <RouteMap
        :route-points="routePoints"
        :route-key="routeKey"
        :driver="driverMarker"
        :drivers="fleetMapDrivers"
        :pickup="order ? { lat: order.pickup.lat, lng: order.pickup.lng } : null"
        :drop="order ? { lat: order.drop.lat, lng: order.drop.lng } : null"
        :center="options?.default_center ?? { lat: -6.9175, lng: 107.6191 }"
        :pick-mode="pickMode"
        @pick="onMapPick"
        @driver-click="onFleetDriverClick"
      />

      <div class="flex flex-wrap items-center gap-2">
        <span
          class="inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-xs"
          :class="{
            'border-emerald-500/40 text-emerald-600': realtimeStatus === 'connected',
            'border-amber-500/40 text-amber-600': realtimeStatus === 'connecting',
            'border-destructive/40 text-destructive': realtimeStatus === 'offline',
          }"
        >
          <span class="size-2 rounded-full bg-current" />
          Realtime: {{ realtimeLabel }}
        </span>

        <span v-if="order" class="text-xs text-muted-foreground">
          Status: <span class="font-medium text-foreground">{{ order.status }}</span>
          <template v-if="remainingMeters !== null">
            · sisa {{ remainingMeters.toLocaleString('id-ID') }} m</template
          >
          <template v-if="order.driver"> · driver {{ order.driver.name }}</template>
        </span>
      </div>

      <div v-if="canMove" class="flex flex-wrap items-center gap-3 rounded-lg border bg-card p-3">
        <Button v-if="!running" size="sm" :disabled="busy" @click="startEngine">
          <Play />
          {{ traveled > 0 ? 'Lanjutkan pergerakan' : 'Mulai pergerakan' }}
        </Button>
        <Button v-else size="sm" variant="outline" @click="stopEngine">
          <Pause />
          Jeda
        </Button>

        <label class="flex items-center gap-1.5 text-xs text-muted-foreground">
          Kecepatan
          <Input
            v-model.number="speedMps"
            type="number"
            :min="SIMULATION_SPEED_MIN_MPS"
            :max="SIMULATION_SPEED_MAX_MPS"
            class="h-8 w-20"
            aria-label="Kecepatan simulasi (meter per detik)"
          />
          m/detik
        </label>

        <span class="text-xs text-muted-foreground">
          Digerakkan di browser, tersimpan di perangkat ini. Posisi dilaporkan ke server tiap
          {{ SIMULATION_REPORT_MS / 1000 }} detik. Dianggap tiba pada sisa ≤
          {{ SIMULATION_ARRIVAL_METERS }} meter.
        </span>
      </div>

      <!-- Chat penumpang: dikirim atas nama driver yang di-ACC, bukan atas nama staf -->
      <div v-if="order" class="space-y-3 rounded-lg border bg-card p-3">
        <div class="flex items-center justify-between gap-2">
          <h2 class="text-sm font-semibold">Chat penumpang</h2>
          <span class="text-xs text-muted-foreground">
            {{ order.driver ? `sebagai ${order.driver.name}` : 'belum ada driver' }}
          </span>
        </div>

        <p
          v-if="chatError"
          role="alert"
          class="rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-xs text-destructive"
        >
          {{ chatError }}
        </p>

        <div ref="chatScroll" class="max-h-64 space-y-2 overflow-y-auto">
          <p v-if="chatLoading && messages.length === 0" class="text-xs text-muted-foreground">
            Memuat percakapan…
          </p>
          <p
            v-else-if="messages.length === 0"
            class="rounded-md border border-dashed px-3 py-4 text-center text-xs text-muted-foreground"
          >
            Belum ada pesan. Begitu driver di-ACC, sapaan otomatisnya muncul di sini — dan balasan
            penumpang datang lewat kanal realtime, bukan hasil penyegaran berkala.
          </p>

          <div
            v-for="message in messages"
            :key="message.id"
            class="flex flex-col gap-0.5"
            :class="message.sender_role === 'driver' ? 'items-end' : 'items-start'"
          >
            <!-- Gambar dibuka di tab baru: panel ini sempit, dan yang paling berguna
                 adalah melihatnya ukuran penuh tanpa kehilangan jejak percakapan. -->
            <a
              v-if="message.image"
              :href="message.image.url"
              target="_blank"
              rel="noopener"
              class="block max-w-[85%] overflow-hidden rounded-lg border"
            >
              <img
                :src="message.image.url"
                :alt="`Gambar dari ${message.sender_role === 'driver' ? 'driver' : 'penumpang'}`"
                class="max-h-56 w-auto"
                loading="lazy"
              />
            </a>
            <p
              v-if="message.body"
              class="max-w-[85%] rounded-lg px-2.5 py-1.5 text-sm break-words whitespace-pre-wrap"
              :class="
                message.sender_role === 'driver'
                  ? 'bg-primary text-primary-foreground'
                  : 'border bg-muted'
              "
            >
              {{ message.body }}
            </p>
            <span class="text-[11px] text-muted-foreground">
              {{ message.sender_role === 'driver' ? 'Driver' : 'Penumpang' }} ·
              {{ messageTime(message.created_at) }}
              <template v-if="message.sender_role === 'driver' && message.read_at"
                >· sudah dibaca</template
              >
            </span>
          </div>
        </div>

        <div v-if="chatWritable" class="space-y-2">
          <Textarea
            v-model="messageDraft"
            rows="2"
            :maxlength="CHAT_MESSAGE_MAX_LENGTH"
            placeholder="Tulis pesan ke penumpang…"
            @keydown.ctrl.enter="sendMessage"
            @keydown.meta.enter="sendMessage"
          />

          <div class="flex items-center gap-2">
            <input
              ref="imageInput"
              type="file"
              accept="image/*"
              class="hidden"
              @change="onImagePicked"
            />
            <Button
              type="button"
              size="sm"
              variant="outline"
              :disabled="chatSending"
              @click="pickImage"
            >
              <ImagePlus />
              Kirim gambar
            </Button>
            <Button
              type="button"
              size="sm"
              :disabled="chatSending || messageDraft.trim().length === 0"
              @click="sendMessage"
            >
              <Loader2 v-if="chatSending" class="animate-spin" />
              <Send v-else />
              Kirim
            </Button>
          </div>
        </div>
        <p v-else class="text-xs text-muted-foreground">
          {{
            order.driver
              ? 'Percakapan ditutup karena perjalanan sudah selesai — riwayatnya tetap bisa dibaca.'
              : 'Kotak pesan aktif setelah driver di-ACC untuk order ini.'
          }}
        </p>
      </div>

      <div class="space-y-2 rounded-lg border bg-card p-3">
        <h2 class="text-sm font-semibold">Log simulasi</h2>
        <ul class="max-h-56 space-y-1 overflow-y-auto text-xs">
          <li v-if="logs.length === 0" class="text-muted-foreground">Belum ada aktivitas.</li>
          <li
            v-for="(entry, index) in logs"
            :key="`${entry.at}-${index}`"
            :class="
              entry.kind === 'error'
                ? 'text-destructive'
                : entry.kind === 'action'
                  ? 'text-foreground'
                  : 'text-muted-foreground'
            "
          >
            <span class="font-mono">{{ entry.at }}</span> · {{ entry.text }}
          </li>
        </ul>
      </div>
    </section>

    <!-- Panel langkah -->
    <section class="space-y-4">
      <!-- Armada: semua driver beserta radius & kontrol online/lokasi -->
      <div class="space-y-3 rounded-lg border bg-card p-3">
        <div class="flex items-center justify-between gap-2">
          <h2 class="text-sm font-semibold">Armada driver</h2>
          <span class="text-xs text-muted-foreground">
            radius {{ ((options?.offer_radius_meters ?? 0) / 1000).toFixed(1) }} km
          </span>
        </div>
        <p class="text-xs text-muted-foreground">
          Semua driver aktif tampil di peta beserta lingkaran jangkauannya (radius dari pengaturan
          dashboard). Klik “Lokasi” lalu klik peta untuk memindahkan driver; “Online”/“Offline”
          mengubah kesiapannya menerima order. Perubahan ini memakai jalur yang sama dengan aplikasi
          driver, jadi driver yang dinyalakan di sini benar-benar ikut penawaran order. “Tes notif”
          mengirim satu notifikasi percobaan ke perangkatnya — cara tercepat memastikan notifikasi
          tawaran benar-benar sampai sebelum menunggu order sungguhan.
        </p>

        <!-- Begitu ada pesanan masuk, tandai siapa saja yang bisa mengambilnya (dihitung
             server dengan aturan penerimaan order yang sama). -->
        <p
          v-if="eligibleDrivers"
          class="rounded-md border px-2.5 py-1.5 text-xs"
          :class="
            eligibleCount > 0
              ? 'border-emerald-500/40 bg-emerald-500/5 text-emerald-700'
              : 'border-destructive/40 bg-destructive/10 text-destructive'
          "
        >
          Pesanan <span class="font-mono">{{ order?.code }}</span
          >: {{ eligibleCount }} dari {{ eligibleDrivers.length }} driver bisa mengambil.
        </p>

        <p
          v-if="fleetPickDriverId"
          class="flex items-center justify-between gap-2 rounded-md border border-primary/40 bg-primary/5 px-2.5 py-1.5 text-xs"
        >
          <span>
            Klik peta untuk menetapkan lokasi
            {{
              options?.drivers.find((driver) => driver.id === fleetPickDriverId)?.name ?? 'driver'
            }}.
          </span>
          <button type="button" class="font-medium underline" @click="cancelFleetPick">
            Batal
          </button>
        </p>

        <p
          v-if="(options?.drivers?.length ?? 0) === 0"
          class="rounded-md border border-dashed px-3 py-4 text-center text-xs text-muted-foreground"
        >
          Belum ada driver aktif. Aktifkan driver lebih dulu dari halaman Driver.
        </p>

        <ul v-else class="max-h-64 space-y-1.5 overflow-y-auto pr-1">
          <li
            v-for="row in fleetRows"
            :key="row.driver.id"
            class="flex items-center justify-between gap-2 rounded-md border px-2.5 py-1.5 text-xs"
            :class="{
              'border-primary bg-primary/5': row.driver.id === fleetPickDriverId,
              'border-emerald-500/40': row.eligibility?.eligible,
            }"
          >
            <div class="min-w-0">
              <p class="truncate font-medium">
                {{ row.driver.name }}
                <span class="font-mono text-muted-foreground">{{ row.driver.plate_number }}</span>
              </p>
              <p class="text-muted-foreground">
                <span :class="row.driver.is_online ? 'text-emerald-600' : ''">
                  {{ row.driver.is_online ? 'online' : 'offline' }}
                </span>
                ·
                <template v-if="row.driver.last_lat !== null && row.driver.last_lng !== null">
                  {{ row.driver.last_lat.toFixed(4) }}, {{ row.driver.last_lng.toFixed(4) }}
                </template>
                <template v-else>belum ada posisi</template>
                · {{ formatRupiah(row.driver.balance) }}
              </p>
              <p
                v-if="row.eligibility"
                class="font-medium"
                :class="row.eligibility.eligible ? 'text-emerald-600' : 'text-muted-foreground'"
              >
                {{ eligibilityLabel(row.eligibility) }}
              </p>
            </div>

            <div class="flex shrink-0 items-center gap-1">
              <Button
                type="button"
                size="sm"
                variant="outline"
                :disabled="fleetBusyId === row.driver.id"
                @click="startFleetPick(row.driver.id)"
              >
                Lokasi
              </Button>
              <Button
                type="button"
                size="sm"
                variant="outline"
                title="Kirim satu notifikasi percobaan ke perangkat driver ini"
                :disabled="fleetBusyId === row.driver.id || pushTestingId !== null"
                @click="testDriverPush(row.driver)"
              >
                <Loader2 v-if="pushTestingId === row.driver.id" class="animate-spin" />
                <BellRing v-else />
                Tes notif
              </Button>
              <Button
                type="button"
                size="sm"
                :variant="row.driver.is_online ? 'outline' : 'default'"
                :disabled="fleetBusyId === row.driver.id"
                @click="toggleDriverOnline(row.driver, !row.driver.is_online)"
              >
                {{ row.driver.is_online ? 'Offline' : 'Online' }}
              </Button>
            </div>
          </li>
        </ul>
      </div>

      <p
        v-if="errorMessage"
        role="alert"
        class="rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-sm text-destructive"
      >
        {{ errorMessage }}
      </p>

      <ol class="space-y-1.5">
        <li
          v-for="step in SIMULATION_STEPS"
          :key="step.id"
          class="rounded-md border px-3 py-2 text-sm"
          :class="{
            'border-primary bg-primary/5': activeStep === step.id,
            'border-dashed text-muted-foreground': isStepPending(step.id),
          }"
        >
          <p class="font-medium">
            {{ step.id }}. {{ step.title }}
            <span v-if="step.id === 6 && stage === 'to_drop'" class="ml-1 text-xs text-primary"
              >(siap)</span
            >
          </p>
          <p class="text-xs text-muted-foreground">{{ step.description }}</p>
        </li>
      </ol>

      <div class="space-y-3 rounded-lg border bg-card p-3">
        <h2 class="text-sm font-semibold">Langkah berikutnya</h2>

        <p v-if="loading" class="text-sm text-muted-foreground">
          Memuat pilihan penumpang & driver…
        </p>

        <!-- Langkah 1: permintaan nyata dari aplikasi penumpang -->
        <div v-else-if="!state" class="space-y-3">
          <div class="space-y-2">
            <div class="flex items-center justify-between gap-2">
              <h3 class="text-xs font-semibold tracking-wide text-muted-foreground uppercase">
                Permintaan dari aplikasi penumpang
              </h3>
              <Button
                type="button"
                size="sm"
                variant="ghost"
                :disabled="busy"
                @click="loadRequests"
              >
                Muat ulang
              </Button>
            </div>

            <p
              v-if="requestsError"
              role="alert"
              class="rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-sm text-destructive"
            >
              {{ requestsError }}
            </p>

            <p
              v-else-if="requests.length === 0"
              class="rounded-md border border-dashed px-3 py-5 text-center text-sm text-muted-foreground"
            >
              Belum ada permintaan yang menunggu. Pesan perjalanan dari
              <strong>aplikasi penumpang</strong> di ponsel, lalu daftar ini terisi sendiri lewat
              kanal realtime — tidak ada penyegaran berkala yang perlu ditunggu.
            </p>

            <ul v-else class="space-y-2">
              <li
                v-for="pendingRequest in requests"
                :key="pendingRequest.id"
                class="space-y-1.5 rounded-md border p-2.5 text-sm"
              >
                <div class="flex items-start justify-between gap-2">
                  <div class="space-y-0.5">
                    <p class="font-medium">
                      <span class="font-mono text-xs">{{ pendingRequest.code }}</span>
                      · {{ pendingRequest.customer.name }}
                    </p>
                    <p class="text-xs text-muted-foreground">
                      {{ pendingRequest.pickup.address }} → {{ pendingRequest.drop.address }}
                    </p>
                    <p class="text-xs text-muted-foreground">
                      {{ pendingRequest.service_type }} · {{ pendingRequest.payment_method }} ·
                      {{ formatRupiah(pendingRequest.total) }} ·
                      {{ (pendingRequest.distance_meters / 1000).toFixed(1) }} km ·
                      {{ waitingLabel(pendingRequest.created_at) }}
                    </p>
                  </div>

                  <Button
                    type="button"
                    size="sm"
                    :disabled="busy"
                    @click="attachRequest(pendingRequest.id)"
                  >
                    <Loader2 v-if="busy" class="animate-spin" />
                    Gunakan
                  </Button>
                </div>
              </li>
            </ul>

            <p class="text-xs text-muted-foreground">
              Simulasi mengambil permintaan nyata dari aplikasi penumpang, jadi perjalanannya juga
              terlihat di ponsel penumpang — termasuk driver yang bergerak di peta mereka.
            </p>
          </div>

          <!-- Langkah 1 (cadangan): buat permintaan tanpa aplikasi penumpang -->
          <details class="rounded-md border p-2">
            <summary class="cursor-pointer text-xs font-medium">
              Buat permintaan manual (dipakai kalau aplikasi penumpang tidak tersedia)
            </summary>

            <form class="mt-3 space-y-3" @submit.prevent="createOrder">
              <div class="space-y-1">
                <label for="sim-customer" class="text-xs font-medium">Penumpang</label>
                <select
                  id="sim-customer"
                  v-model="form.customerId"
                  required
                  class="h-9 w-full rounded-md border bg-background px-2 text-sm"
                >
                  <option
                    v-for="customer in options?.customers ?? []"
                    :key="customer.id"
                    :value="customer.id"
                  >
                    {{ customer.name }} · {{ customer.phone }} · saldo
                    {{ formatRupiah(customer.balance) }}
                  </option>
                </select>
              </div>

              <div class="grid grid-cols-2 gap-2">
                <div class="space-y-1">
                  <label for="sim-service" class="text-xs font-medium">Layanan</label>
                  <select
                    id="sim-service"
                    v-model="form.serviceType"
                    class="h-9 w-full rounded-md border bg-background px-2 text-sm"
                  >
                    <option
                      v-for="service in options?.service_types ?? []"
                      :key="service"
                      :value="service"
                    >
                      {{ service }}
                    </option>
                  </select>
                </div>
                <div class="space-y-1">
                  <label for="sim-payment" class="text-xs font-medium">Metode bayar</label>
                  <select
                    id="sim-payment"
                    v-model="form.paymentMethod"
                    class="h-9 w-full rounded-md border bg-background px-2 text-sm"
                  >
                    <option
                      v-for="method in options?.payment_methods ?? []"
                      :key="method"
                      :value="method"
                    >
                      {{ method }}
                    </option>
                  </select>
                </div>
              </div>

              <fieldset class="space-y-2 rounded-md border p-2">
                <legend class="px-1 text-xs font-medium">Titik jemput</legend>
                <Input
                  v-model="form.pickupAddress"
                  placeholder="Alamat titik jemput"
                  required
                  minlength="3"
                />
                <div class="flex items-center gap-2">
                  <Input
                    v-model.number="form.pickupLat"
                    type="number"
                    step="0.000001"
                    min="-90"
                    max="90"
                    aria-label="Lintang titik jemput"
                  />
                  <Input
                    v-model.number="form.pickupLng"
                    type="number"
                    step="0.000001"
                    min="-180"
                    max="180"
                    aria-label="Bujur titik jemput"
                  />
                  <Button type="button" variant="outline" size="sm" @click="pickMode = 'pickup'"
                    >Dari peta</Button
                  >
                </div>
              </fieldset>

              <fieldset class="space-y-2 rounded-md border p-2">
                <legend class="px-1 text-xs font-medium">Titik tujuan</legend>
                <Input
                  v-model="form.dropAddress"
                  placeholder="Alamat titik tujuan"
                  required
                  minlength="3"
                />
                <div class="flex items-center gap-2">
                  <Input
                    v-model.number="form.dropLat"
                    type="number"
                    step="0.000001"
                    min="-90"
                    max="90"
                    aria-label="Lintang titik tujuan"
                  />
                  <Input
                    v-model.number="form.dropLng"
                    type="number"
                    step="0.000001"
                    min="-180"
                    max="180"
                    aria-label="Bujur titik tujuan"
                  />
                  <Button type="button" variant="outline" size="sm" @click="pickMode = 'drop'"
                    >Dari peta</Button
                  >
                </div>
              </fieldset>

              <Input
                v-model="form.voucherCode"
                placeholder="Kode voucher (opsional)"
                maxlength="32"
              />

              <Button type="submit" :disabled="busy || !form.customerId">
                <Loader2 v-if="busy" class="animate-spin" />
                Buat permintaan penumpang
              </Button>
            </form>
          </details>
        </div>

        <!-- Langkah 2 -->
        <form v-else-if="stage === 'assign'" class="space-y-3" @submit.prevent="assignDriver">
          <p class="text-sm text-muted-foreground">
            Permintaan <span class="font-mono">{{ order?.code }}</span> dari
            {{ order?.customer?.name ?? 'penumpang' }} siap. Pilih driver dan tentukan titik
            awalnya, lalu ACC — penumpang akan melihat driver yang sama di aplikasinya.
          </p>

          <div class="space-y-1">
            <label for="sim-driver" class="text-xs font-medium">Driver</label>
            <select
              id="sim-driver"
              v-model="driverChoice.driverId"
              required
              class="h-9 w-full rounded-md border bg-background px-2 text-sm"
              @change="
                driverChoice.lat = selectedDriver?.last_lat ?? driverChoice.lat;
                driverChoice.lng = selectedDriver?.last_lng ?? driverChoice.lng;
              "
            >
              <option value="" disabled>Pilih driver</option>
              <option v-for="driver in options?.drivers ?? []" :key="driver.id" :value="driver.id">
                {{ driver.name }} · {{ driver.plate_number }} · saldo
                {{ formatRupiah(driver.balance) }}{{ eligibilitySuffix(driver.id) }}
              </option>
            </select>
          </div>

          <div class="flex items-center gap-2">
            <Input
              v-model.number="driverChoice.lat"
              type="number"
              step="0.000001"
              min="-90"
              max="90"
              aria-label="Lintang titik awal driver"
            />
            <Input
              v-model.number="driverChoice.lng"
              type="number"
              step="0.000001"
              min="-180"
              max="180"
              aria-label="Bujur titik awal driver"
            />
            <Button type="button" variant="outline" size="sm" @click="pickMode = 'driver'"
              >Dari peta</Button
            >
          </div>

          <p
            v-if="selectedDriver && driverChoice.lat === 0 && driverChoice.lng === 0"
            class="text-xs text-muted-foreground"
          >
            Driver ini belum punya posisi terakhir — klik “Dari peta” untuk menentukan titik
            awalnya.
          </p>

          <Button type="submit" :disabled="busy || !driverChoice.driverId">
            <Loader2 v-if="busy" class="animate-spin" />
            ACC & tugaskan driver
          </Button>
        </form>

        <!-- Langkah 4 & 6 -->
        <div v-else class="space-y-3">
          <Button
            v-if="stage === 'pickup' || (stage === 'to_pickup' && legArrived)"
            :disabled="busy"
            @click="confirmPickup"
          >
            <Loader2 v-if="busy" class="animate-spin" />
            Konfirmasi penjemputan
          </Button>

          <template v-if="stage === 'to_drop'">
            <Button
              v-if="legArrived || traveled > 0"
              variant="default"
              :disabled="busy || running"
              @click="completeTrip"
            >
              <Loader2 v-if="busy" class="animate-spin" />
              Selesaikan perjalanan &amp; hitung uang
            </Button>
            <p v-else class="text-sm text-muted-foreground">
              Tekan “Mulai pergerakan” di peta untuk mengantar penumpang ke titik tujuan.
            </p>
          </template>

          <p
            v-if="stage === 'to_pickup' && !legArrived && !running"
            class="text-sm text-muted-foreground"
          >
            Tekan “Mulai pergerakan” untuk menggerakkan driver ke titik jemput.
          </p>

          <div
            v-if="stage === 'settled'"
            class="space-y-2 rounded-md border border-emerald-500/40 bg-emerald-500/5 p-3 text-sm"
          >
            <p class="font-medium">Perjalanan selesai.</p>
            <p v-if="state?.money">
              Metode {{ state.money.payment_method }} · biaya layanan
              {{ formatRupiah(state.money.platform_fee) }} ·
              <template v-if="state.money.payment_method === 'connectpay'">
                penumpang terpotong {{ formatRupiah(state.money.paid_amount) }}, driver menerima
                {{ formatRupiah(state.money.driver_earning) }}.
              </template>
              <template v-else>
                driver dipotong {{ formatRupiah(state.money.driver_charge) }}.
              </template>
            </p>
            <p v-if="state?.money" class="text-xs text-muted-foreground">
              Saldo penumpang {{ formatRupiah(state.money.customer_balance) }} · saldo driver
              {{ formatRupiah(state.money.driver_balance) }}
            </p>
          </div>

          <div
            v-if="stage === 'cancelled'"
            class="rounded-md border border-destructive/40 bg-destructive/5 p-3 text-sm text-destructive"
          >
            Order dibatalkan. {{ order?.cancel?.reason ?? '' }}
          </div>
        </div>

        <!-- Ringkasan uang -->
        <div v-if="state?.money" class="space-y-2 border-t pt-3">
          <h3 class="text-xs font-semibold tracking-wide text-muted-foreground uppercase">
            Uang
            {{ state.money.settlement_state === 'settled' ? '(sudah dibukukan)' : '(perkiraan)' }}
          </h3>
          <dl class="grid grid-cols-2 gap-x-3 gap-y-1 text-xs">
            <dt class="text-muted-foreground">Biaya layanan</dt>
            <dd class="text-right tabular-nums">{{ formatRupiah(state.money.platform_fee) }}</dd>
            <dt class="text-muted-foreground">Nilai transaksi</dt>
            <dd class="text-right tabular-nums">{{ formatRupiah(state.money.paid_amount) }}</dd>
            <dt class="text-muted-foreground">Driver menerima</dt>
            <dd class="text-right tabular-nums">{{ formatRupiah(state.money.driver_earning) }}</dd>
            <dt class="text-muted-foreground">Driver ditagih</dt>
            <dd class="text-right tabular-nums">{{ formatRupiah(state.money.driver_charge) }}</dd>
            <dt class="text-muted-foreground">Saldo penumpang</dt>
            <dd class="text-right tabular-nums">
              {{ formatRupiah(state.money.customer_balance) }}
              <span
                v-if="
                  state.money.settlement_state === 'preview' &&
                  state.money.payment_method === 'connectpay'
                "
                class="text-muted-foreground"
              >
                → {{ formatRupiah(state.money.customer_balance_after) }}
              </span>
            </dd>
            <dt class="text-muted-foreground">Saldo driver</dt>
            <dd class="text-right tabular-nums">
              {{ formatRupiah(state.money.driver_balance) }}
              <span v-if="state.money.settlement_state === 'preview'" class="text-muted-foreground">
                → {{ formatRupiah(state.money.driver_balance_after) }}
              </span>
            </dd>
          </dl>

          <p
            v-if="!state.money.sufficient"
            class="rounded-md border border-destructive/40 bg-destructive/10 px-2 py-1.5 text-xs text-destructive"
          >
            Saldo driver tidak cukup untuk biaya layanan order tunai. Top up dulu — perjalanan tidak
            bisa diselesaikan sebelum itu.
          </p>

          <form class="flex items-center gap-2" @submit.prevent="submitTopUp">
            <select
              v-model="topUp.target"
              class="h-9 rounded-md border bg-background px-2 text-xs"
              aria-label="Pemilik dompet"
            >
              <option value="driver">Driver</option>
              <option value="customer">Penumpang</option>
            </select>
            <Input
              v-model="topUp.amount"
              class="h-9"
              inputmode="numeric"
              aria-label="Nominal top up"
            />
            <Button type="submit" size="sm" variant="outline" :disabled="busy">
              <Wallet />
              Top up
            </Button>
          </form>
        </div>

        <!-- Pembatalan -->
        <form
          v-if="state && stage !== 'settled' && stage !== 'cancelled'"
          class="space-y-2 border-t pt-3"
          @submit.prevent="cancelOrder"
        >
          <label for="sim-cancel" class="text-xs font-medium">Batalkan simulasi</label>
          <Textarea
            id="sim-cancel"
            v-model="cancelReason"
            rows="2"
            minlength="5"
            maxlength="280"
            placeholder="Alasan pembatalan (minimal 5 karakter)"
          />
          <Button
            type="submit"
            size="sm"
            variant="destructive"
            :disabled="busy || cancelReason.trim().length < 5"
          >
            <Ban />
            Batalkan order
          </Button>
        </form>

        <Button
          v-if="stage === 'settled' || stage === 'cancelled'"
          type="button"
          variant="outline"
          class="w-full"
          @click="resetSimulation"
        >
          <Plus />
          Mulai simulasi baru
        </Button>
      </div>
    </section>
  </div>
</template>
