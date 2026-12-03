export type EstadoApi = 'verificando' | 'conectada' | 'sin-conexion'

/** Consulta /api/salud. Cualquier error (red, servidor caído, respuesta inesperada) cuenta como sin conexión. */
export async function consultarSalud(signal?: AbortSignal): Promise<EstadoApi> {
  try {
    const respuesta = await fetch('/api/salud', { signal })
    if (!respuesta.ok) return 'sin-conexion'
    const cuerpo: unknown = await respuesta.json()
    return typeof cuerpo === 'object' && cuerpo !== null && 'estado' in cuerpo && cuerpo.estado === 'ok'
      ? 'conectada'
      : 'sin-conexion'
  } catch {
    return 'sin-conexion'
  }
}
