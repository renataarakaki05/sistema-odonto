import { QRCodeSVG } from 'qrcode.react'
import { useEffect, useState, type FormEvent, type ReactNode } from 'react'
import {
  enviarCodigo,
  ingresar,
  obtenerConfiguracionApp,
  type ConfiguracionApp,
  type Usuario,
} from '../api/autenticacion'
import { ErrorApi } from '../api/cliente'

type Paso = 'contrasena' | 'configurar-app' | 'codigo'

const mensajeDe = (e: unknown) => (e instanceof ErrorApi ? e.message : 'Ocurrió un error inesperado.')

/** Ingreso en dos pasos: contraseña y código de la app de autenticación (que se configura la primera vez). */
export function PantallaIngreso({ aviso, alIngresar }: { aviso?: string; alIngresar: (usuario: Usuario) => void }) {
  const [paso, setPaso] = useState<Paso>('contrasena')
  const [error, setError] = useState<string | null>(null)
  const [enviando, setEnviando] = useState(false)

  async function ejecutar(accion: () => Promise<void>) {
    setError(null)
    setEnviando(true)
    try {
      await accion()
    } catch (e) {
      const vencido = e instanceof ErrorApi && e.estado === 401 && !e.conDetalle && paso !== 'contrasena'
      // Si el paso 2 venció (5 minutos) o la cuenta se bloqueó, hay que volver a poner la contraseña.
      if (vencido || (e instanceof ErrorApi && e.estado === 423)) setPaso('contrasena')
      setError(vencido ? 'Pasaron más de 5 minutos. Ingresá de nuevo.' : mensajeDe(e))
    } finally {
      setEnviando(false)
    }
  }

  return (
    <main className="ingreso">
      <h1>Consultorio odontológico</h1>
      {aviso && paso === 'contrasena' && !error && (
        <p className="aviso aviso--info" role="status">
          {aviso}
        </p>
      )}
      {paso === 'contrasena' && (
        <FormularioContrasena enviando={enviando} alEnviar={(email, clave) => ejecutar(async () => setPaso(await ingresar(email, clave)))} />
      )}
      {paso === 'configurar-app' && (
        <ConfigurarApp enviando={enviando} alEnviar={(codigo) => ejecutar(async () => alIngresar(await enviarCodigo(codigo)))} alError={setError} />
      )}
      {paso === 'codigo' && (
        <FormularioCodigo enviando={enviando} alEnviar={(codigo) => ejecutar(async () => alIngresar(await enviarCodigo(codigo)))}>
          <p>Ingresá el código de 6 dígitos que muestra tu app de autenticación.</p>
        </FormularioCodigo>
      )}
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
    </main>
  )
}

function FormularioContrasena({ enviando, alEnviar }: { enviando: boolean; alEnviar: (email: string, clave: string) => void }) {
  const [email, setEmail] = useState('')
  const [clave, setClave] = useState('')

  function enviar(e: FormEvent) {
    e.preventDefault()
    alEnviar(email, clave)
  }

  return (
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
  )
}

function FormularioCodigo({
  enviando,
  alEnviar,
  children,
}: {
  enviando: boolean
  alEnviar: (codigo: string) => void
  children: ReactNode
}) {
  const [codigo, setCodigo] = useState('')

  function enviar(e: FormEvent) {
    e.preventDefault()
    alEnviar(codigo)
    setCodigo('')
  }

  return (
    <form className="formulario" onSubmit={enviar}>
      {children}
      <label>
        Código
        <input
          inputMode="numeric"
          autoComplete="one-time-code"
          pattern="[0-9]{6}"
          maxLength={6}
          required
          value={codigo}
          onChange={(e) => setCodigo(e.target.value.replace(/\D/g, ''))}
        />
      </label>
      <button type="submit" disabled={enviando}>
        Verificar
      </button>
    </form>
  )
}

function ConfigurarApp({
  enviando,
  alEnviar,
  alError,
}: {
  enviando: boolean
  alEnviar: (codigo: string) => void
  alError: (mensaje: string) => void
}) {
  const [configuracion, setConfiguracion] = useState<ConfiguracionApp | null>(null)

  useEffect(() => {
    let vigente = true
    obtenerConfiguracionApp()
      .then((c) => vigente && setConfiguracion(c))
      .catch((e: unknown) => vigente && alError(mensajeDe(e)))
    return () => {
      vigente = false
    }
  }, [alError])

  if (!configuracion) return <p>Preparando la configuración…</p>

  return (
    <FormularioCodigo enviando={enviando} alEnviar={alEnviar}>
      <p>
        Por seguridad, además de la contraseña se pide un código del teléfono. Instalá una app de autenticación (Google
        Authenticator o Microsoft Authenticator), escaneá este código QR y escribí el número que aparece.
      </p>
      <div className="qr">
        <QRCodeSVG value={configuracion.uri} size={192} marginSize={2} title="Código QR para la app de autenticación" />
      </div>
      <p className="secreto">
        Si no podés escanearlo, cargá esta clave a mano: <code>{configuracion.secretoBase32}</code>
      </p>
    </FormularioCodigo>
  )
}
