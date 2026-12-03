import { pedir } from './cliente'

export type EstadoCobroConsulta = 'Pendiente' | 'ConCargo' | 'SinCargo'

export type Consulta = {
  id: number
  fecha: string
  idTurno: number | null
  odontologa: string
  motivo: string | null
  trabajos: string[]
  evolucion: string | null
  proximoControl: string | null
  notaProximoControl: string | null
  registradaPor: string
  fechaRegistro: string
  /** Se puede corregir hasta el final del día en que se escribió; después, solo aclaraciones. */
  editable: boolean
  aclaraciones: { fecha: string; texto: string; autora: string }[]
  estadoCobro: EstadoCobroConsulta
  motivoSinCargo: string | null
  cargos: { id: number; descripcion: string; importe: number }[]
  conceptoSugerido: string
}

export type ConsultaSinCobrar = { idConsulta: number; idPaciente: number; paciente: string; fecha: string; concepto: string }

export type SolicitudConsulta = {
  idTurno: number | null
  idOdontologa: number | null
  motivo: string | null
  trabajos: string[]
  evolucion: string | null
  proximoControl: string | null
  notaProximoControl: string | null
}

const base = (idPaciente: number) => `/api/pacientes/${idPaciente}/consultas`

export const obtenerHistoria = (idPaciente: number) => pedir<Consulta[]>(base(idPaciente))

export const obtenerSinCobrar = () => pedir<ConsultaSinCobrar[]>('/api/consultas/sin-cobrar')

export const crearConsulta = (idPaciente: number, c: SolicitudConsulta) =>
  pedir<{ id: number }>(base(idPaciente), { metodo: 'POST', cuerpo: c })

export const corregirConsulta = (idPaciente: number, idConsulta: number, c: SolicitudConsulta) =>
  pedir<void>(`${base(idPaciente)}/${idConsulta}`, { metodo: 'PUT', cuerpo: c })

export const aclararConsulta = (idPaciente: number, idConsulta: number, texto: string) =>
  pedir<void>(`${base(idPaciente)}/${idConsulta}/aclaraciones`, { metodo: 'POST', cuerpo: { texto } })

export const generarCargo = (idPaciente: number, idConsulta: number, descripcion: string, importe: number) =>
  pedir<{ id: number }>(`${base(idPaciente)}/${idConsulta}/cargo`, { metodo: 'POST', cuerpo: { descripcion, importe } })

export const marcarSinCargo = (idPaciente: number, idConsulta: number, motivo: string) =>
  pedir<void>(`${base(idPaciente)}/${idConsulta}/sin-cargo`, { metodo: 'PUT', cuerpo: { motivo } })

export const desmarcarSinCargo = (idPaciente: number, idConsulta: number) =>
  pedir<void>(`${base(idPaciente)}/${idConsulta}/sin-cargo`, { metodo: 'DELETE' })
