import { ErrorApi, pedir } from './cliente'

export type Usuario = { id: number; nombre: string; rol: 'Odontologa' | 'Recepcionista' }
export type SiguientePaso = 'configurar-app' | 'codigo'
export type ConfiguracionApp = { secretoBase32: string; uri: string }

export async function ingresar(email: string, contrasena: string): Promise<SiguientePaso> {
  const r = await pedir<{ paso: SiguientePaso }>('/api/auth/ingresar', { metodo: 'POST', cuerpo: { email, contrasena } })
  return r.paso
}

export const obtenerConfiguracionApp = () => pedir<ConfiguracionApp>('/api/auth/app-autenticacion')

export const enviarCodigo = (codigo: string) =>
  pedir<Usuario>('/api/auth/codigo', { metodo: 'POST', cuerpo: { codigo } })

export const salir = () => pedir<void>('/api/auth/salir', { metodo: 'POST' })

/** La usuaria con sesión abierta, o null si no hay sesión. */
export async function usuarioActual(): Promise<Usuario | null> {
  try {
    return await pedir<Usuario>('/api/auth/yo')
  } catch (e) {
    if (e instanceof ErrorApi && e.estado === 401) return null
    throw e
  }
}
