import { useState, type FormEvent, type InputHTMLAttributes, type ReactNode } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { ErrorApi } from '../api/cliente'
import { actualizarPaciente, crearPaciente, obtenerCatalogos, obtenerPaciente, type DatosPaciente } from '../api/pacientes'
import { useDatos } from '../comun/useDatos'

const vacio: DatosPaciente = {
  nombre: '',
  apellido: '',
  dni: '',
  fechaNacimiento: null,
  direccion: null,
  localidad: null,
  codigoPostal: null,
  email: null,
  telefono: null,
  telefonoLaboral: null,
  empresa: null,
  obraSocial: null,
  numeroAfiliado: null,
  planCobertura: null,
}

/** Alta (/pacientes/nuevo) y edición (/pacientes/:id/editar) de la ficha. */
export function FormularioPaciente() {
  const { id } = useParams()
  const idPaciente = id ? Number(id) : null
  const [estado] = useDatos(
    async () => ({
      catalogos: await obtenerCatalogos(),
      datos: idPaciente ? (await obtenerPaciente(idPaciente)).datos : vacio,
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
  return <Formulario idPaciente={idPaciente} inicial={estado.datos.datos} obrasSociales={estado.datos.catalogos.obrasSociales} />
}

function Formulario({ idPaciente, inicial, obrasSociales }: { idPaciente: number | null; inicial: DatosPaciente; obrasSociales: string[] }) {
  const navegar = useNavigate()
  const [datos, setDatos] = useState(inicial)
  const [errores, setErrores] = useState<Record<string, string>>({})
  const [mensaje, setMensaje] = useState<string | null>(null)
  const [enviando, setEnviando] = useState(false)

  const cambiar = (campo: keyof DatosPaciente) => (valor: string) =>
    setDatos((d) => ({ ...d, [campo]: valor === '' && campo !== 'nombre' && campo !== 'apellido' && campo !== 'dni' ? null : valor }))

  async function guardar(e: FormEvent) {
    e.preventDefault()
    setEnviando(true)
    setErrores({})
    setMensaje(null)
    try {
      const destino = idPaciente ?? (await crearPaciente(datos)).id
      if (idPaciente) await actualizarPaciente(idPaciente, datos)
      navegar(`/pacientes/${destino}`)
    } catch (error) {
      if (error instanceof ErrorApi) {
        setErrores(error.errores)
        setMensaje(error.message)
      } else setMensaje('Ocurrió un error inesperado.')
    } finally {
      setEnviando(false)
    }
  }

  const campo = (nombre: keyof DatosPaciente, etiqueta: string, props: InputHTMLAttributes<HTMLInputElement> = {}) => (
    <Campo etiqueta={etiqueta} error={errores[nombre]}>
      <input value={datos[nombre] ?? ''} onChange={(e) => cambiar(nombre)(e.target.value)} aria-invalid={!!errores[nombre]} {...props} />
    </Campo>
  )

  const particular = datos.obraSocial === null

  return (
    <section className="seccion">
      <h2>{idPaciente ? 'Editar paciente' : 'Nuevo paciente'}</h2>
      <form className="formulario formulario--ancho" onSubmit={guardar} noValidate>
        <fieldset>
          <legend>Datos personales</legend>
          {campo('apellido', 'Apellido', { required: true, autoFocus: true, maxLength: 100 })}
          {campo('nombre', 'Nombre', { required: true, maxLength: 100 })}
          {campo('dni', 'DNI', { required: true, maxLength: 20 })}
          {campo('fechaNacimiento', 'Fecha de nacimiento', { type: 'date' })}
        </fieldset>

        <fieldset>
          <legend>Contacto</legend>
          {campo('telefono', 'Teléfono', { type: 'tel', maxLength: 30 })}
          {campo('email', 'Email', { type: 'email', maxLength: 150 })}
          {campo('direccion', 'Dirección', { maxLength: 200 })}
          {campo('localidad', 'Localidad', { maxLength: 100 })}
          {campo('codigoPostal', 'Código postal', { maxLength: 15 })}
          {campo('empresa', 'Empresa donde trabaja', { maxLength: 100 })}
          {campo('telefonoLaboral', 'Teléfono laboral', { type: 'tel', maxLength: 30 })}
        </fieldset>

        <fieldset>
          <legend>Cobertura</legend>
          <Campo etiqueta="Obra social" error={errores.obraSocial}>
            <select
              value={datos.obraSocial ?? ''}
              onChange={(e) =>
                setDatos((d) => ({
                  ...d,
                  obraSocial: e.target.value || null,
                  ...(e.target.value ? {} : { numeroAfiliado: null, planCobertura: null }),
                }))
              }
            >
              <option value="">Particular (sin obra social)</option>
              {obrasSociales.map((o) => (
                <option key={o} value={o}>
                  {o}
                </option>
              ))}
            </select>
          </Campo>
          {!particular && campo('numeroAfiliado', 'Número de afiliado', { maxLength: 50 })}
          {!particular && campo('planCobertura', 'Plan', { maxLength: 100 })}
        </fieldset>

        {mensaje && (
          <p className="error" role="alert">
            {mensaje}
          </p>
        )}
        <div className="acciones">
          <button type="submit" disabled={enviando}>
            {idPaciente ? 'Guardar cambios' : 'Crear paciente'}
          </button>
          <Link className="boton" to={idPaciente ? `/pacientes/${idPaciente}` : '/pacientes'}>
            Cancelar
          </Link>
        </div>
      </form>
    </section>
  )
}

function Campo({ etiqueta, error, children }: { etiqueta: string; error?: string; children: ReactNode }) {
  return (
    <label>
      {etiqueta}
      {children}
      {error && <span className="error campo-error">{error}</span>}
    </label>
  )
}
