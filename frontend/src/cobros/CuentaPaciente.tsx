import { useState, type FormEvent } from 'react'
import {
  anularCargo,
  anularPago,
  aplicarPago,
  crearCargo,
  desaplicar,
  leerImporte,
  nombresMedioContacto,
  nombresMetodoPago,
  obtenerCuenta,
  registrarContacto,
  registrarFactura,
  registrarPago,
  type Cargo,
  type Cuenta,
  type Pago,
} from '../api/cobros'
import { formatoPesos } from '../api/pacientes'
import { textoDia } from '../comun/fechas'
import { useAhora } from '../comun/useAhora'
import { useDatos } from '../comun/useDatos'
import { useEnvio } from '../comun/useEnvio'
import { ElegirCargos, FormularioFactura, FormularioMotivo, MensajeError } from './comunes'
import { aplicacionesDe, fechaCorta, fechaYHora, problemaDeEleccion, repartir, type Eleccion } from './reglas'

type Panel = 'cargo' | 'pago' | null

/**
 * Cuenta del paciente en su ficha: lo que debe (cargos), lo que pagó y a qué cargos se aplicó cada pago.
 * Recepción elige a mano a qué cargos va cada pago; lo que no se aplica queda a favor.
 */
export function CuentaPaciente({ idPaciente, version = 0, alCambiar }: { idPaciente: number; version?: number; alCambiar: () => void }) {
  const [estado] = useDatos(() => obtenerCuenta(idPaciente), [idPaciente, version])
  const [panel, setPanel] = useState<Panel>(null)
  const ahora = useAhora()

  if (estado.tipo !== 'listo')
    return (
      <section className="bloque" aria-label="Cuenta">
        <h3>Cuenta</h3>
        {estado.tipo === 'cargando' ? (
          <p className="suave">Cargando…</p>
        ) : (
          <p className="error" role="alert">
            {estado.mensaje}
          </p>
        )}
      </section>
    )

  const cuenta = estado.datos
  const cambio = () => {
    setPanel(null)
    alCambiar() // la ficha sube la versión: se recarga esta cuenta, la historia y la deuda de arriba
  }

  return (
    <section className="bloque" aria-label="Cuenta" id="cuenta">
      <div className="barra">
        <h3>Cuenta</h3>
        <div className="acciones">
          <button type="button" className="boton--principal" onClick={() => setPanel(panel === 'pago' ? null : 'pago')}>
            Registrar pago
          </button>
          <button type="button" onClick={() => setPanel(panel === 'cargo' ? null : 'cargo')}>
            Agregar cargo
          </button>
        </div>
      </div>

      <dl className="resumen">
        <div>
          <dt>Debe</dt>
          <dd className={cuenta.deuda > 0 ? 'importe--deuda' : undefined}>{formatoPesos(cuenta.deuda)}</dd>
        </div>
        <div>
          <dt>Vencido (más de 3 días)</dt>
          <dd className={cuenta.deudaVencida > 0 ? 'importe--deuda' : undefined}>{formatoPesos(cuenta.deudaVencida)}</dd>
        </div>
        <div>
          <dt>A favor</dt>
          <dd>{formatoPesos(cuenta.saldoAFavor)}</dd>
        </div>
      </dl>

      {panel === 'cargo' && <FormularioCargo idPaciente={idPaciente} hoy={ahora} alGuardar={cambio} alVolver={() => setPanel(null)} />}
      {panel === 'pago' && <FormularioPago cuenta={cuenta} alGuardar={cambio} alVolver={() => setPanel(null)} />}

      <h4>Cargos</h4>
      {cuenta.cargos.length === 0 ? (
        <p className="suave">Sin cargos.</p>
      ) : (
        <ul className="movimientos">
          {cuenta.cargos.map((c) => (
            <ItemCargo key={c.id} idPaciente={idPaciente} cargo={c} alCambiar={cambio} />
          ))}
        </ul>
      )}

      <h4>Pagos</h4>
      {cuenta.pagos.length === 0 ? (
        <p className="suave">Sin pagos.</p>
      ) : (
        <ul className="movimientos">
          {cuenta.pagos.map((p) => (
            <ItemPago key={p.id} cuenta={cuenta} pago={p} hoy={ahora} alCambiar={cambio} />
          ))}
        </ul>
      )}

      {(cuenta.deuda > 0 || cuenta.contactos.length > 0) && <Contactos cuenta={cuenta} alCambiar={cambio} />}
    </section>
  )
}

function FormularioCargo(props: { idPaciente: number; hoy: Date; alGuardar: () => void; alVolver: () => void }) {
  const [descripcion, setDescripcion] = useState('')
  const [importe, setImporte] = useState('')
  const [fecha, setFecha] = useState('')
  const envio = useEnvio()

  async function enviar(e: FormEvent) {
    e.preventDefault()
    const ok = await envio.ejecutar(() =>
      crearCargo(props.idPaciente, { descripcion: descripcion.trim(), importe: leerImporte(importe), fecha: fecha || null }),
    )
    if (ok) props.alGuardar()
  }

  return (
    <form className="formulario panel" onSubmit={enviar} aria-label="Nuevo cargo">
      <div className="formulario--linea">
        <label className="crece">
          Concepto
          <input value={descripcion} onChange={(e) => setDescripcion(e.target.value)} maxLength={250} placeholder="Control de ortodoncia" required autoFocus />
        </label>
        <label>
          Importe
          <input inputMode="decimal" value={importe} onChange={(e) => setImporte(e.target.value)} required />
        </label>
        <label>
          Fecha
          <input type="date" value={fecha} max={textoDia(props.hoy)} onChange={(e) => setFecha(e.target.value)} />
        </label>
      </div>
      <p className="suave pequeno">Sin fecha queda con la de hoy. Una fecha anterior sirve para pasar deudas de la ficha en papel.</p>
      <div className="acciones">
        <button type="submit" disabled={envio.enviando || !(leerImporte(importe) > 0) || descripcion.trim() === ''}>
          Guardar cargo
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
      <MensajeError error={envio.error} />
    </form>
  )
}

function FormularioPago(props: { cuenta: Cuenta; alGuardar: () => void; alVolver: () => void }) {
  const [importe, setImporte] = useState('')
  const [metodo, setMetodo] = useState('Efectivo')
  const [observaciones, setObservaciones] = useState('')
  // Mientras no se toquen las casillas, lo recibido se reparte solo entre las deudas más viejas
  // (decisión del cliente, 3/12/2026). Recepción lo puede cambiar a mano antes de guardar.
  const [eleccionManual, setEleccionManual] = useState<Eleccion | null>(null)
  const envio = useEnvio()

  const monto = leerImporte(importe)
  const eleccion = eleccionManual ?? (monto > 0 ? repartir(props.cuenta.cargos, monto) : {})
  const problema = monto > 0 ? problemaDeEleccion(eleccion, props.cuenta.cargos, monto) : null

  async function enviar(e: FormEvent) {
    e.preventDefault()
    const ok = await envio.ejecutar(() =>
      registrarPago(props.cuenta.idPaciente, {
        importe: monto,
        metodoPago: metodo,
        observaciones: observaciones.trim() || null,
        aplicaciones: aplicacionesDe(eleccion),
      }),
    )
    if (ok) props.alGuardar()
  }

  return (
    <form className="formulario panel" onSubmit={enviar} aria-label="Nuevo pago">
      <div className="formulario--linea">
        <label>
          Importe recibido
          <input inputMode="decimal" value={importe} onChange={(e) => setImporte(e.target.value)} required autoFocus />
        </label>
        <label>
          Método
          <select value={metodo} onChange={(e) => setMetodo(e.target.value)}>
            {Object.entries(nombresMetodoPago).map(([valor, nombre]) => (
              <option key={valor} value={valor}>
                {nombre}
              </option>
            ))}
          </select>
        </label>
        <label className="crece">
          Observaciones
          <input value={observaciones} onChange={(e) => setObservaciones(e.target.value)} maxLength={500} />
        </label>
      </div>
      <ElegirCargos cargos={props.cuenta.cargos} disponible={monto > 0 ? monto : NaN} eleccion={eleccion} alCambiar={setEleccionManual} />
      <div className="acciones">
        <button type="submit" disabled={envio.enviando || !(monto > 0) || problema !== null}>
          Guardar pago
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
      <MensajeError error={problema ?? envio.error} />
    </form>
  )
}

function ItemCargo({ idPaciente, cargo: c, alCambiar }: { idPaciente: number; cargo: Cargo; alCambiar: () => void }) {
  const [anulando, setAnulando] = useState(false)
  const envio = useEnvio()
  const activo = c.estado === 'Activo'

  async function anular(motivo: string) {
    if (await envio.ejecutar(() => anularCargo(idPaciente, c.id, motivo))) {
      setAnulando(false)
      alCambiar()
    }
  }

  return (
    <li className={`movimiento ${activo ? '' : 'movimiento--anulado'}`}>
      <div className="movimiento__linea">
        <span className="suave">{fechaCorta(c.fecha)}</span>
        <span className="movimiento__concepto">{c.descripcion}</span>
        <span className="importe">{formatoPesos(c.importe)}</span>
      </div>
      <div className="etiquetas">
        {!activo && <span className="etiqueta etiqueta--neutra">Anulado</span>}
        {activo && c.saldo === 0 && <span className="etiqueta etiqueta--ok">Pagado</span>}
        {activo && c.saldo > 0 && (
          <span className={`etiqueta ${c.vencido ? 'etiqueta--alerta' : 'etiqueta--aviso'}`}>
            {c.vencido ? 'Vencido' : 'Pendiente'}: debe {formatoPesos(c.saldo)}
          </span>
        )}
        <span className="suave pequeno">Cargó {c.registradoPor}</span>
      </div>
      {!activo && c.motivoAnulacion && <p className="pequeno suave movimiento__nota">Motivo: {c.motivoAnulacion}</p>}

      {activo && !anulando && (
        <div className="acciones">
          <button type="button" className="boton--chico" onClick={() => setAnulando(true)} aria-label={`Anular cargo ${c.descripcion}`}>
            Anular
          </button>
        </div>
      )}
      {activo && anulando && (
        <>
          {c.pagado > 0 && (
            <p className="aviso aviso--info pequeno">Tiene {formatoPesos(c.pagado)} pagados: al anularlo, esa plata queda a favor del paciente.</p>
          )}
          <FormularioMotivo
            etiqueta="Motivo de la anulación"
            textoBoton="Anular cargo"
            nombreAccesible={`Confirmar anulación de ${c.descripcion}`}
            enviando={envio.enviando}
            alConfirmar={anular}
            alVolver={() => {
              setAnulando(false)
              envio.limpiarError()
            }}
          />
        </>
      )}
      <MensajeError error={envio.error} />
    </li>
  )
}

type ModoPago = 'ver' | 'aplicar' | 'anular' | 'factura'

function ItemPago({ cuenta, pago: p, hoy, alCambiar }: { cuenta: Cuenta; pago: Pago; hoy: Date; alCambiar: () => void }) {
  const [modo, setModo] = useState<ModoPago>('ver')
  const envio = useEnvio()
  const activo = p.estado === 'Activo'
  const idPaciente = cuenta.idPaciente
  const sinFactura = activo && p.metodoPago === 'Transferencia' && !p.numeroFactura

  async function hacer(accion: () => Promise<unknown>) {
    if (await envio.ejecutar(accion)) {
      setModo('ver')
      alCambiar()
    }
  }

  const volver = () => {
    setModo('ver')
    envio.limpiarError()
  }

  return (
    <li className={`movimiento ${activo ? '' : 'movimiento--anulado'}`}>
      <div className="movimiento__linea">
        <span className="suave">{fechaYHora(p.fecha)}</span>
        <span className="movimiento__concepto">{nombresMetodoPago[p.metodoPago] ?? p.metodoPago}</span>
        <span className="importe">{formatoPesos(p.importe)}</span>
      </div>
      <div className="etiquetas">
        {!activo && <span className="etiqueta etiqueta--neutra">Anulado</span>}
        {activo && p.sinAplicar > 0 && <span className="etiqueta etiqueta--ok">A favor: {formatoPesos(p.sinAplicar)}</span>}
        {sinFactura && <span className="etiqueta etiqueta--aviso">Sin factura</span>}
        {p.numeroFactura && (
          <span className="suave pequeno">
            Factura {p.numeroFactura}
            {p.fechaFactura && ` del ${fechaCorta(p.fechaFactura)}`}
          </span>
        )}
        <span className="suave pequeno">Cobró {p.registradoPor}</span>
      </div>
      {p.observaciones && <p className="pequeno movimiento__nota">{p.observaciones}</p>}
      {!activo && p.motivoAnulacion && <p className="pequeno suave movimiento__nota">Motivo: {p.motivoAnulacion}</p>}

      {p.aplicaciones.length > 0 && (
        <ul className="aplicaciones">
          {p.aplicaciones.map((a) => (
            <li key={a.id}>
              <span>
                {formatoPesos(a.importe)} a {a.cargo}
              </span>
              {activo && (
                <button
                  type="button"
                  className="boton--chico"
                  disabled={envio.enviando}
                  onClick={() => hacer(() => desaplicar(idPaciente, p.id, a.id))}
                  aria-label={`Quitar ${formatoPesos(a.importe)} de ${a.cargo}`}
                >
                  Quitar
                </button>
              )}
            </li>
          ))}
        </ul>
      )}

      {activo && modo === 'ver' && (
        <div className="acciones">
          {p.sinAplicar > 0 && cuenta.cargos.some((c) => c.estado === 'Activo' && c.saldo > 0) && (
            <button type="button" className="boton--chico" onClick={() => setModo('aplicar')}>
              Aplicar a cargos
            </button>
          )}
          {sinFactura && (
            <button type="button" className="boton--chico" onClick={() => setModo('factura')}>
              Cargar factura
            </button>
          )}
          <button type="button" className="boton--chico" onClick={() => setModo('anular')} aria-label={`Anular pago de ${formatoPesos(p.importe)}`}>
            Anular
          </button>
        </div>
      )}
      {modo === 'aplicar' && (
        <FormularioAplicar cuenta={cuenta} pago={p} enviando={envio.enviando} alAplicar={(e) => hacer(() => aplicarPago(idPaciente, p.id, aplicacionesDe(e)))} alVolver={volver} />
      )}
      {modo === 'factura' && (
        <FormularioFactura hoy={hoy} enviando={envio.enviando} alGuardar={(numero, fecha) => hacer(() => registrarFactura(idPaciente, p.id, numero, fecha))} alVolver={volver} />
      )}
      {modo === 'anular' && (
        <>
          {p.aplicaciones.length > 0 && (
            <p className="aviso aviso--info pequeno">Está aplicado a cargos: al anularlo, esos cargos vuelven a deberse.</p>
          )}
          <FormularioMotivo
            etiqueta="Motivo de la anulación"
            textoBoton="Anular pago"
            nombreAccesible={`Confirmar anulación del pago de ${formatoPesos(p.importe)}`}
            enviando={envio.enviando}
            alConfirmar={(motivo) => hacer(() => anularPago(idPaciente, p.id, motivo))}
            alVolver={volver}
          />
        </>
      )}
      <MensajeError error={envio.error} />
    </li>
  )
}

function FormularioAplicar(props: { cuenta: Cuenta; pago: Pago; enviando: boolean; alAplicar: (e: Eleccion) => void; alVolver: () => void }) {
  const [eleccion, setEleccion] = useState<Eleccion>({})
  const problema = problemaDeEleccion(eleccion, props.cuenta.cargos, props.pago.sinAplicar)

  function enviar(e: FormEvent) {
    e.preventDefault()
    props.alAplicar(eleccion)
  }

  return (
    <form className="formulario" onSubmit={enviar}>
      <ElegirCargos cargos={props.cuenta.cargos} disponible={props.pago.sinAplicar} eleccion={eleccion} alCambiar={setEleccion} />
      <div className="acciones">
        <button type="submit" disabled={props.enviando || problema !== null || Object.keys(eleccion).length === 0}>
          Aplicar
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
      <MensajeError error={problema} />
    </form>
  )
}

/** Gestiones de cobranza: llamados, mails o charlas con el paciente por su deuda. */
function Contactos({ cuenta, alCambiar }: { cuenta: Cuenta; alCambiar: () => void }) {
  const [medio, setMedio] = useState('Telefono')
  const [resultado, setResultado] = useState('')
  const [observaciones, setObservaciones] = useState('')
  const envio = useEnvio()

  async function enviar(e: FormEvent) {
    e.preventDefault()
    const ok = await envio.ejecutar(() =>
      registrarContacto(cuenta.idPaciente, { medio, resultado: resultado.trim() || null, observaciones: observaciones.trim() || null }),
    )
    if (ok) {
      setResultado('')
      setObservaciones('')
      alCambiar()
    }
  }

  return (
    <>
      <h4>Contactos por la deuda</h4>
      {cuenta.contactos.length === 0 ? (
        <p className="suave">Todavía no se lo contactó.</p>
      ) : (
        <ul className="movimientos">
          {cuenta.contactos.map((c, i) => (
            <li key={i} className="movimiento">
              <div className="movimiento__linea">
                <span className="suave">{fechaYHora(c.fecha)}</span>
                <span className="movimiento__concepto">{nombresMedioContacto[c.medio] ?? c.medio}</span>
                <span className="suave pequeno">{c.registradoPor}</span>
              </div>
              {(c.resultado || c.observaciones) && (
                <p className="pequeno movimiento__nota">{[c.resultado, c.observaciones].filter(Boolean).join(' · ')}</p>
              )}
            </li>
          ))}
        </ul>
      )}
      <form className="formulario formulario--linea" onSubmit={enviar} aria-label="Nuevo contacto">
        <label>
          Medio
          <select value={medio} onChange={(e) => setMedio(e.target.value)}>
            {Object.entries(nombresMedioContacto).map(([valor, nombre]) => (
              <option key={valor} value={valor}>
                {nombre}
              </option>
            ))}
          </select>
        </label>
        <label className="crece">
          Resultado
          <input value={resultado} onChange={(e) => setResultado(e.target.value)} maxLength={150} placeholder="Paga el jueves" />
        </label>
        <label className="crece">
          Notas
          <input value={observaciones} onChange={(e) => setObservaciones(e.target.value)} maxLength={500} />
        </label>
        <button type="submit" disabled={envio.enviando}>
          Registrar contacto
        </button>
      </form>
      <MensajeError error={envio.error} />
    </>
  )
}
