import { vi } from 'vitest'

export type Ruta = (cuerpo: unknown) => Response | Promise<Response>

export const json = (cuerpo: unknown, status = 200) => new Response(JSON.stringify(cuerpo), { status })
export const problema = (detail: string, status: number, errors?: Record<string, string[]>) =>
  json({ detail, ...(errors ? { errors } : {}) }, status)

/** Simula la API: cada clave es "MÉTODO /ruta" (con la query, si la hay). Devuelve las llamadas hechas. */
export function simularApi(rutas: Record<string, Ruta>) {
  const llamadas: { clave: string; cuerpo: unknown }[] = []
  vi.stubGlobal(
    'fetch',
    vi.fn(async (url: string, init?: RequestInit) => {
      const clave = `${init?.method ?? 'GET'} ${url}`
      // Un formulario con archivo se ve como objeto { campo: valor }.
      const cuerpo =
        init?.body instanceof FormData ? Object.fromEntries(init.body) : init?.body ? JSON.parse(init.body as string) : undefined
      llamadas.push({ clave, cuerpo })
      const ruta = rutas[clave]
      return ruta ? ruta(cuerpo) : new Response('', { status: 404 })
    }),
  )
  return llamadas
}
