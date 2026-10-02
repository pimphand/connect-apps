<script setup lang="ts">
import {
  BadgeDollarSign,
  LayoutDashboard,
  ScrollText,
  Settings,
  ShoppingBag,
  Ticket,
  Truck,
  Users,
  Wallet,
} from '@lucide/vue';
import type { Component } from 'vue';
import { computed } from 'vue';

import type { NavItem, NavIcon } from '@/lib/navigation';
import {
  SidebarGroup,
  SidebarGroupLabel,
  SidebarMenu,
  SidebarMenuBadge,
  SidebarMenuButton,
  SidebarMenuItem,
} from '@/components/ui/sidebar';

const props = defineProps<{
  items: NavItem[];
}>();

const ICONS: Record<NavIcon, Component> = {
  dashboard: LayoutDashboard,
  orders: ShoppingBag,
  drivers: Truck,
  customers: Users,
  vouchers: Ticket,
  payments: Wallet,
  topups: BadgeDollarSign,
  settings: Settings,
  audit: ScrollText,
};

const groups = computed(() => {
  const map = new Map<string, NavItem[]>();

  for (const item of props.items) {
    const bucket = map.get(item.group) ?? [];
    bucket.push(item);
    map.set(item.group, bucket);
  }

  return [...map.entries()].map(([label, groupItems]) => ({ label, groupItems }));
});
</script>

<template>
  <SidebarGroup v-for="group in groups" :key="group.label">
    <SidebarGroupLabel>{{ group.label }}</SidebarGroupLabel>
    <SidebarMenu>
      <SidebarMenuItem v-for="item in group.groupItems" :key="item.url">
        <SidebarMenuButton
          as-child
          :is-active="item.active"
          :tooltip="item.badge ? `${item.title} (${item.badge})` : item.title"
        >
          <a :href="item.url">
            <component :is="ICONS[item.icon]" />
            <span>{{ item.title }}</span>
          </a>
        </SidebarMenuButton>
        <!-- Nada warning = sama artinya dengan badge status: ada yang menunggu tindakan. -->
        <SidebarMenuBadge v-if="item.badge" class="bg-warning text-warning-foreground">
          {{ item.badge }}
        </SidebarMenuBadge>
      </SidebarMenuItem>
    </SidebarMenu>
  </SidebarGroup>
</template>
