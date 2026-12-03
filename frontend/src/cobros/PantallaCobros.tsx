import { useState } from 'react'
import { Link } from 'react-router'
import { obtenerDeudores, obtenerTransferenciasSinFactura, registrarFactura, type TransferenciaSinFactura } from '../api/cobros'
import { formatoPesos } from '../api/pacientes'
import { useAhora } from '../comun/useAhora'
import { useDatos } from '../comun/useDatos'
import { useEnvio } from '../comun/useEnvio'
import { generarCargo, marcarSinCargo, obtenerSinCobrar, type ConsultaSinCobrar } from '../api/consultas'
import { FormularioCargoConsulta } from '../consultas/HistoriaClinica'
import { FormularioFactura, FormularioMotivo, MensajeError } from './comunes'
import { fechaCorta, fechaYHora } from './reglas'

/** Quién debe (la deuda más vieja primero) y qué transferencias falta facturar. Los cobros se hacen desde la ficha. */
export function PantallaCobros() {
  // Generar el cargo de una consulta cambia quién debe: la lista de deudores se recarga con cada cambio.
  const [version, setVersion] = useState(0)

  return (
    <section className="seccion">
      <div className="barra">
        <h2>Cobros y deudas</h2>
      </div>
      <ConsultasSinCobrar alCambiar={() => setVersion((v) => v + 1)} />
      <Deudores version={version} />
      <Transferencias />
    </section>
  )
}

/** Consultas atendidas a las que recepción todavía no les generó el cargo ni marcó que no se cobran. */
function ConsultasSinCobrar({ alCambiar }: { alCambiar: () => void }) {
  const [estado, recargar] = useDatos(obtenerSinCobrar, [])
  const cambio = () => {
    recargar()
    alCambiar()
  }

  return (
    <section className="bloque" aria-label="Consultas sin cobrar">
      <h3>Consultas sin cobrar</h3>
      {estado.tipo === 'cargando' && <p className="suave">Cargando…</p>}
      {estado.tipo === 'error' && (
        <p className="error" role="alert">
          {estado.mensaje}
        </p>
      )}
      {estado.tipo === 'listo' &&
        (estado.datos.length === 0 ? (
          <p className="suave">No hay consultas pendientes de cobro.</p>
        ) : (
          <ul className="movimientos">
            {estado.datos.map((c) => (
              <ItemSinCobrar key={c.idConsulta} consulta={c} alCambiar={cambio} />
            ))}
          </ul>
        ))}
    </section>
  )
}

function ItemSinCobrar({ consulta: c, alCambiar }: { consulta: ConsultaSinCobrar; alCambiar: () => void }) {
  const [modo, setModo] = useState<'ver' | 'cargo' | 'sin-cargo'>('ver')
  const envio = useEnvio()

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
    <li className="movimiento">
      <div className="movimiento__linea">
        <span className="suave">{fechaYHora(c.fecha)}</span>
        <Link className="movimiento__concepto" to={`/pacientes/${c.idPaciente}`}>
          {c.paciente}
        </Link>
      </div>
      <div className="pequeno">{c.concepto}</div>
      {modo === 'ver' && (
        <div className="acciones">
          <button type="button" className="boton--chico boton--principal" onClick={() => setModo('cargo')} aria-label={`Generar cargo para ${c.paciente}`}>
            Generar cargo
          </button>
          <button type="button" className="boton--chico" onClick={() => setModo('sin-cargo')} aria-label={`No se cobra a ${c.paciente}`}>
            No se cobra
          </button>
        </div>
      )}
      {modo === 'cargo' && (
        <FormularioCargoConsulta
          concepto={c.concepto}
          enviando={envio.enviando}
          alGuardar={(descripcion, importe) => hacer(() => generarCargo(c.idPaciente, c.idConsulta, descripcion, importe))}
          alVolver={volver}
        />
      )}
      {modo === 'sin-cargo' && (
        <FormularioMotivo
          etiqueta="Por qué no se cobra"
          textoBoton="Confirmar"
          nombreAccesible="Confirmar que no se cobra"
          enviando={envio.enviando}
          alConfirmar={(motivo) => hacer(() => marcarSinCargo(c.idPaciente, c.idConsulta, motivo))}
          alVolver={volver}
        />
      )}
      <MensajeError error={envio.error} />
    </li>
  )
}

function Deudores({ version }: { version: number }) {
  const [estado] = useDatos(obtenerDeudores, [version])

  return (
    <section className="bloque" aria-label="Deudores">
      <h3>Deudores</h3>
      {estado.tipo === 'cargando' && <p className="suave">Cargando…</p>}
      {estado.tipo === 'error' && (
        <p className="error" role="alert">
          {estado.mensaje}
        </p>
      )}
      {estado.tipo === 'listo' &&
        (estado.datos.length === 0 ? (
          <p className="suave">Nadie debe nada.</p>
        ) : (
          <>
            <p className="suave pequeno">
              Total adeudado: {formatoPesos(estado.datos.reduce((s, d) => s + d.deuda, 0))}. Con deuda vencida (más de 3 días) no se dan turnos nuevos.
            </p>
            <div className="tabla-contenedor">
              <table className="tabla">
                <thead>
                  <tr>
                    <th>Paciente</th>
                    <th>Teléfono</th>
                    <th className="numero">Debe</th>
                    <th className="numero">Vencido</th>
                    <th className="numero">Días</th>
                    <th>Último contacto</th>
                  </tr>
                </thead>
                <tbody>
                  {estado.datos.map((d) => (
                    <tr key={d.idPaciente} className={d.deudaVencida > 0 ? 'fila--alerta' : undefined}>
                      <td>
                        <Link to={`/pacientes/${d.idPaciente}`}>
                          {d.apellido}, {d.nombre}
                        </Link>
                        {d.saldoAFavor > 0 && <div className="suave pequeno">A favor sin aplicar: {formatoPesos(d.saldoAFavor)}</div>}
                      </td>
                      <td className="sin-cortar">{d.telefono ?? <span className="suave">—</span>}</td>
                      <td className="numero">{formatoPesos(d.deuda)}</td>
                      <td className="numero">{d.deudaVencida > 0 ? formatoPesos(d.deudaVencida) : <span className="suave">—</span>}</td>
                      <td className="numero">{d.diasDeudaMasAntigua}</td>
                      <td>{d.ultimoContacto ? fechaCorta(d.ultimoContacto) : <span className="suave">Nunca</span>}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </>
        ))}
    </section>
  )
}

function Transferencias() {
  const [estado, recargar] = useDatos(obtenerTransferenciasSinFactura, [])
  const ahora = useAhora()

  return (
    <section className="bloque" aria-label="Transferencias sin factura">
      <h3>Transferencias sin factura</h3>
      {estado.tipo === 'cargando' && <p className="suave">Cargando…</p>}
      {estado.tipo === 'error' && (
        <p className="error" role="alert">
          {estado.mensaje}
        </p>
      )}
      {estado.tipo === 'listo' &&
        (estado.datos.length === 0 ? (
          <p className="suave">Todas las transferencias tienen su factura.</p>
        ) : (
          <ul className="movimientos">
            {estado.datos.map((t) => (
              <ItemTransferencia key={t.idPago} transferencia={t} hoy={ahora} alCambiar={recargar} />
            ))}
          </ul>
        ))}
    </section>
  )
}

function ItemTransferencia({ transferencia: t, hoy, alCambiar }: { transferencia: TransferenciaSinFactura; hoy: Date; alCambiar: () => void }) {
  const [cargando, setCargando] = useState(false)
  const envio = useEnvio()

  async function guardar(numero: string, fecha: string) {
    if (await envio.ejecutar(() => registrarFactura(t.idPaciente, t.idPago, numero, fecha))) {
      setCargando(false)
      alCambiar()
    }
  }

  return (
    <li className="movimiento">
      <div className="movimiento__linea">
        <span className="suave">{fechaYHora(t.fecha)}</span>
        <Link className="movimiento__concepto" to={`/pacientes/${t.idPaciente}`}>
          {t.paciente}
        </Link>
        <span className="importe">{formatoPesos(t.importe)}</span>
      </div>
      {t.email && <div className="suave pequeno">{t.email}</div>}
      {cargando ? (
        <FormularioFactura
          hoy={hoy}
          enviando={envio.enviando}
          alGuardar={guardar}
          alVolver={() => {
            setCargando(false)
            envio.limpiarError()
          }}
        />
      ) : (
        <div className="acciones">
          <button type="button" className="boton--chico" onClick={() => setCargando(true)} aria-label={`Cargar factura de ${t.paciente}`}>
            Cargar factura
          </button>
        </div>
      )}
      <MensajeError error={envio.error} />
    </li>
  )
}
