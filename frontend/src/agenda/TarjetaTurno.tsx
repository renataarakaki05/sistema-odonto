import { useState, type FormEvent } from 'react'
import { Link } from 'react-router'
import {
  cancelarTurno,
  confirmarAtencion,
  duraciones,
  registrarAsistencia,
  reprogramarTurno,
  type EstadoAsistencia,
  type Turno,
} from '../api/agenda'
import { ErrorApi } from '../api/cliente'
import { hora, leerFecha, mismoDia, textoDia } from '../comun/fechas'

type Modo = 'ver' | 'cancelar' | 'reprogramar'

/** Un turno de la agenda con las acciones que corresponden a su estado. */
export function TarjetaTurno({ turno: t, ahora, alCambiar }: { turno: Turno; ahora: Date; alCambiar: () => void }) {
  const [modo, setModo] = useState<Modo>('ver')
  const [error, setError] = useState<string | null>(null)
  const [enviando, setEnviando] = useState(false)

  const inicio = leerFecha(t.inicio)
  const fin = leerFecha(t.fin)
  const reservado = t.estadoTurno === 'Reservado'
  const esHoy = mismoDia(inicio, ahora)
  const llego = t.estadoAsistencia === 'Presente' || t.estadoAsistencia === 'Tardanza'
  const pendiente = reservado && t.estadoAsistencia === 'Pendiente'

  async function hacer(accion: () => Promise<void>) {
    setEnviando(true)
    setError(null)
    try {
      await accion()
      setModo('ver')
      alCambiar()
    } catch (e) {
      setError(e instanceof ErrorApi ? e.message : 'Ocurrió un error inesperado.')
    } finally {
      setEnviando(false)
    }
  }

  const asistencia = (estado: EstadoAsistencia) => () => hacer(() => registrarAsistencia(t.id, estado))

  return (
    <li className={`turno ${reservado ? '' : 'turno--cancelado'} ${t.tieneConflictoHorario && reservado ? 'turno--conflicto' : ''}`}>
      <div className="turno__cabecera">
        <span className="turno__hora">
          {hora(inicio)}–{hora(fin)}
        </span>
        <Link to={`/pacientes/${t.idPaciente}`} className="turno__paciente">
          {t.paciente}
        </Link>
      </div>
      <div className="etiquetas">
        {!reservado && <span className="etiqueta etiqueta--neutra">Cancelado</span>}
        {t.esSobreturno && <span className="etiqueta etiqueta--aviso">Sobreturno</span>}
        {t.tieneConflictoHorario && reservado && <span className="etiqueta etiqueta--alerta">Fuera de horario</span>}
        {t.cantidadAlertas > 0 && <span className="etiqueta etiqueta--alerta">Alertas médicas</span>}
        {t.deudaVencida && <span className="etiqueta etiqueta--alerta">Deuda vencida</span>}
        {reservado && <EstadoAsistenciaEtiqueta turno={t} />}
      </div>
      {t.observaciones && <p className="pequeno turno__nota">{t.observaciones}</p>}
      {!reservado && t.motivoCancelacion && <p className="pequeno suave turno__nota">Motivo: {t.motivoCancelacion}</p>}

      {reservado && modo === 'ver' && (
        <div className="acciones">
          {pendiente && esHoy && (
            <>
              <button type="button" className="boton--chico" disabled={enviando} onClick={asistencia('Presente')}>
                Llegó
              </button>
              <button type="button" className="boton--chico" disabled={enviando} onClick={asistencia('Tardanza')}>
                Llegó tarde
              </button>
              {ahora >= inicio && (
                <button type="button" className="boton--chico" disabled={enviando} onClick={asistencia('Ausente')}>
                  Faltó
                </button>
              )}
            </>
          )}
          {llego && t.idConsulta === null && (
            // Anotar la consulta también confirma la atención.
            <Link className="boton boton--chico boton--principal" to={`/pacientes/${t.idPaciente}?consultaTurno=${t.id}`}>
              Anotar consulta
            </Link>
          )}
          {t.idConsulta !== null && (
            <Link className="boton boton--chico" to={`/pacientes/${t.idPaciente}`}>
              Ver consulta
            </Link>
          )}
          {llego && !t.atencionConfirmada && (
            <button type="button" className="boton--chico" disabled={enviando} onClick={() => hacer(() => confirmarAtencion(t.id))}>
              Confirmar atención
            </button>
          )}
          {!pendiente && !t.atencionConfirmada && (
            <button type="button" className="boton--chico" disabled={enviando} onClick={asistencia('Pendiente')}>
              Deshacer
            </button>
          )}
          {pendiente && (
            <>
              <button type="button" className="boton--chico" onClick={() => setModo('reprogramar')}>
                Reprogramar
              </button>
              <button type="button" className="boton--chico" onClick={() => setModo('cancelar')}>
                Cancelar turno
              </button>
            </>
          )}
        </div>
      )}

      {modo === 'cancelar' && (
        <FormularioCancelar
          paciente={t.paciente}
          enviando={enviando}
          alConfirmar={(motivo) => hacer(() => cancelarTurno(t.id, motivo))}
          alVolver={() => {
            setModo('ver')
            setError(null)
          }}
        />
      )}
      {modo === 'reprogramar' && (
        <FormularioReprogramar
          turno={t}
          enviando={enviando}
          alGuardar={(nuevoInicio, minutos) => hacer(() => reprogramarTurno(t.id, nuevoInicio, minutos))}
          alVolver={() => {
            setModo('ver')
            setError(null)
          }}
        />
      )}
      {error && (
        <p className="error pequeno" role="alert">
          {error}
        </p>
      )}
    </li>
  )
}

function EstadoAsistenciaEtiqueta({ turno: t }: { turno: Turno }) {
  const llegada = t.horaLlegada ? ` ${hora(leerFecha(t.horaLlegada))}` : ''
  if (t.atencionConfirmada) return <span className="etiqueta etiqueta--ok">Atendido</span>
  switch (t.estadoAsistencia) {
    case 'Presente':
      return <span className="etiqueta etiqueta--ok">Llegó{llegada}</span>
    case 'Tardanza':
      return <span className="etiqueta etiqueta--aviso">Llegó tarde{llegada}</span>
    case 'Ausente':
      return <span className="etiqueta etiqueta--alerta">Faltó</span>
    default:
      return null
  }
}

function FormularioCancelar(props: { paciente: string; enviando: boolean; alConfirmar: (motivo: string) => void; alVolver: () => void }) {
  const [motivo, setMotivo] = useState('')
  function enviar(e: FormEvent) {
    e.preventDefault()
    props.alConfirmar(motivo)
  }
  return (
    <form className="formulario formulario--linea" onSubmit={enviar}>
      <label className="crece">
        Motivo de la cancelación
        <input value={motivo} onChange={(e) => setMotivo(e.target.value)} maxLength={500} required autoFocus />
      </label>
      <div className="acciones">
        <button type="submit" disabled={props.enviando || motivo.trim() === ''} aria-label={`Confirmar cancelación de ${props.paciente}`}>
          Confirmar cancelación
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
    </form>
  )
}

function FormularioReprogramar(props: { turno: Turno; enviando: boolean; alGuardar: (inicio: string, minutos: number) => void; alVolver: () => void }) {
  const inicio = leerFecha(props.turno.inicio)
  const minutosActuales = Math.round((leerFecha(props.turno.fin).getTime() - inicio.getTime()) / 60_000)
  const [fecha, setFecha] = useState(textoDia(inicio))
  const [horaInicio, setHoraInicio] = useState(hora(inicio))
  const [minutos, setMinutos] = useState(minutosActuales)
  const opciones = duraciones.some((d) => d.minutos === minutosActuales)
    ? duraciones
    : [...duraciones, { minutos: minutosActuales, nombre: `${minutosActuales} minutos` }]

  function enviar(e: FormEvent) {
    e.preventDefault()
    props.alGuardar(`${fecha}T${horaInicio}:00`, minutos)
  }
  return (
    <form className="formulario formulario--linea" onSubmit={enviar}>
      <label>
        Nueva fecha
        <input type="date" value={fecha} onChange={(e) => setFecha(e.target.value)} required />
      </label>
      <label>
        Hora
        <input type="time" value={horaInicio} onChange={(e) => setHoraInicio(e.target.value)} required />
      </label>
      <label>
        Duración
        <select value={minutos} onChange={(e) => setMinutos(Number(e.target.value))}>
          {opciones.map((d) => (
            <option key={d.minutos} value={d.minutos}>
              {d.nombre}
            </option>
          ))}
        </select>
      </label>
      <div className="acciones">
        <button type="submit" disabled={props.enviando}>
          Guardar horario
        </button>
        <button type="button" onClick={props.alVolver}>
          Volver
        </button>
      </div>
    </form>
  )
}
