import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router'
import { buscarPacientes, formatoPesos } from '../api/pacientes'
import { useDatos } from '../comun/useDatos'

export function ListaPacientes() {
  const [parametros, setParametros] = useSearchParams()
  const buscado = parametros.get('buscar') ?? ''
  const [texto, setTexto] = useState(buscado)

  // Espera a que se deje de escribir para no consultar en cada tecla. El texto queda en la URL,
  // así al volver de una ficha se mantiene la búsqueda.
  useEffect(() => {
    const espera = setTimeout(() => {
      if (texto.trim() !== buscado) setParametros(texto.trim() ? { buscar: texto.trim() } : {}, { replace: true })
    }, 300)
    return () => clearTimeout(espera)
  }, [texto, buscado, setParametros])

  const [estado] = useDatos(() => buscarPacientes(buscado), [buscado])

  return (
    <section className="seccion">
      <div className="barra">
        <h2>Pacientes</h2>
        <Link className="boton boton--principal" to="/pacientes/nuevo">
          Nuevo paciente
        </Link>
      </div>
      <input
        className="buscador"
        type="search"
        placeholder="Buscar por apellido, nombre o DNI"
        aria-label="Buscar paciente"
        value={texto}
        onChange={(e) => setTexto(e.target.value)}
        autoFocus
      />

      {estado.tipo === 'cargando' && <p className="suave">Buscando…</p>}
      {estado.tipo === 'error' && (
        <p className="error" role="alert">
          {estado.mensaje}
        </p>
      )}
      {estado.tipo === 'listo' && estado.datos.length === 0 && (
        <p className="suave">{buscado ? 'No hay pacientes que coincidan con la búsqueda.' : 'Todavía no hay pacientes cargados.'}</p>
      )}
      {estado.tipo === 'listo' && estado.datos.length > 0 && (
        <ul className="lista-pacientes">
          {estado.datos.map((p) => (
            <li key={p.id}>
              <Link to={`/pacientes/${p.id}`}>
                <span className="lista-pacientes__nombre">
                  {p.apellido}, {p.nombre}
                </span>
                <span className="suave">
                  DNI {p.dni} · {p.obraSocial ?? 'Particular'}
                  {p.telefono && ` · ${p.telefono}`}
                </span>
                <span className="etiquetas">
                  {p.cantidadAlertas > 0 && (
                    <span className="etiqueta etiqueta--alerta">
                      {p.cantidadAlertas === 1 ? '1 alerta' : `${p.cantidadAlertas} alertas`}
                    </span>
                  )}
                  {p.deuda > 0 && (
                    <span className={`etiqueta ${p.deudaVencida ? 'etiqueta--alerta' : 'etiqueta--aviso'}`}>
                      Debe {formatoPesos(p.deuda)}
                    </span>
                  )}
                </span>
              </Link>
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
