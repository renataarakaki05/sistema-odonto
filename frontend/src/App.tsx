import { useEffect, useState } from 'react'
import { BrowserRouter, NavLink, Navigate, Route, Routes } from 'react-router'
import { salir, usuarioActual, type Usuario } from './api/autenticacion'
import { ErrorApi, escucharSesionVencida } from './api/cliente'
import { FormularioTurno } from './agenda/FormularioTurno'
import { Horarios } from './agenda/Horarios'
import { VistaAgenda } from './agenda/VistaAgenda'
import { PantallaIngreso } from './autenticacion/PantallaIngreso'
import { PantallaCobros } from './cobros/PantallaCobros'
import { PantallaObrasSociales } from './obrasSociales/PantallaObrasSociales'
import { FichaPaciente } from './pacientes/FichaPaciente'
import { FormularioPaciente } from './pacientes/FormularioPaciente'
import { ListaPacientes } from './pacientes/ListaPacientes'

const nombresRol: Record<Usuario['rol'], string> = { Odontologa: 'Odontóloga', Recepcionista: 'Recepcionista' }

type Estado =
  | { tipo: 'cargando' }
  | { tipo: 'sin-sesion'; aviso?: string }
  | { tipo: 'con-sesion'; usuario: Usuario }
  | { tipo: 'error'; mensaje: string }

function App() {
  const [estado, setEstado] = useState<Estado>({ tipo: 'cargando' })
  const conSesion = estado.tipo === 'con-sesion'

  // Si la sesión vence mientras se trabaja, se vuelve al ingreso. La dirección no cambia, así que
  // al ingresar de nuevo se sigue en la misma pantalla.
  useEffect(() => {
    if (!conSesion) return
    return escucharSesionVencida(() =>
      setEstado({ tipo: 'sin-sesion', aviso: 'Tu sesión venció. Ingresá de nuevo para seguir donde estabas.' }),
    )
  }, [conSesion])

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
      return <PantallaIngreso aviso={estado.aviso} alIngresar={(usuario) => setEstado({ tipo: 'con-sesion', usuario })} />
  }

  return (
    <BrowserRouter>
      <AplicacionConSesion usuario={estado.usuario} alSalir={cerrarSesion} />
    </BrowserRouter>
  )
}

/** Todo lo que se ve con la sesión abierta. Separado del router para poder probarlo con MemoryRouter. */
export function AplicacionConSesion({ usuario, alSalir }: { usuario: Usuario; alSalir: () => void }) {
  return (
    <div className="app">
      <header className="encabezado">
        <h1>Consultorio odontológico</h1>
        <div className="sesion">
          <span>
            {usuario.nombre} · {nombresRol[usuario.rol]}
          </span>
          <button type="button" onClick={alSalir}>
            Salir
          </button>
        </div>
      </header>
      <nav className="menu" aria-label="Secciones">
        <NavLink to="/agenda">Agenda</NavLink>
        <NavLink to="/pacientes">Pacientes</NavLink>
        <NavLink to="/cobros">Cobros y deudas</NavLink>
        <NavLink to="/obras-sociales">Obras sociales</NavLink>
      </nav>
      <main className="contenido">
        <Routes>
          <Route path="/" element={<Navigate to="/agenda" replace />} />
          <Route path="/agenda" element={<VistaAgenda />} />
          <Route path="/agenda/nuevo" element={<FormularioTurno />} />
          <Route path="/agenda/horarios" element={<Horarios />} />
          <Route path="/pacientes" element={<ListaPacientes />} />
          <Route path="/pacientes/nuevo" element={<FormularioPaciente />} />
          <Route path="/pacientes/:id" element={<FichaPaciente />} />
          <Route path="/pacientes/:id/editar" element={<FormularioPaciente />} />
          <Route path="/cobros" element={<PantallaCobros />} />
          <Route path="/obras-sociales" element={<PantallaObrasSociales />} />
          <Route path="*" element={<p className="seccion">Esta página no existe.</p>} />
        </Routes>
      </main>
    </div>
  )
}

export default App
