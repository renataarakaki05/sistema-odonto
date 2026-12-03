import type { Disponibilidad, Turno } from '../api/agenda'
import { leerFecha, sumarMinutos } from '../comun/fechas'

export type Hueco = { inicio: Date; idOdontologa: number }

const seCruzan = (a: Date, b: Date, c: Date, d: Date) => a < d && b > c

/**
 * Horarios libres de `minutos` dentro de los horarios disponibles: sin bloqueos y sin turnos
 * reservados (los sobreturnos no ocupan lugar). Solo los que todavía no empezaron.
 * La base vuelve a controlar todo al guardar; esto es para ofrecer opciones en pantalla.
 */
export function huecosLibres(disponibilidades: Disponibilidad[], turnos: Turno[], ahora: Date, minutos = 30): Hueco[] {
  const bloqueos = disponibilidades.filter((d) => d.estado === 'Bloqueada')
  const ocupados = turnos.filter((t) => t.estadoTurno === 'Reservado' && !t.esSobreturno)
  const huecos: Hueco[] = []

  for (const d of disponibilidades.filter((d) => d.estado === 'Disponible')) {
    const fin = leerFecha(d.fin)
    for (let inicio = leerFecha(d.inicio); sumarMinutos(inicio, minutos) <= fin; inicio = sumarMinutos(inicio, minutos)) {
      const hasta = sumarMinutos(inicio, minutos)
      const libre =
        inicio >= ahora &&
        !bloqueos.some((b) => b.idOdontologa === d.idOdontologa && seCruzan(inicio, hasta, leerFecha(b.inicio), leerFecha(b.fin))) &&
        !ocupados.some((t) => t.idOdontologa === d.idOdontologa && seCruzan(inicio, hasta, leerFecha(t.inicio), leerFecha(t.fin)))
      if (libre) huecos.push({ inicio, idOdontologa: d.idOdontologa })
    }
  }
  return huecos
}
