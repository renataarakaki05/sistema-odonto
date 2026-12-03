import { pedir } from './cliente'

/** Fechas como en el resto de la API: hora local de Argentina, sin zona. Importes en pesos, con hasta 2 decimales. */
export type EstadoCobro = 'Activo' | 'Anulado'

export type Cargo = {
  id: number
  fecha: string
  descripcion: string
  importe: number
  pagado: number
  saldo: number
  /** Tiene saldo y pasaron más de 3 días desde el cargo. */
  vencido: boolean
  estado: EstadoCobro
  motivoAnulacion: string | null
  registradoPor: string
}

export type Aplicacion = { id: number; idCargo: number; cargo: string; importe: number }

export type Pago = {
  id: number
  fecha: string
  importe: number
  metodoPago: string
  observaciones: string | null
  /** Lo que no se aplicó a ningún cargo: queda a favor del paciente. */
  sinAplicar: number
  estado: EstadoCobro
  motivoAnulacion: string | null
  numeroFactura: string | null
  fechaFactura: string | null
  aplicaciones: Aplicacion[]
  registradoPor: string
}

export type Contacto = { fecha: string; medio: string; resultado: string | null; observaciones: string | null; registradoPor: string }

export type Cuenta = {
  idPaciente: number
  paciente: string
  deuda: number
  deudaVencida: number
  saldoAFavor: number
  cargos: Cargo[]
  pagos: Pago[]
  contactos: Contacto[]
}

export type Deudor = {
  idPaciente: number
  apellido: string
  nombre: string
  telefono: string | null
  email: string | null
  deuda: number
  deudaVencida: number
  diasDeudaMasAntigua: number
  saldoAFavor: number
  ultimoContacto: string | null
}

export type TransferenciaSinFactura = { idPago: number; idPaciente: number; paciente: string; email: string | null; fecha: string; importe: number }

export type SolicitudAplicacion = { idCargo: number; importe: number }

const cuenta = (idPaciente: number) => `/api/pacientes/${idPaciente}`

export const obtenerCuenta = (idPaciente: number) => pedir<Cuenta>(`${cuenta(idPaciente)}/cuenta`)

export const obtenerDeudores = () => pedir<Deudor[]>('/api/cobros/deudores')

export const obtenerTransferenciasSinFactura = () => pedir<TransferenciaSinFactura[]>('/api/cobros/transferencias-sin-factura')

export const crearCargo = (idPaciente: number, c: { descripcion: string; importe: number; fecha: string | null }) =>
  pedir<{ id: number }>(`${cuenta(idPaciente)}/cargos`, { metodo: 'POST', cuerpo: c })

export const anularCargo = (idPaciente: number, idCargo: number, motivo: string) =>
  pedir<void>(`${cuenta(idPaciente)}/cargos/${idCargo}/anular`, { metodo: 'POST', cuerpo: { motivo } })

export const registrarPago = (
  idPaciente: number,
  p: { importe: number; metodoPago: string; observaciones: string | null; aplicaciones: SolicitudAplicacion[] },
) => pedir<{ id: number }>(`${cuenta(idPaciente)}/pagos`, { metodo: 'POST', cuerpo: p })

export const aplicarPago = (idPaciente: number, idPago: number, aplicaciones: SolicitudAplicacion[]) =>
  pedir<void>(`${cuenta(idPaciente)}/pagos/${idPago}/aplicaciones`, { metodo: 'POST', cuerpo: { aplicaciones } })

export const desaplicar = (idPaciente: number, idPago: number, idAplicacion: number) =>
  pedir<void>(`${cuenta(idPaciente)}/pagos/${idPago}/aplicaciones/${idAplicacion}`, { metodo: 'DELETE' })

export const anularPago = (idPaciente: number, idPago: number, motivo: string) =>
  pedir<void>(`${cuenta(idPaciente)}/pagos/${idPago}/anular`, { metodo: 'POST', cuerpo: { motivo } })

export const registrarFactura = (idPaciente: number, idPago: number, numero: string, fecha: string) =>
  pedir<void>(`${cuenta(idPaciente)}/pagos/${idPago}/factura`, { metodo: 'PUT', cuerpo: { numero, fecha } })

export const registrarContacto = (idPaciente: number, c: { medio: string; resultado: string | null; observaciones: string | null }) =>
  pedir<void>(`${cuenta(idPaciente)}/contactos`, { metodo: 'POST', cuerpo: c })

export const nombresMetodoPago: Record<string, string> = { Efectivo: 'Efectivo', Transferencia: 'Transferencia' }

export const nombresMedioContacto: Record<string, string> = {
  Telefono: 'Teléfono',
  Email: 'Email',
  Presencial: 'En persona',
  Otro: 'Otro',
}

/**
 * Lee un importe como se escribe en Argentina: punto para los miles y coma para los centavos
 * ("25.000", "1.500,50", "$ 25000"). Un punto con 1 o 2 cifras detrás ("1500.5") se toma como decimal,
 * porque así lo escribe quien está acostumbrado al teclado numérico. NaN si no es un importe.
 */
export function leerImporte(texto: string): number {
  const limpio = texto.replace(/[\s$]/g, '')
  if (/^\d{1,3}(\.\d{3})+(,\d{1,2})?$/.test(limpio)) return Number(limpio.replace(/\./g, '').replace(',', '.'))
  if (/^\d+([.,]\d{1,2})?$/.test(limpio)) return Number(limpio.replace(',', '.'))
  return NaN
}

/** Redondeo a centavos, para no arrastrar errores de punto flotante al sumar. */
export const centavos = (n: number) => Math.round(n * 100) / 100
