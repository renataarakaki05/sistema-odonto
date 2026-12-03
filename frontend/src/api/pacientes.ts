import { pedir } from './cliente'

export type DatosPaciente = {
  nombre: string
  apellido: string
  dni: string
  fechaNacimiento: string | null
  direccion: string | null
  localidad: string | null
  codigoPostal: string | null
  email: string | null
  telefono: string | null
  telefonoLaboral: string | null
  empresa: string | null
  obraSocial: string | null
  numeroAfiliado: string | null
  planCobertura: string | null
}

export type PacienteResumen = {
  id: number
  apellido: string
  nombre: string
  dni: string
  obraSocial: string | null
  telefono: string | null
  cantidadAlertas: number
  deuda: number
  deudaVencida: boolean
}

export type Antecedente = {
  id: number
  tipo: string
  descripcion: string
  esAlerta: boolean
  fechaRegistro: string
  registradoPor: string
}

export type PacienteDetalle = {
  id: number
  datos: DatosPaciente
  antecedentes: Antecedente[]
  deuda: number
  deudaVencida: boolean
}

export type Catalogos = { obrasSociales: string[]; tiposAntecedente: string[] }

export const buscarPacientes = (texto: string) =>
  pedir<PacienteResumen[]>(`/api/pacientes?buscar=${encodeURIComponent(texto)}`)

export const obtenerPaciente = (id: number) => pedir<PacienteDetalle>(`/api/pacientes/${id}`)

export const crearPaciente = (datos: DatosPaciente) =>
  pedir<{ id: number }>('/api/pacientes', { metodo: 'POST', cuerpo: datos })

export const actualizarPaciente = (id: number, datos: DatosPaciente) =>
  pedir<void>(`/api/pacientes/${id}`, { metodo: 'PUT', cuerpo: datos })

export const agregarAntecedente = (idPaciente: number, a: { tipo: string; descripcion: string; esAlerta: boolean }) =>
  pedir<{ id: number }>(`/api/pacientes/${idPaciente}/antecedentes`, { metodo: 'POST', cuerpo: a })

export const darDeBajaAntecedente = (idPaciente: number, idAntecedente: number) =>
  pedir<void>(`/api/pacientes/${idPaciente}/antecedentes/${idAntecedente}`, { metodo: 'DELETE' })

export const obtenerCatalogos = () => pedir<Catalogos>('/api/catalogos')

export const nombresTipoAntecedente: Record<string, string> = {
  Alergia: 'Alergia',
  Enfermedad: 'Enfermedad',
  Medicacion: 'Medicación',
  Observacion: 'Observación',
}

/** "$ 30.000" o, si tiene centavos, "$ 1.500,50". */
export function formatoPesos(importe: number) {
  const decimales = Number.isInteger(importe) ? 0 : 2
  return importe.toLocaleString('es-AR', { style: 'currency', currency: 'ARS', minimumFractionDigits: decimales, maximumFractionDigits: decimales })
}
