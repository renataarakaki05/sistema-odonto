import react from '@vitejs/plugin-react'
import { defineConfig } from 'vitest/config'

// https://vite.dev/config/
export default defineConfig({
  plugins: [react()],
  server: {
    // En desarrollo, /api va a la API de ASP.NET Core (perfil "http" de launchSettings).
    // En producción el frontend y la API comparten dominio, así que no hace falta CORS.
    proxy: {
      '/api': 'http://localhost:5264',
    },
  },
  test: {
    environment: 'jsdom',
    setupFiles: ['./src/pruebas/configuracion.ts'],
  },
})
