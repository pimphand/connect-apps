<script setup lang="ts">
import { Loader2, Search, Truck } from '@lucide/vue';
import { computed, onBeforeUnmount, ref, watch } from 'vue';

import { Button } from '@/components/ui/button';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Skeleton } from '@/components/ui/skeleton';
import { SERVICE_TYPE_LABELS } from '@/lib/order-status';

interface DriverOption {
  id: string;
  name: string;
  phone: string;
  vehicle_type: string;
  plate_number: string;
  is_online: boolean;
}

type LoadState = 'idle' | 'loading' | 'ready' | 'error';

const props = defineProps<{
  actionUrl: string;
  currentDriverId: string | null;
  serviceType: string;
}>();

// Kendaraan yang melayani tiap layanan — salinan kecil dari `SERVICE_VEHICLE_TYPE` di
// `types/orders.ts`. Disalin karena komponen ini berjalan di browser dan tidak boleh
// mengimpor modul server; satu-satunya tempat kebenarannya tetap ada di server, dan server
// menolak penugasan yang tidak cocok (`ORDER_VEHICLE_MISMATCH`).
const REQUIRED_VEHICLE: Record<string, string> = { ojek: 'motor', motor: 'motor', car: 'car' };

const open = ref(false);
const search = ref('');
const drivers = ref<DriverOption[]>([]);
const loadState = ref<LoadState>('idle');
const errorMessage = ref('');
const selectedDriverId = ref<string | null>(props.currentDriverId);

let debounceTimer: ReturnType<typeof setTimeout> | null = null;

// Hanya driver dengan kendaraan yang cocok supaya staf tidak memilih penugasan yang pasti
// ditolak server. Layanan tak dikenal tidak disaring (biar server yang memutuskan).
const eligibleDrivers = computed(() => {
  const required = REQUIRED_VEHICLE[props.serviceType];
  return required ? drivers.value.filter((driver) => driver.vehicle_type === required) : drivers.value;
});

const canSubmit = computed(() => selectedDriverId.value !== null && loadState.value !== 'loading');
const emptyMessage = computed(() =>
  search.value.trim().length > 0
    ? 'Tidak ada driver kendaraan yang cocok dengan pencarian ini.'
    : 'Belum ada driver dengan kendaraan yang sesuai. Verifikasi dokumen driver lebih dulu.',
);

async function loadDrivers() {
  loadState.value = 'loading';
  errorMessage.value = '';

  try {
    const params = new URLSearchParams({ status: 'active', limit: '50' });
    const term = search.value.trim();
    if (term.length >= 2) params.set('search', term);

    const response = await fetch(`/api/v1/admin/drivers?${params.toString()}`, {
      headers: { Accept: 'application/json' },
    });
    const body = (await response.json()) as {
      data?: DriverOption[];
      error?: { message?: string };
    };

    if (!response.ok || !body.data) {
      throw new Error(body.error?.message ?? 'Gagal memuat daftar driver.');
    }

    drivers.value = body.data;
    loadState.value = 'ready';
  } catch (error) {
    errorMessage.value =
      error instanceof Error ? error.message : 'Gagal memuat daftar driver. Coba lagi.';
    loadState.value = 'error';
  }
}

watch(open, (isOpen) => {
  if (isOpen && loadState.value !== 'ready') void loadDrivers();
});

watch(search, (value) => {
  if (debounceTimer) clearTimeout(debounceTimer);
  if (value.trim().length > 0 && value.trim().length < 2) return;

  debounceTimer = setTimeout(() => void loadDrivers(), 300);
});

onBeforeUnmount(() => {
  if (debounceTimer) clearTimeout(debounceTimer);
});
</script>

<template>
  <Dialog v-model:open="open">
    <DialogTrigger as-child>
      <Button variant="outline" size="sm">
        <Truck />
        {{ props.currentDriverId ? 'Ganti driver' : 'Tugaskan driver' }}
      </Button>
    </DialogTrigger>

    <DialogContent>
      <DialogHeader>
        <DialogTitle>Tugaskan driver</DialogTitle>
        <DialogDescription>
          Hanya driver berstatus aktif yang bisa ditugaskan. Aksi ini tercatat di audit log.
        </DialogDescription>
      </DialogHeader>

      <div class="space-y-3">
        <div class="relative">
          <Search class="absolute top-2.5 left-2.5 size-4 text-muted-foreground" aria-hidden="true" />
          <Input
            v-model="search"
            class="pl-8"
            type="search"
            placeholder="Cari nama, telepon, atau nomor polisi"
            aria-label="Cari driver"
          />
        </div>

        <div v-if="loadState === 'loading'" class="space-y-2" aria-live="polite">
          <p class="text-xs text-muted-foreground">Memuat daftar driver…</p>
          <Skeleton v-for="row in 3" :key="row" class="h-12 w-full" />
        </div>

        <p v-else-if="loadState === 'error'" role="alert" class="rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-sm text-destructive">
          {{ errorMessage }}
          <button type="button" class="ml-1 font-medium underline" @click="loadDrivers">Coba lagi</button>
        </p>

        <p v-else-if="eligibleDrivers.length === 0" class="rounded-md border border-dashed px-3 py-6 text-center text-sm text-muted-foreground">
          {{ emptyMessage }}
        </p>

        <form v-else method="post" :action="props.actionUrl" class="space-y-3">
          <input type="hidden" name="action" value="assign" />
          <input type="hidden" name="driver_id" :value="selectedDriverId ?? ''" />

          <ul role="radiogroup" aria-label="Pilih driver" class="max-h-72 space-y-1 overflow-y-auto pr-1">
            <li v-for="driver in eligibleDrivers" :key="driver.id">
              <label
                class="flex cursor-pointer items-center gap-3 rounded-md border px-3 py-2 text-sm hover:bg-accent"
                :class="selectedDriverId === driver.id ? 'border-primary bg-accent/60' : ''"
              >
                <input
                  v-model="selectedDriverId"
                  type="radio"
                  name="driver_option"
                  :value="driver.id"
                  class="size-4"
                />
                <span class="flex-1">
                  <span class="block font-medium">{{ driver.name }}</span>
                  <span class="block text-xs text-muted-foreground">
                    {{ SERVICE_TYPE_LABELS[driver.vehicle_type] ?? driver.vehicle_type }} ·
                    {{ driver.plate_number }} · {{ driver.phone }}
                  </span>
                </span>
                <span class="text-xs" :class="driver.is_online ? 'text-success' : 'text-muted-foreground'">
                  {{ driver.is_online ? 'Online' : 'Offline' }}
                </span>
              </label>
            </li>
          </ul>

          <DialogFooter>
            <Button type="submit" :disabled="!canSubmit">
              <Loader2 v-if="loadState === 'loading'" class="animate-spin" />
              Simpan penugasan
            </Button>
          </DialogFooter>
        </form>
      </div>
    </DialogContent>
  </Dialog>
</template>
