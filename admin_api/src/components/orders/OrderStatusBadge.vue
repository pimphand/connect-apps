<script setup lang="ts">
import { computed } from 'vue';

import StatusBadge from '@/components/dashboard/StatusBadge.vue';
import { orderStatusPresentation } from '@/lib/order-status';
import type { OrderStatus } from '@/types/orders';

const props = defineProps<{
  status: OrderStatus;
}>();

const presentation = computed(() => orderStatusPresentation(props.status));
</script>

<template>
  <StatusBadge :label="presentation.label" :tone="presentation.tone" />
</template>
