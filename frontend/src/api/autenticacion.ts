import { ErrorApi, pedir } from './cliente'

export type Usuario = { id: number; nombre: string; rol: 'Odontologa' | 'Recepcionista' }

export const ingresar = (email: string, contrasena: string) =>
  pedir<Usuario>('/api/auth/ingresar', { metodo: 'POST', cuerpo: { email, contrasena } })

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
