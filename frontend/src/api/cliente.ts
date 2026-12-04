/** Error de la API con el mensaje para mostrar (el "detail" del ProblemDetails de ASP.NET Core). */
export class ErrorApi extends Error {
  readonly estado: number
  /** false si el servidor no explicó el error (por ejemplo, un 401 por sesión vencida). */
  readonly conDetalle: boolean
  /** Errores por campo (validaciones del formulario). */
  readonly errores: Record<string, string>

  constructor(estado: number, mensaje: string, conDetalle = false, errores: Record<string, string> = {}) {
    super(mensaje)
    this.estado = estado
    this.conDetalle = conDetalle
    this.errores = errores
  }
}

function leerErrores(problema: object): Record<string, string> {
  if (!('errors' in problema) || typeof problema.errors !== 'object' || problema.errors === null) return {}
  const errores: Record<string, string> = {}
  for (const [campo, mensajes] of Object.entries(problema.errors)) {
    if (Array.isArray(mensajes) && typeof mensajes[0] === 'string') errores[campo] = mensajes[0]
  }
  return errores
}

const mensajesPorEstado: Record<number, string> = {
  401: 'No autorizado.',
  423: 'La cuenta está bloqueada temporalmente.',
  429: 'Demasiados intentos. Esperá un minuto y probá de nuevo.',
}

let alVencerSesion: (() => void) | null = null

/**
 * Avisa cuando la API rechaza un pedido porque la sesión venció (o se cerró en otro lado), para volver al
 * ingreso en lugar de mostrar "No autorizado" en cada pantalla. Devuelve la función para dejar de escuchar.
 */
export function escucharSesionVencida(accion: () => void): () => void {
  alVencerSesion = accion
  return () => {
    if (alVencerSesion === accion) alVencerSesion = null
  }
}

/**
 * Pedido a la API del mismo sitio. La sesión viaja en una cookie HttpOnly que maneja el navegador:
 * el código del frontend nunca ve ni guarda tokens.
 */
export async function pedir<T>(url: string, opciones: { metodo?: string; cuerpo?: unknown } = {}): Promise<T> {
  let respuesta: Response
  try {
    // Un archivo va como formulario (el navegador pone el Content-Type); el resto, como JSON.
    const formulario = opciones.cuerpo instanceof FormData
    respuesta = await fetch(url, {
      method: opciones.metodo ?? 'GET',
      headers: opciones.cuerpo === undefined || formulario ? undefined : { 'Content-Type': 'application/json' },
      body: opciones.cuerpo === undefined ? undefined : formulario ? (opciones.cuerpo as FormData) : JSON.stringify(opciones.cuerpo),
    })
  } catch {
    throw new ErrorApi(0, 'No se pudo conectar con el servidor.')
  }

  if (!respuesta.ok) {
    // En el ingreso, un 401 es "contraseña o código incorrecto": eso lo maneja la pantalla de ingreso.
    if (respuesta.status === 401 && !url.startsWith('/api/auth/')) alVencerSesion?.()
    try {
      const problema: unknown = await respuesta.json()
      if (typeof problema === 'object' && problema !== null && 'detail' in problema && typeof problema.detail === 'string')
        throw new ErrorApi(respuesta.status, problema.detail, true, leerErrores(problema))
    } catch (e) {
      if (e instanceof ErrorApi) throw e
      // Sin cuerpo JSON: queda el mensaje genérico.
    }
    throw new ErrorApi(respuesta.status, mensajesPorEstado[respuesta.status] ?? 'Ocurrió un error en el servidor.')
  }

  return respuesta.status === 204 ? (undefined as T) : ((await respuesta.json()) as T)
}
