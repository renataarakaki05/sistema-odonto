import { useState } from 'react'
import { Link } from 'react-router'
import { obtenerDeudores, obtenerTransferenciasSinFactura, registrarFactura, type TransferenciaSinFactura } from '../api/cobros'
import { formatoPesos } from '../api/pacientes'
import { useAhora } from '../comun/useAhora'
import { useDatos } from '../comun/useDatos'
import { useEnvio } from '../comun/useEnvio'
import { FormularioFactura, MensajeError } from './comunes'
import { fechaCorta, fechaYHora } from './reglas'

/** Quién debe (la deuda más vieja primero) y qué transferencias falta facturar. Los cobros se hacen desde la ficha. */
export function PantallaCobros() {
  return (
    <section className="seccion">
      <div className="barra">
        <h2>Cobros y deudas</h2>
      </div>
      <Deudores />
      <Transferencias />
    </section>
  )
}

function Deudores() {
  const [estado] = useDatos(obtenerDeudores, [])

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
