/** Error de la API con el mensaje para mostrar (el "detail" del ProblemDetails de ASP.NET Core). */
export class ErrorApi extends Error {
  readonly estado: number
  /** false si el servidor no explicó el error (por ejemplo, un 401 por sesión vencida). */
  readonly conDetalle: boolean

  constructor(estado: number, mensaje: string, conDetalle = false) {
    super(mensaje)
    this.estado = estado
    this.conDetalle = conDetalle
  }
}

const mensajesPorEstado: Record<number, string> = {
  401: 'No autorizado.',
  423: 'La cuenta está bloqueada temporalmente.',
  429: 'Demasiados intentos. Esperá un minuto y probá de nuevo.',
}

/**
 * Pedido a la API del mismo sitio. La sesión viaja en una cookie HttpOnly que maneja el navegador:
 * el código del frontend nunca ve ni guarda tokens.
 */
export async function pedir<T>(url: string, opciones: { metodo?: string; cuerpo?: unknown } = {}): Promise<T> {
  let respuesta: Response
  try {
    respuesta = await fetch(url, {
      method: opciones.metodo ?? 'GET',
      headers: opciones.cuerpo === undefined ? undefined : { 'Content-Type': 'application/json' },
      body: opciones.cuerpo === undefined ? undefined : JSON.stringify(opciones.cuerpo),
    })
  } catch {
    throw new ErrorApi(0, 'No se pudo conectar con el servidor.')
  }

  if (!respuesta.ok) {
    try {
      const problema: unknown = await respuesta.json()
      if (typeof problema === 'object' && problema !== null && 'detail' in problema && typeof problema.detail === 'string')
        throw new ErrorApi(respuesta.status, problema.detail, true)
    } catch (e) {
      if (e instanceof ErrorApi) throw e
      // Sin cuerpo JSON: queda el mensaje genérico.
    }
    throw new ErrorApi(respuesta.status, mensajesPorEstado[respuesta.status] ?? 'Ocurrió un error en el servidor.')
  }

  return respuesta.status === 204 ? (undefined as T) : ((await respuesta.json()) as T)
}
