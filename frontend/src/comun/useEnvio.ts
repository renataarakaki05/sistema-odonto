import { useState } from 'react'
import { ErrorApi } from '../api/cliente'

/** Mensaje para mostrar de un error de la API: el del campo si lo hay (más concreto), si no el general. */
export const mensajeDeError = (e: unknown) =>
  e instanceof ErrorApi ? (Object.values(e.errores)[0] ?? e.message) : 'Ocurrió un error inesperado.'

/** Estado de un envío a la API: si está en curso y el error que devolvió. */
export function useEnvio() {
  const [enviando, setEnviando] = useState(false)
  const [error, setError] = useState<string | null>(null)

  /** Ejecuta la acción; devuelve true si salió bien. */
  async function ejecutar(accion: () => Promise<unknown>): Promise<boolean> {
    setEnviando(true)
    setError(null)
    try {
      await accion()
      return true
    } catch (e) {
      setError(mensajeDeError(e))
      return false
    } finally {
      setEnviando(false)
    }
  }

  return { enviando, error, ejecutar, limpiarError: () => setError(null) }
}
