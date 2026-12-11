import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// Local dev only. In the cluster, nginx proxies /api to the order-service
// Service (see nginx.conf) — the browser never calls the backend directly.
export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: {
      '/api': {
        target: process.env.VITE_API_PROXY || 'http://localhost:8080',
        changeOrigin: true,
      },
    },
  },
})
