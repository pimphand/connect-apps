<script setup lang="ts">
import { Check, Clock, Info, Minus, Navigation, X } from '@lucide/vue';
import type { Component } from 'vue';
import { computed } from 'vue';

import { Badge } from '@/components/ui/badge';
import { STATUS_TONE_CLASSES, type StatusTone } from '@/lib/order-status';
import { cn } from '@/lib/utils';

/**
 * Badge status tunggal untuk seluruh dashboard. Nada menentukan warna **dan** ikon, jadi
 * artinya konsisten di semua tabel tanpa tiap halaman menulis kelasnya sendiri. Ikon
 * membuat maknanya tetap terbaca tanpa mengandalkan warna saja (aksesibilitas).
 */
const props = defineProps<{
  label: string;
  tone: StatusTone;
}>();

const ICONS: Record<StatusTone, Component> = {
  success: Check,
  warning: Clock,
  info: Info,
  destructive: X,
  primary: Navigation,
  muted: Minus,
};

const icon = computed(() => ICONS[props.tone]);
</script>

<template>
  <Badge :class="cn('gap-1 border-transparent', STATUS_TONE_CLASSES[props.tone])">
    <component :is="icon" class="size-3" aria-hidden="true" />
    {{ props.label }}
  </Badge>
</template>
