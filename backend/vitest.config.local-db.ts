import { defineConfig } from 'vitest/config';
import './test/local-postgres/target.js';

export default defineConfig({
  test: {
    include: ['test/local-postgres/**/*.dbtest.ts'],
    fileParallelism: false,
    testTimeout: 30_000,
    hookTimeout: 30_000,
  },
});
