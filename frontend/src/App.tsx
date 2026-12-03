import { useEffect, useState } from 'react'
import { consultarSalud, type EstadoApi } from './api/salud'

const secciones = ['Agenda', 'Pacientes', 'Cobros y deudas'] as const

const textoEstado: Record<EstadoApi, string> = {
  verificando: 'Verificando conexión…',
  conectada: 'Conectado al servidor',
  'sin-conexion': 'Sin conexión con el servidor',
}

function App() {
  const [estado, setEstado] = useState<EstadoApi>('verificando')

  useEffect(() => {
    const control = new AbortController()
    consultarSalud(control.signal).then((resultado) => {
      if (!control.signal.aborted) setEstado(resultado)
    })
    return () => control.abort()
  }, [])

  return (
    <div className="app">
      <header className="encabezado">
        <h1>Consultorio odontológico</h1>
        <span className={`estado estado--${estado}`} role="status">
          {textoEstado[estado]}
        </span>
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
