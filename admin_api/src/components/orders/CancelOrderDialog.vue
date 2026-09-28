<script setup lang="ts">
import { computed, ref } from 'vue';

import { Button } from '@/components/ui/button';
import {
  AlertDialog,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
  AlertDialogTrigger,
} from '@/components/ui/alert-dialog';
import { Textarea } from '@/components/ui/textarea';

const props = defineProps<{
  actionUrl: string;
  orderCode: string;
}>();

const reason = ref('');
const isValid = computed(() => reason.value.trim().length >= 5);
</script>

<template>
  <AlertDialog>
    <AlertDialogTrigger as-child>
      <Button variant="destructive" size="sm">Batalkan order</Button>
    </AlertDialogTrigger>

    <AlertDialogContent>
      <AlertDialogHeader>
        <AlertDialogTitle>Batalkan order {{ props.orderCode }}?</AlertDialogTitle>
        <AlertDialogDescription>
          Penumpang dan driver akan melihat order ini dibatalkan. Alasan yang Anda tulis tersimpan di
          audit log dan tidak bisa dihapus.
        </AlertDialogDescription>
      </AlertDialogHeader>

      <form method="post" :action="props.actionUrl" class="space-y-4">
        <input type="hidden" name="action" value="cancel" />

        <div class="space-y-1.5">
          <label for="cancel-reason" class="text-sm font-medium">Alasan pembatalan</label>
          <Textarea
            id="cancel-reason"
            v-model="reason"
            name="reason"
            rows="3"
            required
            minlength="5"
            maxlength="280"
            placeholder="Contoh: penumpang tidak bisa dihubungi setelah 3 kali percobaan"
          />
          <p class="text-xs text-muted-foreground">Minimal 5 karakter, maksimal 280 karakter.</p>
        </div>

        <AlertDialogFooter>
          <AlertDialogCancel type="button">Batal</AlertDialogCancel>
          <Button type="submit" variant="destructive" :disabled="!isValid">Batalkan order</Button>
        </AlertDialogFooter>
      </form>
    </AlertDialogContent>
  </AlertDialog>
</template>
