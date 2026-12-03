import { useState, type FormEvent } from 'react'
import { ingresar, type Usuario } from '../api/autenticacion'
import { ErrorApi } from '../api/cliente'

/** Ingreso con email y contraseña. `aviso` explica por qué se volvió acá (por ejemplo, la sesión venció). */
export function PantallaIngreso({ aviso, alIngresar }: { aviso?: string; alIngresar: (usuario: Usuario) => void }) {
  const [email, setEmail] = useState('')
  const [clave, setClave] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [enviando, setEnviando] = useState(false)

  async function enviar(e: FormEvent) {
    e.preventDefault()
    setError(null)
    setEnviando(true)
    try {
      alIngresar(await ingresar(email, clave))
    } catch (err) {
      setError(err instanceof ErrorApi ? err.message : 'Ocurrió un error inesperado.')
      setClave('')
    } finally {
      setEnviando(false)
    }
  }

  return (
    <main className="ingreso">
      <h1>Consultorio odontológico</h1>
      {aviso && !error && (
        <p className="aviso aviso--info" role="status">
          {aviso}
        </p>
      )}
      <form className="formulario" onSubmit={enviar}>
        <label>
          Email
          <input type="email" autoComplete="username" required value={email} onChange={(e) => setEmail(e.target.value)} />
        </label>
        <label>
          Contraseña
          <input type="password" autoComplete="current-password" required value={clave} onChange={(e) => setClave(e.target.value)} />
        </label>
        <button type="submit" disabled={enviando}>
          Ingresar
        </button>
      </form>
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
    </main>
  )
}
