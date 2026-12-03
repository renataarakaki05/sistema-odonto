import { centavos, leerImporte, type Cargo } from '../api/cobros'
import { formatoPesos } from '../api/pacientes'
import { leerFecha } from '../comun/fechas'

export const fechaCorta = (texto: string) => leerFecha(texto).toLocaleDateString('es-AR')

export const fechaYHora = (texto: string) =>
  leerFecha(texto).toLocaleString('es-AR', { day: 'numeric', month: 'numeric', year: 'numeric', hour: '2-digit', minute: '2-digit' })

/** Importe escrito para cada cargo elegido (por id de cargo). Sin clave = cargo no elegido. */
export type Eleccion = Record<number, string>

/**
 * Controla en pantalla lo mismo que después vuelve a controlar la base: cada importe positivo,
 * con centavos, sin pasarse de lo que debe el cargo ni, en total, de lo disponible del pago.
 * Devuelve el problema a mostrar, o null si la elección es válida.
 */
export function problemaDeEleccion(eleccion: Eleccion, cargos: Cargo[], disponible: number): string | null {
  let total = 0
  for (const [id, texto] of Object.entries(eleccion)) {
    const cargo = cargos.find((c) => c.id === Number(id))
    const importe = leerImporte(texto)
    if (!cargo) continue
    if (!(importe > 0)) return `Escribí cuánto va a "${cargo.descripcion}".`
    if (centavos(importe) !== importe) return 'Los importes van con hasta 2 decimales.'
    if (importe > cargo.saldo) return `A "${cargo.descripcion}" le faltan ${formatoPesos(cargo.saldo)}: no se le puede aplicar más.`
    total = centavos(total + importe)
  }
  if (Number.isFinite(disponible) && total > disponible) return `Se reparten ${formatoPesos(total)}, más de los ${formatoPesos(disponible)} disponibles.`
  return null
}

/** Cargos que todavía se deben, el más viejo primero: es el que vence antes. */
export const cargosPendientes = (cargos: Cargo[]) =>
  cargos.filter((c) => c.estado === 'Activo' && c.saldo > 0).sort((a, b) => a.fecha.localeCompare(b.fecha) || a.id - b.id)

/** Reparte lo pagado entre los cargos pendientes, del más viejo al más nuevo; lo que sobra queda a favor. */
export function repartir(cargos: Cargo[], disponible: number): Eleccion {
  const eleccion: Eleccion = {}
  let queda = disponible
  for (const c of cargosPendientes(cargos)) {
    if (!(queda > 0)) break
    const importe = Math.min(c.saldo, queda)
    eleccion[c.id] = String(importe)
    queda = centavos(queda - importe)
  }
  return eleccion
}

export const totalElegido =(eleccion: Eleccion) =>
  centavos(Object.values(eleccion).reduce((suma, texto) => suma + (leerImporte(texto) || 0), 0))

export const aplicacionesDe = (eleccion: Eleccion) =>
  Object.entries(eleccion).map(([id, texto]) => ({ idCargo: Number(id), importe: leerImporte(texto) }))
