import { useState, type FormEvent } from 'react'
import { Link, useParams, useSearchParams } from 'react-router'
import { ErrorApi } from '../api/cliente'
import {
  agregarAntecedente,
  darDeBajaAntecedente,
  formatoPesos,
  nombresTipoAntecedente,
  obtenerPaciente,
  type Antecedente,
  type PacienteDetalle,
} from '../api/pacientes'
import { CuentaPaciente } from '../cobros/CuentaPaciente'
import { HistoriaClinica } from '../consultas/HistoriaClinica'
import { useDatos } from '../comun/useDatos'

function edad(fechaNacimiento: string, hoy = new Date()) {
  const [a, m, d] = fechaNacimiento.split('-').map(Number)
  let anios = hoy.getFullYear() - a
  if (hoy.getMonth() + 1 < m || (hoy.getMonth() + 1 === m && hoy.getDate() < d)) anios--
  return anios
}

const fecha = (iso: string) => new Date(iso).toLocaleDateString('es-AR')

export function FichaPaciente() {
  const idPaciente = Number(useParams().id)
  const [consulta] = useSearchParams()
  const idTurno = consulta.get('consultaTurno') ? Number(consulta.get('consultaTurno')) : null
  const [estado, recargar] = useDatos(() => obtenerPaciente(idPaciente), [idPaciente])
  // Un cambio en la historia (un cargo generado) o en la cuenta refresca las dos y la deuda de arriba.
  const [version, setVersion] = useState(0)
  const huboCambios = () => {
    recargar()
    setVersion((v) => v + 1)
  }

  if (estado.tipo === 'cargando') return <p className="suave seccion">Cargando…</p>
  if (estado.tipo === 'error')
    return (
      <section className="seccion">
        <p className="error" role="alert">
          {estado.mensaje}
        </p>
        <Link to="/pacientes">Volver a pacientes</Link>
      </section>
    )

  const p = estado.datos
  const d = p.datos
  const alertas = p.antecedentes.filter((a) => a.esAlerta)

  return (
    <section className="seccion">
      <Link className="volver" to="/pacientes">
        ← Pacientes
      </Link>
      <div className="barra">
        <h2>
          {d.apellido}, {d.nombre}
        </h2>
        <div className="acciones">
          {!p.deudaVencida && (
            <Link className="boton" to={`/agenda/nuevo?paciente=${p.id}`}>
              Dar turno
            </Link>
          )}
          <Link className="boton" to={`/pacientes/${p.id}/editar`}>
            Editar datos
          </Link>
        </div>
      </div>

      {alertas.length > 0 && (
        <div className="aviso aviso--alerta" role="note" aria-label="Alertas">
          <strong>Atención:</strong> {alertas.map((a) => `${nombresTipoAntecedente[a.tipo]}: ${a.descripcion}`).join(' · ')}
        </div>
      )}
      {p.deuda > 0 && (
        <div className={`aviso ${p.deudaVencida ? 'aviso--alerta' : 'aviso--info'}`}>
          Debe {formatoPesos(p.deuda)}
          {p.deudaVencida && ' — deuda vencida: no se le pueden dar turnos nuevos hasta que la cancele.'}{' '}
          {/* La cuenta está al final de la ficha, después de toda la historia clínica. */}
          <button type="button" className="boton--chico" onClick={() => document.getElementById('cuenta')?.scrollIntoView({ block: 'start' })}>
            Ir a la cuenta
          </button>
        </div>
      )}

      <dl className="datos">
        <Dato titulo="DNI" valor={d.dni} />
        <Dato titulo="Nacimiento" valor={d.fechaNacimiento && `${fecha(d.fechaNacimiento + 'T00:00')} (${edad(d.fechaNacimiento)} años)`} />
        <Dato titulo="Teléfono" valor={d.telefono} />
        <Dato titulo="Email" valor={d.email} />
        <Dato titulo="Dirección" valor={[d.direccion, d.localidad, d.codigoPostal].filter(Boolean).join(', ')} />
        <Dato titulo="Trabajo" valor={[d.empresa, d.telefonoLaboral].filter(Boolean).join(' · ')} />
        <Dato
          titulo="Cobertura"
          valor={d.obraSocial ? [d.obraSocial, d.planCobertura && `plan ${d.planCobertura}`, d.numeroAfiliado && `afiliado ${d.numeroAfiliado}`].filter(Boolean).join(' · ') : 'Particular'}
        />
      </dl>

      <Antecedentes paciente={p} alCambiar={recargar} />
      <HistoriaClinica idPaciente={p.id} idTurno={idTurno} version={version} alCambiar={huboCambios} />
      <CuentaPaciente idPaciente={p.id} version={version} alCambiar={huboCambios} />
    </section>
  )
}

function Dato({ titulo, valor }: { titulo: string; valor: string | null | undefined }) {
  return (
    <div>
      <dt>{titulo}</dt>
      <dd>{valor || <span className="suave">—</span>}</dd>
    </div>
  )
}

function Antecedentes({ paciente, alCambiar }: { paciente: PacienteDetalle; alCambiar: () => void }) {
  const [tipo, setTipo] = useState('Alergia')
  const [descripcion, setDescripcion] = useState('')
  const [esAlerta, setEsAlerta] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [enviando, setEnviando] = useState(false)

  async function ejecutar(accion: () => Promise<unknown>) {
    setError(null)
    setEnviando(true)
    try {
      await accion()
      alCambiar()
      return true
    } catch (e) {
      setError(e instanceof ErrorApi ? (Object.values(e.errores)[0] ?? e.message) : 'Ocurrió un error inesperado.')
      return false
    } finally {
      setEnviando(false)
    }
  }

  async function agregar(e: FormEvent) {
    e.preventDefault()
    if (await ejecutar(() => agregarAntecedente(paciente.id, { tipo, descripcion, esAlerta }))) setDescripcion('')
  }

  function darDeBaja(a: Antecedente) {
    if (window.confirm(`¿Dar de baja "${a.descripcion}"? Queda registrado en el historial.`))
      void ejecutar(() => darDeBajaAntecedente(paciente.id, a.id))
  }

  return (
    <div className="bloque">
      <h3>Antecedentes</h3>
      {paciente.antecedentes.length === 0 ? (
        <p className="suave">Sin antecedentes cargados.</p>
      ) : (
        <ul className="antecedentes">
          {paciente.antecedentes.map((a) => (
            <li key={a.id} className={a.esAlerta ? 'antecedente--alerta' : undefined}>
              <div>
                <strong>{nombresTipoAntecedente[a.tipo]}:</strong> {a.descripcion}
                {a.esAlerta && <span className="etiqueta etiqueta--alerta">Alerta</span>}
                <div className="suave pequeno">
                  {fecha(a.fechaRegistro)} · {a.registradoPor}
                </div>
              </div>
              <button type="button" className="boton--chico" onClick={() => darDeBaja(a)} disabled={enviando} aria-label={`Dar de baja ${a.descripcion}`}>
                Dar de baja
              </button>
            </li>
          ))}
        </ul>
      )}

      <form className="formulario formulario--linea" onSubmit={agregar}>
        <label>
          Tipo
          <select value={tipo} onChange={(e) => setTipo(e.target.value)}>
            {Object.entries(nombresTipoAntecedente).map(([valor, nombre]) => (
              <option key={valor} value={valor}>
                {nombre}
              </option>
            ))}
          </select>
        </label>
        <label className="crece">
          Descripción
          <input value={descripcion} onChange={(e) => setDescripcion(e.target.value)} maxLength={500} required />
        </label>
        <label className="casilla">
          <input type="checkbox" checked={esAlerta} onChange={(e) => setEsAlerta(e.target.checked)} />
          Mostrar como alerta
        </label>
        <button type="submit" disabled={enviando}>
          Agregar
        </button>
      </form>
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
    </div>
  )
}
