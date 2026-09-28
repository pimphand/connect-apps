<script setup lang="ts">
import { Toaster } from '@/components/ui/sonner';
import { SidebarInset, SidebarProvider } from '@/components/ui/sidebar';

import AppSidebar from './AppSidebar.vue';

import type { NavItem } from '@/lib/navigation';

const props = defineProps<{
  items: NavItem[];
  staff: { name: string; email: string; role: string };
  roleLabel: string;
  appName: string;
  city: string;
}>();
</script>

<template>
  <SidebarProvider>
    <AppSidebar
      :items="props.items"
      :staff="props.staff"
      :role-label="props.roleLabel"
      :app-name="props.appName"
      :city="props.city"
    />
    <SidebarInset>
      <slot />
    </SidebarInset>
  </SidebarProvider>
  <Toaster position="top-right" :rich-colors="true" />
</template>
