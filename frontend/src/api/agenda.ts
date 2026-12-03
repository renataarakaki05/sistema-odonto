import { pedir } from './cliente'

/** Fechas y horas viajan como hora local de Argentina, sin zona: "2030-01-08T09:00:00". */
export type Odontologa = { id: number; nombre: string }

export type Disponibilidad = { id: number; idOdontologa: number; inicio: string; fin: string; estado: 'Disponible' | 'Bloqueada' }

export type EstadoAsistencia = 'Pendiente' | 'Presente' | 'Tardanza' | 'Ausente'

export type Turno = {
  id: number
  idPaciente: number
  paciente: string
  telefono: string | null
  idOdontologa: number
  inicio: string
  fin: string
  estadoTurno: 'Reservado' | 'Cancelado'
  estadoAsistencia: EstadoAsistencia
  horaLlegada: string | null
  atencionConfirmada: boolean
  esSobreturno: boolean
  tieneConflictoHorario: boolean
  observaciones: string | null
  motivoCancelacion: string | null
  cantidadAlertas: number
  deudaVencida: boolean
  /** La consulta anotada para este turno, si ya la hay. */
  idConsulta: number | null
}

export type Agenda = { desde: string; hasta: string; disponibilidades: Disponibilidad[]; turnos: Turno[] }

export type SolicitudTurno = {
  idPaciente: number
  idOdontologa: number
  inicio: string
  duracionMinutos: number
  esSobreturno: boolean
  observaciones: string | null
}

export type SolicitudDisponibilidad = {
  idOdontologa: number
  fecha: string
  desde: string
  hasta: string
  estado: 'Disponible' | 'Bloqueada'
  semanas: number
}

export const obtenerOdontologas = () => pedir<Odontologa[]>('/api/agenda/odontologas')

export const obtenerAgenda = (desde: string, hasta: string) => pedir<Agenda>(`/api/agenda?desde=${desde}&hasta=${hasta}`)

export const crearDisponibilidad = (d: SolicitudDisponibilidad) =>
  pedir<{ ids: number[] }>('/api/agenda/disponibilidad', { metodo: 'POST', cuerpo: d })

export const eliminarDisponibilidad = (id: number) => pedir<void>(`/api/agenda/disponibilidad/${id}`, { metodo: 'DELETE' })

export const obtenerTurno = (id: number) => pedir<Turno>(`/api/turnos/${id}`)

export const crearTurno = (t: SolicitudTurno) => pedir<{ id: number }>('/api/turnos', { metodo: 'POST', cuerpo: t })

export const reprogramarTurno = (id: number, inicio: string, duracionMinutos: number) =>
  pedir<void>(`/api/turnos/${id}/horario`, { metodo: 'PUT', cuerpo: { inicio, duracionMinutos } })

export const cancelarTurno = (id: number, motivo: string) =>
  pedir<void>(`/api/turnos/${id}/cancelar`, { metodo: 'POST', cuerpo: { motivo } })

export const registrarAsistencia = (id: number, estado: EstadoAsistencia) =>
  pedir<void>(`/api/turnos/${id}/asistencia`, { metodo: 'PUT', cuerpo: { estado } })

export const confirmarAtencion = (id: number) => pedir<void>(`/api/turnos/${id}/atencion`, { metodo: 'POST' })

/** Duraciones que ofrece el formulario. El cementado de brackets lleva una hora; lo demás, media. */
export const duraciones = [
  { minutos: 30, nombre: '30 minutos' },
  { minutos: 45, nombre: '45 minutos' },
  { minutos: 60, nombre: '1 hora (cementado de brackets)' },
  { minutos: 90, nombre: '1 hora y media' },
]
