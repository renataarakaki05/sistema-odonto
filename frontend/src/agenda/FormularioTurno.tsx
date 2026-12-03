import { useEffect, useState, type FormEvent } from 'react'
import { Link, useNavigate, useSearchParams } from 'react-router'
import { crearTurno, duraciones, obtenerOdontologas, type Odontologa } from '../api/agenda'
import { ErrorApi } from '../api/cliente'
import { buscarPacientes, obtenerPaciente, type PacienteResumen } from '../api/pacientes'
import { Campo } from '../comun/Campo'
import { hora, leerFecha, lunesDe, textoDia } from '../comun/fechas'
import { useDatos } from '../comun/useDatos'

type PacienteElegido = { id: number; nombre: string; alertas: number; deudaVencida: boolean }

/**
 * Nuevo turno. Puede venir con datos ya elegidos: /agenda/nuevo?inicio=...&odontologa=...
 * (desde un horario libre de la agenda) o ?paciente=... (desde la ficha).
 */
export function FormularioTurno() {
  const [parametros] = useSearchParams()
  const idPaciente = Number(parametros.get('paciente')) || null
  const [estado] = useDatos(
    async () => ({
      odontologas: await obtenerOdontologas(),
      paciente: idPaciente ? await obtenerPaciente(idPaciente) : null,
    }),
    [idPaciente],
  )

  if (estado.tipo === 'cargando') return <p className="suave seccion">Cargando…</p>
  if (estado.tipo === 'error')
    return (
      <p className="error seccion" role="alert">
        {estado.mensaje}
      </p>
    )
  if (estado.datos.odontologas.length === 0)
    return <p className="seccion aviso aviso--info">Todavía no hay ninguna usuaria con rol de odontóloga.</p>

  const p = estado.datos.paciente
  return (
    <Formulario
      odontologas={estado.datos.odontologas}
      paciente={
        p && {
          id: p.id,
          nombre: `${p.datos.apellido}, ${p.datos.nombre}`,
          alertas: p.antecedentes.filter((a) => a.esAlerta).length,
          deudaVencida: p.deudaVencida,
        }
      }
      inicio={parametros.get('inicio')}
      idOdontologa={Number(parametros.get('odontologa')) || null}
    />
  )
}

type Props = { odontologas: Odontologa[]; paciente: PacienteElegido | null; inicio: string | null; idOdontologa: number | null }

function Formulario({ odontologas, paciente: inicial, inicio, idOdontologa }: Props) {
  const navegar = useNavigate()
  const momento = inicio ? leerFecha(inicio) : null
  const [paciente, setPaciente] = useState<PacienteElegido | null>(inicial)
  const [odontologa, setOdontologa] = useState(idOdontologa ?? odontologas[0].id)
  const [fecha, setFecha] = useState(momento ? textoDia(momento) : '')
  const [horaInicio, setHoraInicio] = useState(momento ? hora(momento) : '')
  const [minutos, setMinutos] = useState(30)
  const [esSobreturno, setEsSobreturno] = useState(false)
  const [observaciones, setObservaciones] = useState('')
  const [errores, setErrores] = useState<Record<string, string>>({})
  const [mensaje, setMensaje] = useState<string | null>(null)
  const [enviando, setEnviando] = useState(false)

  async function guardar(e: FormEvent) {
    e.preventDefault()
    const faltan: Record<string, string> = {}
    if (!paciente) faltan.idPaciente = 'Elegí el paciente.'
    if (!fecha) faltan.inicio = 'Indicá la fecha y la hora.'
    else if (!horaInicio) faltan.inicio = 'Indicá la hora.'
    setErrores(faltan)
    setMensaje(null)
    if (Object.keys(faltan).length > 0) return

    setEnviando(true)
    try {
      await crearTurno({
        idPaciente: paciente!.id,
        idOdontologa: odontologa,
        inicio: `${fecha}T${horaInicio}:00`,
        duracionMinutos: minutos,
        esSobreturno,
        observaciones: observaciones.trim() || null,
      })
      navegar(`/agenda?semana=${textoDia(lunesDe(leerFecha(fecha)))}`)
    } catch (error) {
      if (error instanceof ErrorApi) {
        setErrores(error.errores)
        setMensaje(error.message)
      } else setMensaje('Ocurrió un error inesperado.')
    } finally {
      setEnviando(false)
    }
  }

  return (
    <section className="seccion">
      <h2>Nuevo turno</h2>
      <form className="formulario formulario--ancho" onSubmit={guardar} noValidate>
        <fieldset>
          <legend>Paciente</legend>
          {paciente ? (
            <div className="elegido">
              <strong>{paciente.nombre}</strong>
              <button type="button" className="boton--chico" onClick={() => setPaciente(null)}>
                Cambiar
              </button>
            </div>
          ) : (
            <BuscadorPaciente alElegir={setPaciente} />
          )}
          {paciente && paciente.alertas > 0 && <p className="aviso aviso--alerta">Tiene alertas médicas. Revisá la ficha antes de la atención.</p>}
          {paciente?.deudaVencida && (
            <p className="aviso aviso--alerta">Tiene deuda vencida: no se le pueden dar turnos hasta que la cancele.</p>
          )}
          {errores.idPaciente && <span className="error campo-error">{errores.idPaciente}</span>}
        </fieldset>

        <fieldset>
          <legend>Horario</legend>
          {odontologas.length > 1 && (
            <Campo etiqueta="Odontóloga" error={errores.idOdontologa}>
              <select value={odontologa} onChange={(e) => setOdontologa(Number(e.target.value))}>
                {odontologas.map((o) => (
                  <option key={o.id} value={o.id}>
                    {o.nombre}
                  </option>
                ))}
              </select>
            </Campo>
          )}
          <Campo etiqueta="Fecha" error={errores.inicio}>
            <input type="date" value={fecha} onChange={(e) => setFecha(e.target.value)} aria-invalid={!!errores.inicio} required />
          </Campo>
          <Campo etiqueta="Hora">
            <input type="time" value={horaInicio} onChange={(e) => setHoraInicio(e.target.value)} aria-invalid={!!errores.inicio} required />
          </Campo>
          <Campo etiqueta="Duración" error={errores.duracionMinutos}>
            <select value={minutos} onChange={(e) => setMinutos(Number(e.target.value))}>
              {duraciones.map((d) => (
                <option key={d.minutos} value={d.minutos}>
                  {d.nombre}
                </option>
              ))}
            </select>
          </Campo>
          <label className="casilla">
            <input type="checkbox" checked={esSobreturno} onChange={(e) => setEsSobreturno(e.target.checked)} />
            Sobreturno (comparte el horario con otro turno)
          </label>
          <Campo etiqueta="Observaciones" error={errores.observaciones}>
            <input value={observaciones} onChange={(e) => setObservaciones(e.target.value)} maxLength={500} />
          </Campo>
        </fieldset>

        {mensaje && (
          <p className="error" role="alert">
            {mensaje}
          </p>
        )}
        <div className="acciones">
          <button type="submit" disabled={enviando}>
            Dar turno
          </button>
          <Link className="boton" to={fecha ? `/agenda?semana=${textoDia(lunesDe(leerFecha(fecha)))}` : '/agenda'}>
            Cancelar
          </Link>
        </div>
      </form>
    </section>
  )
}

function BuscadorPaciente({ alElegir }: { alElegir: (p: PacienteElegido) => void }) {
  const [texto, setTexto] = useState('')
  const [buscado, setBuscado] = useState('')
  const [resultados, setResultados] = useState<PacienteResumen[] | null>(null)

  useEffect(() => {
    const espera = setTimeout(() => setBuscado(texto.trim()), 300)
    return () => clearTimeout(espera)
  }, [texto])

  useEffect(() => {
    if (!buscado) return
    let vigente = true
    buscarPacientes(buscado)
      .then((r) => vigente && setResultados(r))
      .catch(() => vigente && setResultados([]))
    return () => {
      vigente = false
    }
  }, [buscado])

  return (
    <>
      <label>
        Buscar paciente
        <input
          type="search"
          value={texto}
          onChange={(e) => setTexto(e.target.value)}
          placeholder="Apellido, nombre o DNI"
          autoFocus
        />
      </label>
      {buscado && resultados && resultados.length === 0 && (
        <p className="suave pequeno">
          No se encontró. <Link to="/pacientes/nuevo">Cargar paciente nuevo</Link>
        </p>
      )}
      {buscado && resultados && resultados.length > 0 && (
        <ul className="opciones">
          {resultados.slice(0, 8).map((p) => (
            <li key={p.id}>
              <button
                type="button"
                onClick={() =>
                  alElegir({ id: p.id, nombre: `${p.apellido}, ${p.nombre}`, alertas: p.cantidadAlertas, deudaVencida: p.deudaVencida })
                }
              >
                {p.apellido}, {p.nombre} <span className="suave">· DNI {p.dni}</span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </>
  )
}
