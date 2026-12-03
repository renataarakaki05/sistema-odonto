import { useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router'
import { obtenerOdontologas } from '../api/agenda'
import { leerImporte } from '../api/cobros'
import {
  aclararConsulta,
  corregirConsulta,
  crearConsulta,
  desmarcarSinCargo,
  generarCargo,
  marcarSinCargo,
  obtenerHistoria,
  type Consulta,
  type SolicitudConsulta,
} from '../api/consultas'
import { formatoPesos } from '../api/pacientes'
import { FormularioMotivo, MensajeError } from '../cobros/comunes'
import { fechaCorta, fechaYHora } from '../cobros/reglas'
import { leerFecha, textoDia } from '../comun/fechas'
import { useAhora } from '../comun/useAhora'
import { useDatos } from '../comun/useDatos'
import { useEnvio } from '../comun/useEnvio'

/**
 * Historia clínica del paciente: una tarjeta por consulta, la más nueva arriba. Lo escrito se
 * corrige el mismo día; después solo se agregan aclaraciones. Si se llega desde un turno
 * (?consultaTurno=5), el formulario se abre listo para anotar la consulta de ese turno.
 */
export function HistoriaClinica(props: { idPaciente: number; idTurno: number | null; version: number; alCambiar: () => void }) {
  const { idPaciente } = props
  const [estado, recargar] = useDatos(() => obtenerHistoria(idPaciente), [idPaciente, props.version])
  const [nueva, setNueva] = useState(props.idTurno !== null)
  const ahora = useAhora()
  const navegar = useNavigate()

  const cerrarNueva = () => {
    setNueva(false)
    if (props.idTurno !== null) navegar(`/pacientes/${idPaciente}`, { replace: true })
  }
  const cambio = () => {
    recargar()
    props.alCambiar()
  }

  const proximo =
    estado.tipo === 'listo'
      ? estado.datos.find((c) => c.proximoControl && c.proximoControl >= textoDia(ahora))
      : undefined

  return (
    <section className="bloque" aria-label="Historia clínica">
      <div className="barra">
        <h3>Historia clínica</h3>
        {!nueva && (
          <button type="button" className="boton--principal" onClick={() => setNueva(true)}>
            Nueva consulta
          </button>
        )}
      </div>

      {proximo && (
        <p className="aviso aviso--info">
          Próximo control: <strong>{fechaCorta(proximo.proximoControl!)}</strong>
          {proximo.notaProximoControl && ` — ${proximo.notaProximoControl}`}
        </p>
      )}

      {nueva && (
        <FormularioConsulta
          titulo={props.idTurno !== null ? 'Consulta del turno' : 'Nueva consulta'}
          inicial={null}
          pedirOdontologa={props.idTurno === null}
          alGuardar={(datos) => crearConsulta(idPaciente, { ...datos, idTurno: props.idTurno })}
          alTerminar={() => {
            cerrarNueva()
            cambio()
          }}
          alVolver={cerrarNueva}
        />
      )}

      {estado.tipo === 'cargando' && <p className="suave">Cargando…</p>}
      {estado.tipo === 'error' && (
        <p className="error" role="alert">
          {estado.mensaje}
        </p>
      )}
      {estado.tipo === 'listo' &&
        (estado.datos.length === 0 ? (
          <p className="suave">Todavía no hay consultas anotadas.</p>
        ) : (
          <ul className="movimientos">
            {estado.datos.map((c) => (
              <TarjetaConsulta key={c.id} idPaciente={idPaciente} consulta={c} alCambiar={cambio} />
            ))}
          </ul>
        ))}
    </section>
  )
}

type Datos = Omit<SolicitudConsulta, 'idTurno'>

function FormularioConsulta(props: {
  titulo: string
  inicial: Consulta | null
  pedirOdontologa: boolean
  alGuardar: (datos: Datos) => Promise<unknown>
  alTerminar: () => void
  alVolver: () => void
}) {
  const c = props.inicial
  const [motivo, setMotivo] = useState(c?.motivo ?? '')
  const [trabajos, setTrabajos] = useState(c?.trabajos.join('\n') ?? '')
  const [evolucion, setEvolucion] = useState(c?.evolucion ?? '')
  const [proximo, setProximo] = useState(c?.proximoControl ?? '')
  const [nota, setNota] = useState(c?.notaProximoControl ?? '')
  const [idOdontologa, setIdOdontologa] = useState<number | null>(null)
  const [odontologas] = useDatos(() => (props.pedirOdontologa ? obtenerOdontologas() : Promise.resolve([])), [props.pedirOdontologa])
  const envio = useEnvio()

  const lista = odontologas.tipo === 'listo' ? odontologas.datos : []
  const elegida = idOdontologa ?? lista[0]?.id ?? null
  const vacia = trabajos.trim() === '' && evolucion.trim() === ''

  async function enviar(e: FormEvent) {
    e.preventDefault()
    const ok = await envio.ejecutar(() =>
      props.alGuardar({
        idOdontologa: props.pedirOdontologa ? elegida : null,
        motivo: motivo.trim() || null,
        trabajos: trabajos.split('\n').map((t) => t.trim()).filter(Boolean),
        evolucion: evolucion.trim() || null,
        proximoControl: proximo || null,
        notaProximoControl: nota.trim() || null,
      }),
    )
    if (ok) props.alTerminar()
  }

  return (
    <form className="formulario panel" onSubmit={enviar} aria-label={props.titulo}>
      <strong>{props.titulo}</strong>
      {props.pedirOdontologa && lista.length > 1 && (
        <label>
          Atendió
          <select value={elegida ?? ''} onChange={(e) => setIdOdontologa(Number(e.target.value))}>
            {lista.map((o) => (
              <option key={o.id} value={o.id}>
                {o.nombre}
              </option>
            ))}
          </select>
        </label>
      )}
      <label>
        Motivo de la consulta
        <input value={motivo} onChange={(e) => setMotivo(e.target.value)} maxLength={500} placeholder="Control mensual" autoFocus />
      </label>
      <label>
        Trabajos realizados (uno por renglón)
        <textarea value={trabajos} onChange={(e) => setTrabajos(e.target.value)} rows={3} placeholder={'Cambio de arco superior\nLigaduras'} />
      </label>
      <label>
        Evolución y observaciones
        <textarea value={evolucion} onChange={(e) => setEvolucion(e.target.value)} rows={3} maxLength={4000} />
      </label>
      <div className="formulario--linea">
        <label>
          Próximo control
          <input type="date" value={proximo} onChange={(e) => setProximo(e.target.value)} />
        </label>
        <label className="crece">
          Para qué
          <input value={nota} onChange={(e) => setNota(e.target.value)} maxLength={500} placeholder="Ajuste de arco" />
        </label>
      </div>
      <div className="acciones">
        <button type="submit" disabled={envio.enviando || vacia}>
          Guardar consulta
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
      {vacia && <p className="suave pequeno">Anotá los trabajos realizados o la evolución.</p>}
      <MensajeError error={envio.error} />
    </form>
  )
}

type Modo = 'ver' | 'corregir' | 'aclarar' | 'cargo' | 'sin-cargo'

function TarjetaConsulta({ idPaciente, consulta: c, alCambiar }: { idPaciente: number; consulta: Consulta; alCambiar: () => void }) {
  const [modo, setModo] = useState<Modo>('ver')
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

  if (modo === 'corregir')
    return (
      <li className="movimiento">
        <FormularioConsulta
          titulo={`Corregir consulta del ${fechaCorta(c.fecha)}`}
          inicial={c}
          pedirOdontologa={false}
          alGuardar={(datos) => corregirConsulta(idPaciente, c.id, { ...datos, idTurno: c.idTurno })}
          alTerminar={() => {
            setModo('ver')
            alCambiar()
          }}
          alVolver={volver}
        />
      </li>
    )

  return (
    <li className="movimiento consulta">
      <div className="movimiento__linea">
        <span className="suave">{fechaYHora(c.fecha)}</span>
        <span className="movimiento__concepto">{c.motivo ?? 'Consulta'}</span>
        <span className="suave pequeno">{c.odontologa}</span>
      </div>
      {c.trabajos.length > 0 && (
        <ul className="trabajos">
          {c.trabajos.map((t, i) => (
            <li key={i}>{t}</li>
          ))}
        </ul>
      )}
      {c.evolucion && <p className="movimiento__nota consulta__texto">{c.evolucion}</p>}
      {c.proximoControl && (
        <p className="pequeno movimiento__nota">
          Próximo control: {fechaCorta(c.proximoControl)}
          {c.notaProximoControl && ` — ${c.notaProximoControl}`}
        </p>
      )}
      {c.aclaraciones.map((a, i) => (
        <p key={i} className="aclaracion pequeno">
          <strong>Aclaración</strong> ({fechaYHora(a.fecha)}, {a.autora}): {a.texto}
        </p>
      ))}
      <div className="etiquetas">
        <EstadoCobro consulta={c} />
        <span className="suave pequeno">
          Escribió {c.registradaPor}
          {leerFecha(c.fechaRegistro).toDateString() !== leerFecha(c.fecha).toDateString() && ` el ${fechaCorta(c.fechaRegistro)}`}
        </span>
      </div>

      {modo === 'ver' && (
        <div className="acciones">
          {c.editable ? (
            <button type="button" className="boton--chico" onClick={() => setModo('corregir')}>
              Corregir
            </button>
          ) : (
            <button type="button" className="boton--chico" onClick={() => setModo('aclarar')}>
              Agregar aclaración
            </button>
          )}
          {c.estadoCobro === 'Pendiente' && (
            <>
              <button type="button" className="boton--chico boton--principal" onClick={() => setModo('cargo')}>
                Generar cargo
              </button>
              <button type="button" className="boton--chico" onClick={() => setModo('sin-cargo')}>
                No se cobra
              </button>
            </>
          )}
          {c.estadoCobro === 'SinCargo' && (
            <button type="button" className="boton--chico" disabled={envio.enviando} onClick={() => hacer(() => desmarcarSinCargo(idPaciente, c.id))}>
              Deshacer "no se cobra"
            </button>
          )}
        </div>
      )}
      {modo === 'aclarar' && (
        <FormularioAclaracion enviando={envio.enviando} alGuardar={(texto) => hacer(() => aclararConsulta(idPaciente, c.id, texto))} alVolver={volver} />
      )}
      {modo === 'cargo' && (
        <FormularioCargoConsulta
          concepto={c.conceptoSugerido}
          enviando={envio.enviando}
          alGuardar={(descripcion, importe) => hacer(() => generarCargo(idPaciente, c.id, descripcion, importe))}
          alVolver={volver}
        />
      )}
      {modo === 'sin-cargo' && (
        <FormularioMotivo
          etiqueta="Por qué no se cobra"
          textoBoton="Confirmar"
          nombreAccesible="Confirmar que no se cobra"
          enviando={envio.enviando}
          alConfirmar={(motivo) => hacer(() => marcarSinCargo(idPaciente, c.id, motivo))}
          alVolver={volver}
        />
      )}
      <MensajeError error={envio.error} />
    </li>
  )
}

function EstadoCobro({ consulta: c }: { consulta: Consulta }) {
  switch (c.estadoCobro) {
    case 'ConCargo':
      return <span className="etiqueta etiqueta--ok">Cargo: {c.cargos.map((g) => formatoPesos(g.importe)).join(' + ')}</span>
    case 'SinCargo':
      return <span className="etiqueta etiqueta--neutra">No se cobra: {c.motivoSinCargo}</span>
    default:
      return <span className="etiqueta etiqueta--aviso">Sin cobrar</span>
  }
}

function FormularioAclaracion(props: { enviando: boolean; alGuardar: (texto: string) => void; alVolver: () => void }) {
  const [texto, setTexto] = useState('')
  function enviar(e: FormEvent) {
    e.preventDefault()
    props.alGuardar(texto.trim())
  }
  return (
    <form className="formulario" onSubmit={enviar}>
      <label>
        Aclaración
        <textarea value={texto} onChange={(e) => setTexto(e.target.value)} rows={2} maxLength={1000} required autoFocus />
      </label>
      <p className="suave pequeno">La consulta es de un día anterior: lo escrito no se cambia, se agrega la aclaración con fecha y autora.</p>
      <div className="acciones">
        <button type="submit" disabled={props.enviando || texto.trim() === ''}>
          Guardar aclaración
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
    </form>
  )
}

/** Recepción genera el cargo de la consulta: concepto sugerido con los trabajos, importe a mano. */
export function FormularioCargoConsulta(props: {
  concepto: string
  enviando: boolean
  alGuardar: (descripcion: string, importe: number) => void
  alVolver: () => void
}) {
  const [descripcion, setDescripcion] = useState(props.concepto)
  const [importe, setImporte] = useState('')
  const monto = leerImporte(importe)
  function enviar(e: FormEvent) {
    e.preventDefault()
    props.alGuardar(descripcion.trim(), monto)
  }
  return (
    <form className="formulario formulario--linea" onSubmit={enviar}>
      <label className="crece">
        Concepto del cargo
        <input value={descripcion} onChange={(e) => setDescripcion(e.target.value)} maxLength={250} required />
      </label>
      <label>
        Importe
        <input inputMode="decimal" value={importe} onChange={(e) => setImporte(e.target.value)} required autoFocus />
      </label>
      <div className="acciones">
        <button type="submit" disabled={props.enviando || !(monto > 0) || descripcion.trim() === ''}>
          Guardar cargo
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
    </form>
  )
}
