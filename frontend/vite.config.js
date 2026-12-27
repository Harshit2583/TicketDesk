import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// In production, CloudFront routes /api/* to the ALB so the frontend always
// uses relative /api/* URLs. During local development, Vite proxies /api/*
// to the local Spring Boot backend running on port 8080.
export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: {
      '/api': {
        target: 'http://localhost:8080',
        changeOrigin: true,
      },
    },
  },
  build: {
    outDir: 'dist',
    sourcemap: false,
  },
});
