import js from '@eslint/js';
import { defineConfig } from 'eslint/config';
import pluginVue from 'eslint-plugin-vue';
import tseslint from 'typescript-eslint';

export default defineConfig(
  {
    // File .astro diperiksa lewat `bun run check` (astro check), bukan ESLint.
    ignores: [
      'dist/**',
      '.astro/**',
      'node_modules/**',
      'drizzle/**',
      '**/*.astro',
      'coverage/**',
      // Tipe yang dibuat `wrangler types` (berisi eslint-disable bawaan).
      'worker-configuration.d.ts',
    ],
  },
  js.configs.recommended,
  ...tseslint.configs.recommended,
  ...pluginVue.configs['flat/recommended'],
  {
    files: ['**/*.vue'],
    languageOptions: {
      parserOptions: {
        parser: tseslint.parser,
        extraFileExtensions: ['.vue'],
        ecmaVersion: 2023,
        sourceType: 'module',
      },
    },
  },
  {
    rules: {
      'no-console': 'error',
      'no-unused-vars': 'off',
      '@typescript-eslint/no-explicit-any': 'error',
      '@typescript-eslint/no-unused-vars': ['error', { argsIgnorePattern: '^_' }],
      'vue/multi-word-component-names': 'off',
      'vue/require-default-prop': 'off',
      'vue/attributes-order': 'off',
      'vue/max-attributes-per-line': 'off',
      'vue/html-self-closing': 'off',
      'vue/singleline-html-element-content-newline': 'off',
      'vue/html-indent': 'off',
      'vue/html-closing-bracket-newline': 'off',
      'vue/first-attribute-linebreak': 'off',
      'vue/multiline-html-element-content-newline': 'off',
    },
  },
  {
    // Logger terstruktur dan skrip CLI memang menulis ke stdout.
    files: ['src/lib/logging.ts', 'src/db/seed.ts', 'scripts/**/*.ts'],
    rules: { 'no-console': 'off' },
  },
  {
    // Runtime container (docker/serve.mjs) dijalankan di Node/Bun: pakai global
    // Node dan menulis log ke stdout, seperti skrip scripts/ di atas.
    files: ['docker/**/*.{mjs,js,cjs}'],
    languageOptions: {
      globals: { process: 'readonly', console: 'readonly' },
    },
    rules: { 'no-console': 'off' },
  },
);
