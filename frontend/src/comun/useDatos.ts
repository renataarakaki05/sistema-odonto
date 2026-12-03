import { useCallback, useEffect, useState } from 'react'
import { ErrorApi } from '../api/cliente'

export type EstadoDatos<T> =
  | { tipo: 'cargando' }
  | { tipo: 'error'; mensaje: string; estado: number }
  | { tipo: 'listo'; datos: T }

/** Carga datos de la API cuando cambian las dependencias, descartando respuestas viejas. Devuelve también una función para recargar. */
export function useDatos<T>(cargar: () => Promise<T>, dependencias: unknown[]): [EstadoDatos<T>, () => void] {
  const [estado, setEstado] = useState<EstadoDatos<T>>({ tipo: 'cargando' })
  const [version, setVersion] = useState(0)

  useEffect(() => {
    let vigente = true
    cargar()
      .then((datos) => vigente && setEstado({ tipo: 'listo', datos }))
      .catch(
        (e: unknown) =>
          vigente &&
          setEstado({
            tipo: 'error',
            mensaje: e instanceof ErrorApi ? e.message : 'Ocurrió un error inesperado.',
            estado: e instanceof ErrorApi ? e.estado : 0,
          }),
      )
    return () => {
      vigente = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [...dependencias, version])

  const recargar = useCallback(() => setVersion((v) => v + 1), [])
  return [estado, recargar]
}
