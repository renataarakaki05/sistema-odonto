import { useEffect, useState } from 'react'
import { salir, usuarioActual, type Usuario } from './api/autenticacion'
import { ErrorApi } from './api/cliente'
import { PantallaIngreso } from './autenticacion/PantallaIngreso'

const secciones = ['Agenda', 'Pacientes', 'Cobros y deudas'] as const
const nombresRol: Record<Usuario['rol'], string> = { Odontologa: 'Odontóloga', Recepcionista: 'Recepcionista' }

type Estado = { tipo: 'cargando' } | { tipo: 'sin-sesion' } | { tipo: 'con-sesion'; usuario: Usuario } | { tipo: 'error'; mensaje: string }

function App() {
  const [estado, setEstado] = useState<Estado>({ tipo: 'cargando' })

  useEffect(() => {
    let vigente = true
    usuarioActual()
      .then((usuario) => vigente && setEstado(usuario ? { tipo: 'con-sesion', usuario } : { tipo: 'sin-sesion' }))
      .catch((e: unknown) => vigente && setEstado({ tipo: 'error', mensaje: e instanceof ErrorApi ? e.message : 'Error inesperado.' }))
    return () => {
      vigente = false
    }
  }, [])

  async function cerrarSesion() {
    try {
      await salir()
    } finally {
      setEstado({ tipo: 'sin-sesion' })
    }
  }

  switch (estado.tipo) {
    case 'cargando':
      return <p className="centrado">Cargando…</p>
    case 'error':
      return (
        <p className="centrado error" role="alert">
          {estado.mensaje}
        </p>
      )
    case 'sin-sesion':
      return <PantallaIngreso alIngresar={(usuario) => setEstado({ tipo: 'con-sesion', usuario })} />
  }

  const { usuario } = estado
  return (
    <div className="app">
      <header className="encabezado">
        <h1>Consultorio odontológico</h1>
        <div className="sesion">
          <span>
            {usuario.nombre} · {nombresRol[usuario.rol]}
          </span>
          <button type="button" onClick={cerrarSesion}>
            Salir
          </button>
        </div>
      </header>
      <nav className="menu" aria-label="Secciones">
        {secciones.map((s) => (
          <button key={s} type="button" disabled>
            {s}
          </button>
        ))}
      </nav>
      <main className="contenido">
        <p>Las secciones se habilitan a medida que se construyen.</p>
      </main>
    </div>
  )
}

export default App
