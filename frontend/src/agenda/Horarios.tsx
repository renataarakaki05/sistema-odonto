import { useState, type FormEvent } from 'react'
import { Link } from 'react-router'
import { crearDisponibilidad, eliminarDisponibilidad, obtenerAgenda, obtenerOdontologas, type Disponibilidad } from '../api/agenda'
import { ErrorApi } from '../api/cliente'
import { Campo } from '../comun/Campo'
import { diaLargo, hora, leerFecha, sumarDias, textoDia } from '../comun/fechas'
import { useDatos } from '../comun/useDatos'

const repeticiones = [
  { semanas: 1, nombre: 'Solo ese día' },
  { semanas: 4, nombre: 'Ese día de la semana, 4 semanas' },
  { semanas: 13, nombre: 'Ese día de la semana, 3 meses' },
  { semanas: 26, nombre: 'Ese día de la semana, 6 meses' },
]

/** Días y horas en que la odontóloga atiende, y bloqueos (vacaciones, trámites). Muestra las próximas 6 semanas. */
export function Horarios() {
  const [estado, recargar] = useDatos(async () => {
    const hoy = new Date()
    return {
      odontologas: await obtenerOdontologas(),
      agenda: await obtenerAgenda(textoDia(hoy), textoDia(sumarDias(hoy, 41))),
    }
  }, [])

  if (estado.tipo === 'cargando') return <p className="suave seccion">Cargando…</p>
  if (estado.tipo === 'error')
    return (
      <p className="error seccion" role="alert">
        {estado.mensaje}
      </p>
    )
  const { odontologas, agenda } = estado.datos
  if (odontologas.length === 0)
    return <p className="seccion aviso aviso--info">Todavía no hay ninguna usuaria con rol de odontóloga.</p>

  return (
    <section className="seccion">
      <Link className="volver" to="/agenda">
        ← Agenda
      </Link>
      <h2>Horarios de atención</h2>
      <p className="suave">
        Los turnos solo se pueden dar dentro de un horario de atención. Para un día que no se atiende (vacaciones, un trámite), cargá un
        bloqueo: los turnos que ya estén en ese horario quedan marcados para reprogramar.
      </p>
      <NuevoHorario odontologas={odontologas} alGuardar={recargar} />
      <ListaHorarios horarios={agenda.disponibilidades} odontologas={odontologas.length > 1 ? odontologas : null} alCambiar={recargar} />
    </section>
  )
}

function NuevoHorario({ odontologas, alGuardar }: { odontologas: { id: number; nombre: string }[]; alGuardar: () => void }) {
  const [odontologa, setOdontologa] = useState(odontologas[0].id)
  const [estado, setEstado] = useState<'Disponible' | 'Bloqueada'>('Disponible')
  const [fecha, setFecha] = useState('')
  const [desde, setDesde] = useState('06:00')
  const [hasta, setHasta] = useState('14:00')
  const [semanas, setSemanas] = useState(1)
  const [errores, setErrores] = useState<Record<string, string>>({})
  const [mensaje, setMensaje] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)
  const [enviando, setEnviando] = useState(false)

  async function guardar(e: FormEvent) {
    e.preventDefault()
    setErrores({})
    setMensaje(null)
    if (!fecha) {
      setErrores({ fecha: 'Indicá la fecha.' })
      return
    }
    setEnviando(true)
    try {
      const { ids } = await crearDisponibilidad({ idOdontologa: odontologa, fecha, desde, hasta, estado, semanas })
      setMensaje({ tipo: 'ok', texto: ids.length === 1 ? 'Horario guardado.' : `Se guardaron ${ids.length} días.` })
      alGuardar()
    } catch (error) {
      if (error instanceof ErrorApi) {
        setErrores(error.errores)
        setMensaje({ tipo: 'error', texto: error.message })
      } else setMensaje({ tipo: 'error', texto: 'Ocurrió un error inesperado.' })
    } finally {
      setEnviando(false)
    }
  }

  return (
    <form className="formulario formulario--ancho" onSubmit={guardar} noValidate>
      <fieldset>
        <legend>Agregar</legend>
        {odontologas.length > 1 && (
          <Campo etiqueta="Odontóloga">
            <select value={odontologa} onChange={(e) => setOdontologa(Number(e.target.value))}>
              {odontologas.map((o) => (
                <option key={o.id} value={o.id}>
                  {o.nombre}
                </option>
              ))}
            </select>
          </Campo>
        )}
        <Campo etiqueta="Tipo">
          <select value={estado} onChange={(e) => setEstado(e.target.value as 'Disponible' | 'Bloqueada')}>
            <option value="Disponible">Atiende</option>
            <option value="Bloqueada">No atiende (bloqueo)</option>
          </select>
        </Campo>
        <Campo etiqueta="Fecha" error={errores.fecha}>
          <input type="date" value={fecha} onChange={(e) => setFecha(e.target.value)} aria-invalid={!!errores.fecha} />
        </Campo>
        <div className="formulario--linea">
          <Campo etiqueta="Desde" error={errores.desde}>
            <input type="time" value={desde} onChange={(e) => setDesde(e.target.value)} />
          </Campo>
          <Campo etiqueta="Hasta" error={errores.hasta}>
            <input type="time" value={hasta} onChange={(e) => setHasta(e.target.value)} />
          </Campo>
        </div>
        <Campo etiqueta="Repetir" error={errores.semanas}>
          <select value={semanas} onChange={(e) => setSemanas(Number(e.target.value))}>
            {repeticiones.map((r) => (
              <option key={r.semanas} value={r.semanas}>
                {r.nombre}
              </option>
            ))}
          </select>
        </Campo>
      </fieldset>
      {mensaje && (
        <p className={mensaje.tipo === 'ok' ? 'ok' : 'error'} role={mensaje.tipo === 'ok' ? 'status' : 'alert'}>
          {mensaje.texto}
        </p>
      )}
      <div className="acciones">
        <button type="submit" disabled={enviando}>
          Guardar horario
        </button>
      </div>
    </form>
  )
}

function ListaHorarios(props: { horarios: Disponibilidad[]; odontologas: { id: number; nombre: string }[] | null; alCambiar: () => void }) {
  const [error, setError] = useState<string | null>(null)

  async function quitar(h: Disponibilidad) {
    const aviso =
      h.estado === 'Disponible'
        ? 'Si hay turnos en ese horario, van a quedar marcados como fuera de horario para reprogramarlos. ¿Quitar el horario?'
        : '¿Quitar el bloqueo?'
    if (!window.confirm(aviso)) return
    setError(null)
    try {
      await eliminarDisponibilidad(h.id)
      props.alCambiar()
    } catch (e) {
      setError(e instanceof ErrorApi ? e.message : 'Ocurrió un error inesperado.')
    }
  }

  return (
    <div className="bloque">
      <h3>Próximas 6 semanas</h3>
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
      {props.horarios.length === 0 ? (
        <p className="suave">No hay horarios cargados.</p>
      ) : (
        <ul className="antecedentes">
          {props.horarios.map((h) => {
            const inicio = leerFecha(h.inicio)
            const texto = `${diaLargo(inicio)}, ${hora(inicio)} a ${hora(leerFecha(h.fin))}`
            return (
              <li key={h.id} className={h.estado === 'Bloqueada' ? 'antecedente--alerta' : ''}>
                <span>
                  <strong>{h.estado === 'Bloqueada' ? 'No atiende' : 'Atiende'}</strong> · {texto}
                  {props.odontologas && <span className="suave"> · {props.odontologas.find((o) => o.id === h.idOdontologa)?.nombre}</span>}
                </span>
                <button type="button" className="boton--chico" onClick={() => quitar(h)} aria-label={`Quitar ${texto}`}>
                  Quitar
                </button>
              </li>
            )
          })}
        </ul>
      )}
    </div>
  )
}
