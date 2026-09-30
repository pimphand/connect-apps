import { describe, expect, it } from 'vitest';

import { detectImage, imageExtensionFor } from '@/lib/image';

import { jpeg, png, webpExtended, webpLossy, webpLossless, writeAscii } from './fixtures/images';

describe('detectImage', () => {
  it('membaca dimensi WebP lossy', () => {
    expect(detectImage(webpLossy(1280, 720))).toEqual({
      mime: 'image/webp',
      width: 1280,
      height: 720,
    });
  });

  it('membaca dimensi WebP lossless', () => {
    expect(detectImage(webpLossless(1600, 1200))).toEqual({
      mime: 'image/webp',
      width: 1600,
      height: 1200,
    });
  });

  it('membaca dimensi WebP extended', () => {
    expect(detectImage(webpExtended(3024, 4032))).toEqual({
      mime: 'image/webp',
      width: 3024,
      height: 4032,
    });
  });

  it('membaca dimensi PNG', () => {
    expect(detectImage(png(1080, 1920))).toEqual({
      mime: 'image/png',
      width: 1080,
      height: 1920,
    });
  });

  it('membaca dimensi JPEG yang punya segmen lain sebelum SOF', () => {
    expect(detectImage(jpeg(800, 600))).toEqual({
      mime: 'image/jpeg',
      width: 800,
      height: 600,
    });
  });

  it('menolak byte yang bukan gambar', () => {
    expect(detectImage(new TextEncoder().encode('%PDF-1.4 dokumen biasa'))).toBeNull();
    expect(detectImage(new Uint8Array(0))).toBeNull();
    expect(detectImage(new Uint8Array([0xff, 0xd8]))).toBeNull();
  });

  it('menolak berkas yang menyamar jadi WebP tapi terpotong', () => {
    // RIFF/WEBP benar, tetapi ekornya hilang sehingga dimensinya tidak ada di berkas.
    const truncated = new Uint8Array(20);
    writeAscii(truncated, 0, 'RIFF');
    writeAscii(truncated, 8, 'WEBP');
    writeAscii(truncated, 12, 'VP8 ');

    expect(detectImage(truncated)).toBeNull();
  });

  it('menolak RIFF yang bukan WebP', () => {
    const wav = new Uint8Array(32);
    writeAscii(wav, 0, 'RIFF');
    writeAscii(wav, 8, 'WAVE');

    expect(detectImage(wav)).toBeNull();
  });

  it('tidak tertukar antara tanda tangan PNG dan WebP', () => {
    expect(detectImage(png(64, 64))?.mime).toBe('image/png');
    expect(detectImage(webpLossy(64, 64))?.mime).toBe('image/webp');
  });
});

describe('imageExtensionFor', () => {
  it('memberi ekstensi yang cocok untuk tiap format', () => {
    expect(imageExtensionFor('image/webp')).toBe('webp');
    expect(imageExtensionFor('image/jpeg')).toBe('jpg');
    expect(imageExtensionFor('image/png')).toBe('png');
  });
});
