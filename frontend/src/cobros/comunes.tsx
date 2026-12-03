import { useState, type FormEvent } from 'react'
import { centavos, type Cargo } from '../api/cobros'
import { formatoPesos } from '../api/pacientes'
import { textoDia } from '../comun/fechas'
import { fechaCorta, totalElegido, type Eleccion } from './reglas'

export function MensajeError({ error }: { error: string | null }) {
  if (!error) return null
  return (
    <p className="error pequeno" role="alert">
      {error}
    </p>
  )
}

/** Pide el motivo antes de anular: la anulación queda registrada con él y no se deshace. */
export function FormularioMotivo(props: {
  etiqueta: string
  textoBoton: string
  nombreAccesible: string
  enviando: boolean
  alConfirmar: (motivo: string) => void
  alVolver: () => void
}) {
  const [motivo, setMotivo] = useState('')
  function enviar(e: FormEvent) {
    e.preventDefault()
    props.alConfirmar(motivo.trim())
  }
  return (
    <form className="formulario formulario--linea" onSubmit={enviar}>
      <label className="crece">
        {props.etiqueta}
        <input value={motivo} onChange={(e) => setMotivo(e.target.value)} maxLength={500} required autoFocus />
      </label>
      <div className="acciones">
        <button type="submit" disabled={props.enviando || motivo.trim() === ''} aria-label={props.nombreAccesible}>
          {props.textoBoton}
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
    </form>
  )
}

export function FormularioFactura(props: { hoy: Date; enviando: boolean; alGuardar: (numero: string, fecha: string) => void; alVolver: () => void }) {
  const [numero, setNumero] = useState('')
  const [fecha, setFecha] = useState(textoDia(props.hoy))
  function enviar(e: FormEvent) {
    e.preventDefault()
    props.alGuardar(numero.trim(), fecha)
  }
  return (
    <form className="formulario formulario--linea" onSubmit={enviar}>
      <label className="crece">
        Número de factura
        <input value={numero} onChange={(e) => setNumero(e.target.value)} maxLength={20} placeholder="0001-00000123" required autoFocus />
      </label>
      <label>
        Fecha de la factura
        <input type="date" value={fecha} max={textoDia(props.hoy)} onChange={(e) => setFecha(e.target.value)} required />
      </label>
      <div className="acciones">
        <button type="submit" disabled={props.enviando || numero.trim() === ''}>
          Guardar factura
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
    </form>
  )
}

/** Cargos con saldo para elegir a mano a cuáles va la plata y cuánto a cada uno. */
export function ElegirCargos(props: { cargos: Cargo[]; disponible: number; eleccion: Eleccion; alCambiar: (e: Eleccion) => void }) {
  const { cargos, disponible, eleccion } = props
  // El más viejo primero: es el que vence antes (la cuenta los muestra al revés, el más nuevo arriba).
  const pendientes = cargos.filter((c) => c.estado === 'Activo' && c.saldo > 0).sort((a, b) => a.fecha.localeCompare(b.fecha) || a.id - b.id)
  if (pendientes.length === 0) return <p className="suave pequeno">No hay cargos pendientes: lo que pague queda a favor.</p>

  function marcar(cargo: Cargo, marcado: boolean) {
    const nueva = { ...eleccion }
    if (!marcado) delete nueva[cargo.id]
    else {
      // Propone lo que falta del cargo, sin pasarse de lo que queda por repartir.
      const queda = Number.isFinite(disponible) ? Math.max(0, centavos(disponible - totalElegido(eleccion))) : cargo.saldo
      const propuesta = Math.min(cargo.saldo, queda)
      nueva[cargo.id] = propuesta > 0 ? String(propuesta) : ''
    }
    props.alCambiar(nueva)
  }

  const total = totalElegido(eleccion)
  const aFavor = Number.isFinite(disponible) ? centavos(disponible - total) : NaN

  return (
    <fieldset className="elegir-cargos">
      <legend>A qué cargos va</legend>
      <ul>
        {pendientes.map((c) => {
          const elegido = c.id in eleccion
          return (
            <li key={c.id}>
              <label className="casilla">
                <input type="checkbox" checked={elegido} onChange={(e) => marcar(c, e.target.checked)} />
                <span>
                  {c.descripcion} <span className="suave">({fechaCorta(c.fecha)})</span> — debe {formatoPesos(c.saldo)}
                  {c.vencido && <span className="etiqueta etiqueta--alerta">Vencido</span>}
                </span>
              </label>
              {elegido && (
                <input
                  className="importe-cargo"
                  inputMode="decimal"
                  value={eleccion[c.id]}
                  onChange={(e) => props.alCambiar({ ...eleccion, [c.id]: e.target.value })}
                  aria-label={`Importe para ${c.descripcion}`}
                />
              )}
            </li>
          )
        })}
      </ul>
      {Number.isFinite(aFavor) && (
        <p className="pequeno">
          Aplicado: {formatoPesos(total)}
          {aFavor > 0 && ` · Queda a favor: ${formatoPesos(aFavor)}`}
        </p>
      )}
    </fieldset>
  )
}
