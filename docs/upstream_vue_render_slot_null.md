# Laporan upstream: `renderSlot` gagal saat instance render null (`astro dev`)

Draf laporan untuk repositori `vuejs/core`. Belum dikirim; ini teks yang bisa disalin apa adanya.
Temuan lengkapnya ada di `admin_api/PROGRESS.md` bagian **P15**.

## Ringkasan

Di `astro dev` (SSR lewat Node, build **dev** Vue), merender komponen Vue yang meneruskan slot
ke komponen tanpa `ssrRender` — mis. `Primitive` milik reka-ui, yang dipakai setiap komponen
shadcn-vue (`Badge`, `Button`, …) — melempar:

```
TypeError: Cannot read properties of null (reading 'ce')
    at renderSlot (@vue/runtime-core/dist/runtime-core.esm-bundler.js:3323)
    at <komponen pemakai>:<baris slot>
    at normalizeChildren (@vue/runtime-core/dist/runtime-core.esm-bundler.js:8066)
    at createBaseVNode (@vue/runtime-core/dist/runtime-core.esm-bundler.js:7856)
```

`renderSlot` diawali dengan `currentRenderingInstance.ce`, dan pada rantai ini
`currentRenderingInstance` bernilai `null`.

## Mengapa ini hanya muncul di build dev

Build **produksi** menangani halaman yang sama dengan benar — diduga karena perbedaan perilaku
dev/produksi di Vue, bukan karena kode pemanggilnya berbeda. Karena galat dilempar di tengah
render, dan di Astro aliran respons sudah terkirim dengan status 200, hasilnya adalah **halaman
kosong tanpa pesan galat** — jenis kegagalan yang mahal untuk dilacak.

## Repro minimal

```vue
<!-- SlotForward.vue -->
<script setup lang="ts">
import { Primitive } from 'reka-ui';
</script>
<template>
  <Primitive><slot /></Primitive>
</template>
```

```astro
---
import SlotForward from '../components/SlotForward.vue';
export const prerender = false;
---
<html><body><SlotForward>isi</SlotForward></body></html>
```

Penajaman (semuanya di `astro dev`):

| Bentuk | Hasil |
| --- | --- |
| `<Primitive>teks</Primitive>` | normal |
| `<div><slot/></div>` | normal |
| `<Primitive v-bind="reactiveOmit(props,'class')">teks</Primitive>` | normal |
| `<Primitive><slot/></Primitive>` | galat di atas |

## Perbaikan yang sudah diverifikasi

Menjaga baris tersebut terhadap instance null:

```js
if (currentRenderingInstance && (currentRenderingInstance.ce || …)) { … }
```

Dengan penjaga itu, seluruh dashboard Astro (yang sebelumnya kosong) terender penuh:
halaman 104 KB dan 144 KB, 20 badge terender, nol peringatan.

## Lingkungan

```
vue                     3.5.43   (versi terbaru saat laporan ini ditulis)
@vue/server-renderer    3.5.43
astro                   7.3.5
@astrojs/vue            7.0.3    (versi terbaru saat laporan ini ditulis)
reka-ui                 2.10.5
```
