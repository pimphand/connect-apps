<script setup lang="ts">
import { Radio } from '@lucide/vue';

import NavMain from './NavMain.vue';
import NavUser from './NavUser.vue';

import type { NavItem } from '@/lib/navigation';
import type { SidebarProps } from '@/components/ui/sidebar';
import {
  Sidebar,
  SidebarContent,
  SidebarFooter,
  SidebarHeader,
  SidebarMenu,
  SidebarMenuButton,
  SidebarMenuItem,
  SidebarRail,
} from '@/components/ui/sidebar';

const props = withDefaults(defineProps<SidebarProps & {
  items: NavItem[];
  staff: { name: string; email: string; role: string };
  roleLabel: string;
  appName: string;
  city: string;
}>(), {
  collapsible: 'icon',
});
</script>

<template>
  <Sidebar v-bind="props">
    <SidebarHeader>
      <SidebarMenu>
        <SidebarMenuItem>
          <SidebarMenuButton size="lg" as-child>
            <a href="/dashboard">
              <div
                class="flex aspect-square size-8 items-center justify-center rounded-lg bg-sidebar-primary text-sidebar-primary-foreground"
              >
                <Radio class="size-4" />
              </div>
              <div class="grid flex-1 text-left text-sm leading-tight">
                <span class="truncate font-medium">{{ props.appName }} Admin</span>
                <span class="truncate text-xs text-muted-foreground">{{ props.city }}</span>
              </div>
            </a>
          </SidebarMenuButton>
        </SidebarMenuItem>
      </SidebarMenu>
    </SidebarHeader>
    <SidebarContent>
      <NavMain :items="props.items" />
    </SidebarContent>
    <SidebarFooter>
      <NavUser :staff="props.staff" :role-label="props.roleLabel" />
    </SidebarFooter>
    <SidebarRail />
  </Sidebar>
</template>
