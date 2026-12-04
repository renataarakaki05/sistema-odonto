/**
 * Fechas locales sin zona horaria. La API usa "AAAA-MM-DD" para días y "AAAA-MM-DDTHH:mm:ss"
 * para momentos, siempre en hora de Argentina; acá se arman y leen sin pasar por UTC, para que
 * un turno de las 9:00 no aparezca a las 6:00 o a las 12:00 según el equipo.
 */

const dos = (n: number) => String(n).padStart(2, '0')

export const textoDia = (d: Date) => `${d.getFullYear()}-${dos(d.getMonth() + 1)}-${dos(d.getDate())}`

export const textoMomento = (d: Date) => `${textoDia(d)}T${dos(d.getHours())}:${dos(d.getMinutes())}:00`

/** Lee "AAAA-MM-DD" o "AAAA-MM-DDTHH:mm[:ss]" como hora local. */
export function leerFecha(texto: string): Date {
  const [dia, hora = '00:00'] = texto.split('T')
  const [a, m, d] = dia.split('-').map(Number)
  const [h, min] = hora.split(':').map(Number)
  return new Date(a, m - 1, d, h, min)
}

export const sumarDias = (d: Date, dias: number) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + dias, d.getHours(), d.getMinutes())

export const sumarMinutos = (d: Date, minutos: number) => new Date(d.getTime() + minutos * 60_000)

/** Lunes de la semana de esa fecha, a las 0:00. */
export function lunesDe(d: Date): Date {
  const desdeLunes = (d.getDay() + 6) % 7
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() - desdeLunes)
}

export const hora = (d: Date) => `${dos(d.getHours())}:${dos(d.getMinutes())}`

export const mismoDia = (a: Date, b: Date) => textoDia(a) === textoDia(b)

const nombreDia = new Intl.DateTimeFormat('es-AR', { weekday: 'long' })
const nombreFecha = new Intl.DateTimeFormat('es-AR', { day: 'numeric', month: 'long' })

/** "martes 8/1" */
export const diaLargo = (d: Date) => `${nombreDia.format(d)} ${d.getDate()}/${d.getMonth() + 1}`

/** "8 de enero" */
export const fechaLarga = (d: Date) => nombreFecha.format(d)

/** Años cumplidos a una fecha ("AAAA-MM-DD"). */
export function edad(fechaNacimiento: string, hoy = new Date()) {
  const [a, m, d] = fechaNacimiento.split('-').map(Number)
  let anios = hoy.getFullYear() - a
  if (hoy.getMonth() + 1 < m || (hoy.getMonth() + 1 === m && hoy.getDate() < d)) anios--
  return anios
}
