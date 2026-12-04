import { pedir } from './cliente'

export type Plan = { id: number; nombre: string; edadMinima: number | null; edadMaxima: number | null; activo: boolean }
export type ObraSocial = { id: number; nombre: string; activa: boolean; planes: Plan[] }
export type Practica = { id: number; codigo: string; descripcion: string; activa: boolean }
export type ListaResumen = {
  id: number
  nombre: string
  vigenteDesde: string
  cargadaPor: string
  fechaCarga: string
  cantidadValores: number
}
/** Importes por id de plan (las claves llegan como texto en el JSON). */
export type FilaArancel = { idPrestacion: number; codigo: string; descripcion: string; importes: Record<string, number> }
export type ListaDetalle = { id: number; nombre: string; vigenteDesde: string; filas: FilaArancel[] }
export type ResultadoImportacion = { idLista: number; prestaciones: number; prestacionesNuevas: number; valores: number; planes: string[] }

const base = '/api/obras-sociales'

export const obtenerObrasSociales = () => pedir<ObraSocial[]>(base)

export const crearObraSocial = (nombre: string) => pedir<{ id: number }>(base, { metodo: 'POST', cuerpo: { nombre } })

export const actualizarObraSocial = (id: number, nombre: string, activa: boolean) =>
  pedir<void>(`${base}/${id}`, { metodo: 'PUT', cuerpo: { nombre, activa } })

type DatosPlan = { nombre: string; edadMinima: number | null; edadMaxima: number | null }

export const agregarPlan = (id: number, plan: DatosPlan) =>
  pedir<{ id: number }>(`${base}/${id}/planes`, { metodo: 'POST', cuerpo: plan })

export const actualizarPlan = (id: number, idPlan: number, plan: DatosPlan & { activo: boolean }) =>
  pedir<void>(`${base}/${id}/planes/${idPlan}`, { metodo: 'PUT', cuerpo: plan })

export const obtenerPracticas = (id: number) => pedir<Practica[]>(`${base}/${id}/prestaciones`)

export const crearPractica = (id: number, codigo: string, descripcion: string) =>
  pedir<{ id: number }>(`${base}/${id}/prestaciones`, { metodo: 'POST', cuerpo: { codigo, descripcion } })

export const actualizarPractica = (id: number, idPractica: number, p: { codigo: string; descripcion: string; activa: boolean }) =>
  pedir<void>(`${base}/${id}/prestaciones/${idPractica}`, { metodo: 'PUT', cuerpo: p })

export const obtenerListas = (id: number) => pedir<ListaResumen[]>(`${base}/${id}/listas`)

export const obtenerLista = (id: number, idLista: number) => pedir<ListaDetalle>(`${base}/${id}/listas/${idLista}`)

export const crearLista = (id: number, lista: { nombre: string; vigenteDesde: string; copiarDe: number | null }) =>
  pedir<{ id: number }>(`${base}/${id}/listas`, { metodo: 'POST', cuerpo: lista })

export const fijarImporte = (id: number, idLista: number, idPrestacion: number, idPlan: number, importe: number | null) =>
  pedir<void>(`${base}/${id}/listas/${idLista}/importe`, { metodo: 'PUT', cuerpo: { idPrestacion, idPlan, importe } })

export const borrarLista = (id: number, idLista: number) => pedir<void>(`${base}/${id}/listas/${idLista}`, { metodo: 'DELETE' })

export function importarPlanilla(id: number, archivo: File, nombre: string, vigenteDesde: string) {
  const formulario = new FormData()
  formulario.append('archivo', archivo)
  formulario.append('nombre', nombre)
  formulario.append('vigenteDesde', vigenteDesde)
  return pedir<ResultadoImportacion>(`${base}/${id}/listas/importar`, { metodo: 'POST', cuerpo: formulario })
}

/** "de 8 a 18 años", "desde 8 años", "" si no tiene límite. */
export function textoEdades(p: Pick<Plan, 'edadMinima' | 'edadMaxima'>) {
  if (p.edadMinima !== null && p.edadMaxima !== null) return `de ${p.edadMinima} a ${p.edadMaxima} años`
  if (p.edadMinima !== null) return `desde ${p.edadMinima} años`
  if (p.edadMaxima !== null) return `hasta ${p.edadMaxima} años`
  return ''
}

/** La lista que rige en una fecha: la última que empezó antes o ese mismo día. */
export function listaVigente(listas: ListaResumen[], hoy: string) {
  return [...listas].sort((a, b) => b.vigenteDesde.localeCompare(a.vigenteDesde)).find((l) => l.vigenteDesde <= hoy) ?? null
}
