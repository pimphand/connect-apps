<script setup lang="ts">
import { computed } from 'vue';

import { Badge } from '@/components/ui/badge';
import { cn } from '@/lib/utils';
import { orderStatusPresentation } from '@/lib/order-status';
import type { OrderStatus } from '@/types/orders';

const props = defineProps<{
  status: OrderStatus;
}>();

const presentation = computed(() => orderStatusPresentation(props.status));
</script>

<template>
  <Badge :class="cn('border-transparent', presentation.className)">
    {{ presentation.label }}
  </Badge>
</template>
