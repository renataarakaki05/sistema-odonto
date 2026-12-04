import { useState, type FormEvent, type InputHTMLAttributes } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import { ErrorApi } from '../api/cliente'
import { obtenerObrasSociales, textoEdades, type ObraSocial } from '../api/obrasSociales'
import { actualizarPaciente, crearPaciente, obtenerPaciente, type DatosPaciente } from '../api/pacientes'
import { Campo } from '../comun/Campo'
import { edad } from '../comun/fechas'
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
  idObraSocial: null,
  numeroAfiliado: null,
  idPlan: null,
}

/** Alta (/pacientes/nuevo) y edición (/pacientes/:id/editar) de la ficha. */
export function FormularioPaciente() {
  const { id } = useParams()
  const idPaciente = id ? Number(id) : null
  const [estado] = useDatos(
    async () => ({
      obrasSociales: await obtenerObrasSociales(),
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
  return <Formulario idPaciente={idPaciente} inicial={estado.datos.datos} obrasSociales={estado.datos.obrasSociales} />
}

function Formulario({ idPaciente, inicial, obrasSociales }: { idPaciente: number | null; inicial: DatosPaciente; obrasSociales: ObraSocial[] }) {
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

  const particular = datos.idObraSocial === null
  // Se ofrecen las activas, y la que ya tenía el paciente aunque esté dada de baja.
  const opcionesObra = obrasSociales.filter((o) => o.activa || o.id === inicial.idObraSocial)
  const obra = obrasSociales.find((o) => o.id === datos.idObraSocial)
  const opcionesPlan = obra?.planes.filter((p) => p.activo || p.id === inicial.idPlan) ?? []
  const plan = obra?.planes.find((p) => p.id === datos.idPlan)
  const edadPaciente = datos.fechaNacimiento ? edad(datos.fechaNacimiento) : null
  const fueraDeEdad =
    plan && edadPaciente !== null &&
    ((plan.edadMinima !== null && edadPaciente < plan.edadMinima) || (plan.edadMaxima !== null && edadPaciente > plan.edadMaxima))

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
          <Campo etiqueta="Obra social" error={errores.idObraSocial}>
            <select
              value={datos.idObraSocial ?? ''}
              onChange={(e) =>
                setDatos((d) => ({
                  ...d,
                  idObraSocial: e.target.value ? Number(e.target.value) : null,
                  idPlan: null,
                  ...(e.target.value ? {} : { numeroAfiliado: null }),
                }))
              }
            >
              <option value="">Particular (sin obra social)</option>
              {opcionesObra.map((o) => (
                <option key={o.id} value={o.id}>
                  {o.nombre}
                  {o.activa ? '' : ' (dada de baja)'}
                </option>
              ))}
            </select>
          </Campo>
          {!particular && campo('numeroAfiliado', 'Número de afiliado', { maxLength: 50 })}
          {!particular && (
            <Campo etiqueta="Plan" error={errores.idPlan}>
              <select
                value={datos.idPlan ?? ''}
                onChange={(e) => setDatos((d) => ({ ...d, idPlan: e.target.value ? Number(e.target.value) : null }))}
              >
                <option value="">{opcionesPlan.length ? 'Sin elegir' : 'Esta obra social no tiene planes cargados'}</option>
                {opcionesPlan.map((p) => (
                  <option key={p.id} value={p.id}>
                    {p.nombre}
                    {p.activo ? '' : ' (dado de baja)'}
                  </option>
                ))}
              </select>
            </Campo>
          )}
          {fueraDeEdad && (
            <p className="aviso aviso--info">
              Ojo: el plan {plan.nombre} cubre ortodoncia {textoEdades(plan)} y el paciente tiene {edadPaciente}.
            </p>
          )}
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
