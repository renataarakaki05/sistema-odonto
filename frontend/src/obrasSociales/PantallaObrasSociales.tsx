import { useState, type FormEvent } from 'react'
import { useSearchParams } from 'react-router'
import { leerImporte } from '../api/cobros'
import {
  actualizarObraSocial,
  actualizarPlan,
  borrarLista,
  crearLista,
  crearObraSocial,
  crearPractica,
  fijarImporte,
  importarPlanilla,
  listaVigente,
  obtenerLista,
  obtenerListas,
  obtenerObrasSociales,
  textoEdades,
  agregarPlan,
  type ListaDetalle,
  type ListaResumen,
  type ObraSocial,
  type Plan,
} from '../api/obrasSociales'
import { MensajeError } from '../cobros/comunes'
import { textoDia } from '../comun/fechas'
import { useAhora } from '../comun/useAhora'
import { useDatos } from '../comun/useDatos'
import { useEnvio } from '../comun/useEnvio'

const fecha = (dia: string) => new Date(dia + 'T00:00').toLocaleDateString('es-AR')

/** "12.345,67": como lo escriben en el consultorio (y como lo lee leerImporte). */
const textoImporte = (n: number | undefined) =>
  n === undefined ? '' : n.toLocaleString('es-AR', { minimumFractionDigits: 2, maximumFractionDigits: 2 })

const numeroOpcional = (texto: string) => (texto.trim() === '' ? null : Number(texto))

/**
 * Obras sociales con sus planes y sus listas de aranceles. Cada lista rige desde una fecha hasta que
 * empieza la siguiente; las viejas se guardan porque cada mes se liquida con los valores de ese mes.
 */
export function PantallaObrasSociales() {
  const [estado, recargar] = useDatos(obtenerObrasSociales, [])
  const [parametros, setParametros] = useSearchParams()
  const idElegida = Number(parametros.get('obra')) || null
  const elegir = (id: number) => setParametros({ obra: String(id) }, { replace: true })

  if (estado.tipo === 'cargando') return <p className="suave seccion">Cargando…</p>
  if (estado.tipo === 'error')
    return (
      <p className="error seccion" role="alert">
        {estado.mensaje}
      </p>
    )

  const obras = estado.datos
  const elegida = obras.find((o) => o.id === idElegida) ?? null

  return (
    <section className="seccion seccion--ancha">
      <div className="barra">
        <h2>Obras sociales y aranceles</h2>
      </div>
      <nav className="elegido" aria-label="Obras sociales">
        {obras.map((o) => (
          <button
            key={o.id}
            type="button"
            className={o.id === idElegida ? 'boton--principal' : undefined}
            aria-pressed={o.id === idElegida}
            onClick={() => elegir(o.id)}
          >
            {o.nombre}
            {o.activa ? '' : ' (de baja)'}
          </button>
        ))}
      </nav>
      {elegida ? (
        <DetalleObra key={elegida.id} obra={elegida} alCambiar={recargar} />
      ) : (
        <p className="suave">Elegí una obra social para ver sus planes y sus listas de valores.</p>
      )}
      <details>
        <summary>Agregar otra obra social</summary>
        <NuevaObraSocial
          alCrear={(id) => {
            recargar()
            elegir(id)
          }}
        />
      </details>
    </section>
  )
}

function NuevaObraSocial({ alCrear }: { alCrear: (id: number) => void }) {
  const [nombre, setNombre] = useState('')
  const { enviando, error, ejecutar } = useEnvio()

  async function crear(e: FormEvent) {
    e.preventDefault()
    let id = 0
    if (await ejecutar(async () => ({ id } = await crearObraSocial(nombre)))) {
      setNombre('')
      alCrear(id)
    }
  }

  return (
    <form className="formulario formulario--linea" onSubmit={crear}>
      <label className="crece">
        Nombre
        <input value={nombre} onChange={(e) => setNombre(e.target.value)} maxLength={100} placeholder="Nombre" />
      </label>
      <button type="submit" disabled={enviando || !nombre.trim()}>
        Agregar
      </button>
      <MensajeError error={error} />
    </form>
  )
}

function DetalleObra({ obra, alCambiar }: { obra: ObraSocial; alCambiar: () => void }) {
  const { enviando, error, ejecutar } = useEnvio()
  const [nombre, setNombre] = useState<string | null>(null)

  async function guardar(nuevoNombre: string, activa: boolean) {
    if (await ejecutar(() => actualizarObraSocial(obra.id, nuevoNombre, activa))) {
      setNombre(null)
      alCambiar()
    }
  }

  return (
    <>
      <section className="bloque" aria-label={obra.nombre}>
        <div className="barra">
          <h3>{obra.nombre}</h3>
          {!obra.activa && <span className="etiqueta etiqueta--aviso">Dada de baja</span>}
          <button type="button" className="boton--chico" onClick={() => setNombre(obra.nombre)}>
            Cambiar nombre
          </button>
          <button type="button" className="boton--chico" disabled={enviando} onClick={() => guardar(obra.nombre, !obra.activa)}>
            {obra.activa ? 'Dar de baja' : 'Volver a activar'}
          </button>
        </div>
        {!obra.activa && <p className="suave pequeno">Los pacientes que ya la tienen la conservan; no se puede elegir para pacientes nuevos.</p>}
        {nombre !== null && (
          <form
            className="formulario formulario--linea"
            onSubmit={(e) => {
              e.preventDefault()
              void guardar(nombre, obra.activa)
            }}
          >
            <label className="crece">
              Nombre
              <input value={nombre} onChange={(e) => setNombre(e.target.value)} maxLength={100} autoFocus />
            </label>
            <button type="submit" disabled={enviando}>
              Guardar
            </button>
            <button type="button" onClick={() => setNombre(null)}>
              Cancelar
            </button>
          </form>
        )}
        <MensajeError error={error} />
        <Planes obra={obra} alCambiar={alCambiar} />
      </section>
      <Listas obra={obra} />
    </>
  )
}

function Planes({ obra, alCambiar }: { obra: ObraSocial; alCambiar: () => void }) {
  const [editando, setEditando] = useState<number | null>(null)

  return (
    <div className="bloque">
      <h4>Planes</h4>
      {obra.planes.length === 0 ? (
        <p className="suave">Todavía no tiene planes cargados.</p>
      ) : (
        <ul className="movimientos">
          {obra.planes.map((p) =>
            editando === p.id ? (
              <li key={p.id} className="movimiento">
                <FormularioPlan
                  inicial={p}
                  guardar={(datos) => actualizarPlan(obra.id, p.id, { ...datos, activo: p.activo })}
                  alTerminar={() => {
                    setEditando(null)
                    alCambiar()
                  }}
                  alCancelar={() => setEditando(null)}
                />
              </li>
            ) : (
              <ItemPlan key={p.id} idObra={obra.id} plan={p} alEditar={() => setEditando(p.id)} alCambiar={alCambiar} />
            ),
          )}
        </ul>
      )}
      <details>
        <summary>Agregar plan</summary>
        <FormularioPlan guardar={(datos) => agregarPlan(obra.id, datos)} alTerminar={alCambiar} />
      </details>
    </div>
  )
}

function ItemPlan({ idObra, plan, alEditar, alCambiar }: { idObra: number; plan: Plan; alEditar: () => void; alCambiar: () => void }) {
  const { enviando, error, ejecutar } = useEnvio()
  const edades = textoEdades(plan)

  async function cambiarEstado() {
    if (await ejecutar(() => actualizarPlan(idObra, plan.id, { ...plan, activo: !plan.activo }))) alCambiar()
  }

  return (
    <li className={plan.activo ? 'movimiento' : 'movimiento movimiento--anulado'}>
      <div className="movimiento__linea">
        <span className="movimiento__concepto">
          <strong>{plan.nombre}</strong>
          {edades && <span className="suave"> · cubre ortodoncia {edades}</span>}
          {!plan.activo && <span className="suave"> · dado de baja</span>}
        </span>
        <span>
          <button type="button" className="boton--chico" onClick={alEditar}>
            Editar
          </button>{' '}
          <button type="button" className="boton--chico" disabled={enviando} onClick={cambiarEstado}>
            {plan.activo ? 'Dar de baja' : 'Volver a activar'}
          </button>
        </span>
      </div>
      <MensajeError error={error} />
    </li>
  )
}

type DatosPlan = { nombre: string; edadMinima: number | null; edadMaxima: number | null }

function FormularioPlan({
  inicial,
  guardar,
  alTerminar,
  alCancelar,
}: {
  inicial?: DatosPlan
  guardar: (datos: DatosPlan) => Promise<unknown>
  alTerminar: () => void
  alCancelar?: () => void
}) {
  const [nombre, setNombre] = useState(inicial?.nombre ?? '')
  const [minima, setMinima] = useState(inicial?.edadMinima?.toString() ?? '')
  const [maxima, setMaxima] = useState(inicial?.edadMaxima?.toString() ?? '')
  const { enviando, error, ejecutar } = useEnvio()

  async function enviar(e: FormEvent) {
    e.preventDefault()
    if (await ejecutar(() => guardar({ nombre, edadMinima: numeroOpcional(minima), edadMaxima: numeroOpcional(maxima) }))) {
      if (!inicial) {
        setNombre('')
        setMinima('')
        setMaxima('')
      }
      alTerminar()
    }
  }

  return (
    <form className="formulario formulario--linea" onSubmit={enviar}>
      <label className="crece">
        Nombre del plan
        <input value={nombre} onChange={(e) => setNombre(e.target.value)} maxLength={100} />
      </label>
      <label>
        Edad mínima
        <input type="number" min={0} max={120} value={minima} onChange={(e) => setMinima(e.target.value)} size={4} />
      </label>
      <label>
        Edad máxima
        <input type="number" min={0} max={120} value={maxima} onChange={(e) => setMaxima(e.target.value)} size={4} />
      </label>
      <button type="submit" disabled={enviando || !nombre.trim()}>
        {inicial ? 'Guardar' : 'Agregar plan'}
      </button>
      {alCancelar && (
        <button type="button" onClick={alCancelar}>
          Cancelar
        </button>
      )}
      <MensajeError error={error} />
    </form>
  )
}

function Listas({ obra }: { obra: ObraSocial }) {
  const [estado, recargar] = useDatos(() => obtenerListas(obra.id), [obra.id])
  const [abierta, setAbierta] = useState<number | null>(null)
  const ahora = useAhora()
  const { error, ejecutar } = useEnvio()

  async function borrar(l: ListaResumen) {
    if (!window.confirm(`¿Borrar la lista "${l.nombre}" con sus ${l.cantidadValores} valores? No se puede deshacer.`)) return
    if (await ejecutar(() => borrarLista(obra.id, l.id))) {
      if (abierta === l.id) setAbierta(null)
      recargar()
    }
  }

  const listas = estado.tipo === 'listo' ? estado.datos : []
  const vigente = listaVigente(listas, textoDia(ahora))

  return (
    <section className="bloque" aria-label="Listas de valores">
      <h3>Listas de valores</h3>
      {estado.tipo === 'cargando' && <p className="suave">Cargando…</p>}
      {estado.tipo === 'error' && (
        <p className="error" role="alert">
          {estado.mensaje}
        </p>
      )}
      {estado.tipo === 'listo' &&
        (listas.length === 0 ? (
          <p className="suave">Todavía no hay listas. Importá la planilla que manda la obra social o armá una a mano.</p>
        ) : (
          <div className="tabla-contenedor">
            <table className="tabla">
              <thead>
                <tr>
                  <th>Lista</th>
                  <th>Rige desde</th>
                  <th>Cargada por</th>
                  <th className="numero">Valores</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {listas.map((l) => (
                  <tr key={l.id}>
                    <td>
                      {l.nombre} {l.id === vigente?.id && <span className="etiqueta etiqueta--ok">Vigente</span>}
                    </td>
                    <td>{fecha(l.vigenteDesde)}</td>
                    <td>{l.cargadaPor}</td>
                    <td className="numero">{l.cantidadValores}</td>
                    <td className="sin-cortar">
                      <button type="button" className="boton--chico" onClick={() => setAbierta(abierta === l.id ? null : l.id)}>
                        {abierta === l.id ? 'Cerrar' : 'Ver y corregir'}
                      </button>{' '}
                      <button type="button" className="boton--chico" onClick={() => borrar(l)}>
                        Borrar
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ))}
      <MensajeError error={error} />
      {abierta !== null && <TablaValores key={abierta} obra={obra} idLista={abierta} alCambiar={recargar} />}
      <details>
        <summary>Importar planilla de Excel</summary>
        <ImportarPlanilla
          obra={obra}
          alImportar={(id) => {
            recargar()
            setAbierta(id)
          }}
        />
      </details>
      <details>
        <summary>Armar una lista a mano</summary>
        <NuevaLista
          obra={obra}
          listas={listas}
          alCrear={(id) => {
            recargar()
            setAbierta(id)
          }}
        />
      </details>
    </section>
  )
}

function ImportarPlanilla({ obra, alImportar }: { obra: ObraSocial; alImportar: (idLista: number) => void }) {
  const [archivo, setArchivo] = useState<File | null>(null)
  const [nombre, setNombre] = useState('')
  const [desde, setDesde] = useState('')
  const [resultado, setResultado] = useState<string | null>(null)
  const { enviando, error, ejecutar } = useEnvio()

  async function importar(e: FormEvent) {
    e.preventDefault()
    if (!archivo) return
    setResultado(null)
    let idLista = 0
    const ok = await ejecutar(async () => {
      const r = await importarPlanilla(obra.id, archivo, nombre, desde)
      idLista = r.idLista
      setResultado(
        `Listo: ${r.valores} valores de ${r.prestaciones} prácticas (${r.prestacionesNuevas} nuevas) para los planes ${r.planes.join(', ')}.`,
      )
    })
    if (ok) alImportar(idLista)
  }

  return (
    <form className="formulario formulario--linea" onSubmit={importar}>
      <p className="suave pequeno crece">
        La planilla tiene que tener una fila de títulos “Cod. | Detalle | planes…” (como la de Galeno). Los planes de la planilla tienen
        que estar cargados arriba con el mismo nombre.
      </p>
      <label className="crece">
        Archivo (.xlsx)
        <input
          type="file"
          accept=".xlsx,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
          onChange={(e) => setArchivo(e.target.files?.[0] ?? null)}
        />
      </label>
      <label>
        Nombre de la lista
        <input value={nombre} onChange={(e) => setNombre(e.target.value)} maxLength={100} placeholder="Ej.: Lista 1600" />
      </label>
      <label>
        Rige desde
        <input type="date" value={desde} onChange={(e) => setDesde(e.target.value)} />
      </label>
      <button type="submit" disabled={enviando || !archivo || !nombre.trim() || !desde}>
        {enviando ? 'Importando…' : 'Importar'}
      </button>
      <MensajeError error={error} />
      {resultado && <p className="ok">{resultado}</p>}
    </form>
  )
}

function NuevaLista({ obra, listas, alCrear }: { obra: ObraSocial; listas: ListaResumen[]; alCrear: (idLista: number) => void }) {
  const [nombre, setNombre] = useState('')
  const [desde, setDesde] = useState('')
  // Por defecto se copia la más nueva: lo habitual es actualizar los valores del mes anterior.
  const [copiarDe, setCopiarDe] = useState<string>(listas[0]?.id.toString() ?? '')
  const { enviando, error, ejecutar } = useEnvio()

  async function crear(e: FormEvent) {
    e.preventDefault()
    let id = 0
    if (await ejecutar(async () => ({ id } = await crearLista(obra.id, { nombre, vigenteDesde: desde, copiarDe: copiarDe ? Number(copiarDe) : null })))) {
      setNombre('')
      setDesde('')
      alCrear(id)
    }
  }

  return (
    <form className="formulario formulario--linea" onSubmit={crear}>
      <label>
        Nombre de la lista
        <input value={nombre} onChange={(e) => setNombre(e.target.value)} maxLength={100} placeholder="Ej.: Diciembre 2026" />
      </label>
      <label>
        Rige desde
        <input type="date" value={desde} onChange={(e) => setDesde(e.target.value)} />
      </label>
      <label>
        Empezar con los valores de
        <select value={copiarDe} onChange={(e) => setCopiarDe(e.target.value)}>
          <option value="">Ninguna (vacía)</option>
          {listas.map((l) => (
            <option key={l.id} value={l.id}>
              {l.nombre} ({fecha(l.vigenteDesde)})
            </option>
          ))}
        </select>
      </label>
      <button type="submit" disabled={enviando || !nombre.trim() || !desde}>
        Crear lista
      </button>
      <MensajeError error={error} />
    </form>
  )
}

/** La lista como planilla: una fila por práctica, una columna por plan. Cada valor se guarda al salir de la casilla. */
function TablaValores({ obra, idLista, alCambiar }: { obra: ObraSocial; idLista: number; alCambiar: () => void }) {
  const [estado, recargar] = useDatos(() => obtenerLista(obra.id, idLista), [obra.id, idLista])

  if (estado.tipo === 'cargando') return <p className="suave">Cargando valores…</p>
  if (estado.tipo === 'error')
    return (
      <p className="error" role="alert">
        {estado.mensaje}
      </p>
    )

  const lista = estado.datos
  // Planes activos, y los dados de baja que tengan algún valor en esta lista.
  const planes = obra.planes.filter((p) => p.activo || lista.filas.some((f) => String(p.id) in f.importes))

  return (
    <div className="bloque">
      <h4>
        {lista.nombre} · rige desde {fecha(lista.vigenteDesde)}
      </h4>
      <p className="suave pequeno">Casilla vacía: ese plan no cubre la práctica. Los cambios se guardan solos al pasar a otra casilla.</p>
      {planes.length === 0 ? (
        <p className="suave">Primero cargá los planes de {obra.nombre}.</p>
      ) : (
        <div className="tabla-contenedor">
          <table className="tabla tabla-valores">
            <thead>
              <tr>
                <th>Código</th>
                <th>Práctica</th>
                {planes.map((p) => (
                  <th key={p.id} className="numero">
                    {p.nombre}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {lista.filas.map((f) => (
                <tr key={f.idPrestacion}>
                  <td className="sin-cortar">{f.codigo}</td>
                  <td>{f.descripcion}</td>
                  {planes.map((p) => (
                    <td key={p.id} className="numero">
                      <CasillaValor
                        etiqueta={`${f.codigo} ${p.nombre}`}
                        valor={f.importes[String(p.id)]}
                        guardar={(importe) => fijarImporte(obra.id, idLista, f.idPrestacion, p.id, importe)}
                        alGuardar={alCambiar}
                      />
                    </td>
                  ))}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <NuevaPractica lista={lista} idObra={obra.id} alCrear={recargar} />
    </div>
  )
}

function CasillaValor({
  etiqueta,
  valor,
  guardar,
  alGuardar,
}: {
  etiqueta: string
  valor: number | undefined
  guardar: (importe: number | null) => Promise<unknown>
  alGuardar: () => void
}) {
  const [texto, setTexto] = useState(textoImporte(valor))
  const [guardado, setGuardado] = useState(valor)
  const { enviando, error, ejecutar } = useEnvio()

  async function alSalir() {
    const nuevo = texto.trim() === '' ? undefined : leerImporte(texto)
    if (nuevo !== undefined && Number.isNaN(nuevo)) return
    if (nuevo === guardado) return setTexto(textoImporte(guardado))
    if (await ejecutar(() => guardar(nuevo ?? null))) {
      setGuardado(nuevo)
      setTexto(textoImporte(nuevo))
      alGuardar()
    }
  }

  const invalido = texto.trim() !== '' && Number.isNaN(leerImporte(texto))
  return (
    <>
      <input
        className="importe-cargo"
        aria-label={etiqueta}
        inputMode="decimal"
        value={texto}
        disabled={enviando}
        aria-invalid={invalido || !!error}
        title={invalido ? 'Escribilo como 12.345,67' : (error ?? undefined)}
        onChange={(e) => setTexto(e.target.value)}
        onBlur={alSalir}
      />
      {error && <span className="error campo-error">{error}</span>}
    </>
  )
}

function NuevaPractica({ lista, idObra, alCrear }: { lista: ListaDetalle; idObra: number; alCrear: () => void }) {
  const [codigo, setCodigo] = useState('')
  const [descripcion, setDescripcion] = useState('')
  const { enviando, error, ejecutar } = useEnvio()

  async function crear(e: FormEvent) {
    e.preventDefault()
    if (await ejecutar(() => crearPractica(idObra, codigo, descripcion))) {
      setCodigo('')
      setDescripcion('')
      alCrear()
    }
  }

  return (
    <details>
      <summary>Agregar una práctica que no está en la lista</summary>
      <form className="formulario formulario--linea" onSubmit={crear} aria-label={`Agregar práctica a ${lista.nombre}`}>
        <label>
          Código
          <input value={codigo} onChange={(e) => setCodigo(e.target.value)} maxLength={20} placeholder="06.01" size={10} />
        </label>
        <label className="crece">
          Práctica
          <input value={descripcion} onChange={(e) => setDescripcion(e.target.value)} maxLength={200} />
        </label>
        <button type="submit" disabled={enviando || !codigo.trim() || !descripcion.trim()}>
          Agregar
        </button>
        <MensajeError error={error} />
      </form>
    </details>
  )
}
