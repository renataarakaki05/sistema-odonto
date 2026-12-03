import { Link, useSearchParams } from 'react-router'
import { useEffect, useRef, useState } from 'react'
import { obtenerAgenda, type Disponibilidad, type Turno } from '../api/agenda'
import { diaLargo, fechaLarga, hora, leerFecha, lunesDe, mismoDia, sumarDias, textoDia, textoMomento } from '../comun/fechas'
import { useAhora } from '../comun/useAhora'
import { useDatos } from '../comun/useDatos'
import { huecosLibres, type Hueco } from './huecos'
import { TarjetaTurno } from './TarjetaTurno'

/** Semana de turnos. La semana elegida queda en la URL (?semana=AAAA-MM-DD, el lunes). */
export function VistaAgenda() {
  const [parametros, setParametros] = useSearchParams()
  const [verCancelados, setVerCancelados] = useState(false)
  const ahora = useAhora()
  const lunes = lunesDe(parametros.get('semana') ? leerFecha(parametros.get('semana')!) : ahora)
  const domingo = sumarDias(lunes, 6)
  const [estado, recargar] = useDatos(() => obtenerAgenda(textoDia(lunes), textoDia(domingo)), [textoDia(lunes)])

  const irA = (dia: Date) => setParametros({ semana: textoDia(lunesDe(dia)) })

  return (
    <section className="seccion seccion--ancha">
      <div className="barra">
        <h2>Agenda</h2>
        <div className="acciones">
          <Link className="boton" to="/agenda/horarios">
            Horarios de atención
          </Link>
          <Link className="boton boton--principal" to="/agenda/nuevo">
            Nuevo turno
          </Link>
        </div>
      </div>

      <div className="barra semana">
        <div className="acciones">
          <button type="button" onClick={() => irA(sumarDias(lunes, -7))} aria-label="Semana anterior">
            ←
          </button>
          <button type="button" onClick={() => irA(ahora)}>
            Hoy
          </button>
          <button type="button" onClick={() => irA(sumarDias(lunes, 7))} aria-label="Semana siguiente">
            →
          </button>
        </div>
        <strong>
          Semana del {fechaLarga(lunes)} al {fechaLarga(domingo)}
        </strong>
        <label className="casilla">
          <input type="checkbox" checked={verCancelados} onChange={(e) => setVerCancelados(e.target.checked)} />
          Ver cancelados
        </label>
      </div>

      {estado.tipo === 'cargando' && <p className="suave">Cargando…</p>}
      {estado.tipo === 'error' && (
        <p className="error" role="alert">
          {estado.mensaje}
        </p>
      )}
      {estado.tipo === 'listo' && (
        <Semana
          lunes={lunes}
          ahora={ahora}
          disponibilidades={estado.datos.disponibilidades}
          turnos={estado.datos.turnos.filter((t) => verCancelados || t.estadoTurno === 'Reservado')}
          todosLosTurnos={estado.datos.turnos}
          alCambiar={recargar}
        />
      )}
    </section>
  )
}

type PropsSemana = {
  lunes: Date
  ahora: Date
  disponibilidades: Disponibilidad[]
  turnos: Turno[]
  todosLosTurnos: Turno[]
  alCambiar: () => void
}

function Semana({ lunes, ahora, disponibilidades, turnos, todosLosTurnos, alCambiar }: PropsSemana) {
  const huecos = huecosLibres(disponibilidades, todosLosTurnos, ahora)
  const enConflicto = todosLosTurnos.filter((t) => t.tieneConflictoHorario && t.estadoTurno === 'Reservado')
  const dias = Array.from({ length: 7 }, (_, i) => sumarDias(lunes, i))
    .map((dia) => ({
      dia,
      horarios: disponibilidades.filter((d) => mismoDia(leerFecha(d.inicio), dia)),
      turnos: turnos.filter((t) => mismoDia(leerFecha(t.inicio), dia)),
      huecos: huecos.filter((h) => mismoDia(h.inicio, dia)),
    }))
    .filter((d) => d.horarios.length > 0 || d.turnos.length > 0)

  return (
    <>
      {enConflicto.length > 0 && (
        <p className="aviso aviso--alerta" role="alert">
          {enConflicto.length === 1 ? 'Un turno quedó' : `${enConflicto.length} turnos quedaron`} fuera del horario de atención.
          Hay que reprogramarlos o cancelarlos.
        </p>
      )}
      {dias.length === 0 ? (
        <p className="suave">
          No hay horarios de atención ni turnos esta semana. Los días de atención se cargan en{' '}
          <Link to="/agenda/horarios">Horarios de atención</Link>.
        </p>
      ) : (
        <div className="dias">
          {dias.map((d) => (
            <Dia key={textoDia(d.dia)} {...d} ahora={ahora} alCambiar={alCambiar} />
          ))}
        </div>
      )}
    </>
  )
}

type PropsDia = { dia: Date; ahora: Date; horarios: Disponibilidad[]; turnos: Turno[]; huecos: Hueco[]; alCambiar: () => void }

function Dia({ dia, ahora, horarios, turnos, huecos, alCambiar }: PropsDia) {
  const esHoy = mismoDia(dia, ahora)
  const referencia = useRef<HTMLElement>(null)

  // En el celular los días van uno abajo del otro: al abrir la semana, se baja hasta hoy si no se ve.
  // En pantalla ancha (días lado a lado) hoy ya está a la vista y no se mueve nada.
  useEffect(() => {
    const elemento = referencia.current
    if (!esHoy || !elemento?.scrollIntoView) return
    if (elemento.getBoundingClientRect().top > window.innerHeight * 0.6) elemento.scrollIntoView({ block: 'start' })
  }, [esHoy])

  // Turnos y horarios libres intercalados por hora.
  const filas = [
    ...turnos.map((t) => ({ momento: leerFecha(t.inicio), turno: t, hueco: null })),
    ...huecos.map((h) => ({ momento: h.inicio, turno: null, hueco: h })),
  ].sort((a, b) => a.momento.getTime() - b.momento.getTime())

  return (
    <article className="dia" aria-label={diaLargo(dia)} ref={referencia}>
      <h3>
        {diaLargo(dia)}
        {esHoy && <span className="etiqueta etiqueta--hoy">Hoy</span>}
      </h3>
      <p className="suave pequeno">
        {horarios.length === 0
          ? 'Sin horario de atención'
          : horarios
              .map((h) => `${h.estado === 'Bloqueada' ? 'Bloqueado' : 'Atiende'} ${hora(leerFecha(h.inicio))}–${hora(leerFecha(h.fin))}`)
              .join(' · ')}
      </p>
      <ul className="turnos">
        {filas.map((f) =>
          f.turno ? (
            <TarjetaTurno key={`t${f.turno.id}`} turno={f.turno} ahora={ahora} alCambiar={alCambiar} />
          ) : (
            <li key={`h${f.momento.getTime()}-${f.hueco!.idOdontologa}`} className="hueco">
              <Link to={`/agenda/nuevo?inicio=${textoMomento(f.momento)}&odontologa=${f.hueco!.idOdontologa}`}>
                {hora(f.momento)} · libre
              </Link>
            </li>
          ),
        )}
      </ul>
    </article>
  )
}
