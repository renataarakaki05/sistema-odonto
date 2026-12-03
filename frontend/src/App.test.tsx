import { render, screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { afterEach, describe, expect, it, vi } from 'vitest'
import App from './App'

type Ruta = (cuerpo: unknown) => Response | Promise<Response>

const json = (cuerpo: unknown, status = 200) => new Response(JSON.stringify(cuerpo), { status })
const problema = (detail: string, status: number) => json({ detail }, status)
const ana = { id: 1, nombre: 'Ana', rol: 'Odontologa' }

/** Simula la API: cada clave es "MÉTODO /ruta". */
function simularApi(rutas: Record<string, Ruta>) {
  const llamadas: string[] = []
  vi.stubGlobal(
    'fetch',
    vi.fn(async (url: string, init?: RequestInit) => {
      const clave = `${init?.method ?? 'GET'} ${url}`
      llamadas.push(clave)
      const ruta = rutas[clave]
      if (!ruta) return new Response('', { status: 404 })
      return ruta(init?.body ? JSON.parse(init.body as string) : undefined)
    }),
  )
  return llamadas
}

describe('App', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('con sesión abierta muestra la usuaria y su rol', async () => {
    simularApi({ 'GET /api/auth/yo': () => json(ana) })
    render(<App />)
    expect(await screen.findByText('Ana · Odontóloga')).toBeInTheDocument()
  })

  it('sin sesión muestra el ingreso', async () => {
    simularApi({ 'GET /api/auth/yo': () => new Response('', { status: 401 }) })
    render(<App />)
    expect(await screen.findByLabelText('Contraseña')).toBeInTheDocument()
  })

  it('si el servidor no responde lo avisa', async () => {
    vi.stubGlobal('fetch', vi.fn(() => Promise.reject(new TypeError('Failed to fetch'))))
    render(<App />)
    expect(await screen.findByRole('alert')).toHaveTextContent('No se pudo conectar con el servidor.')
  })

  it('ingresa con email y contraseña', async () => {
    const usuario = userEvent.setup()
    let recibido: unknown
    simularApi({
      'GET /api/auth/yo': () => new Response('', { status: 401 }),
      'POST /api/auth/ingresar': (cuerpo) => {
        recibido = cuerpo
        return json(ana)
      },
    })
    render(<App />)

    await usuario.type(await screen.findByLabelText('Email'), 'ana@ejemplo.com')
    await usuario.type(screen.getByLabelText('Contraseña'), 'clave-larga-123')
    await usuario.click(screen.getByRole('button', { name: 'Ingresar' }))

    expect(await screen.findByText('Ana · Odontóloga')).toBeInTheDocument()
    expect(recibido).toEqual({ email: 'ana@ejemplo.com', contrasena: 'clave-larga-123' })
  })

  it('muestra el error de contraseña incorrecta y borra la contraseña', async () => {
    const usuario = userEvent.setup()
    simularApi({
      'GET /api/auth/yo': () => new Response('', { status: 401 }),
      'POST /api/auth/ingresar': () => problema('Email o contraseña incorrectos.', 401),
    })
    render(<App />)

    await usuario.type(await screen.findByLabelText('Email'), 'ana@ejemplo.com')
    await usuario.type(screen.getByLabelText('Contraseña'), 'mal')
    await usuario.click(screen.getByRole('button', { name: 'Ingresar' }))

    expect(await screen.findByRole('alert')).toHaveTextContent('Email o contraseña incorrectos.')
    expect(screen.getByLabelText('Contraseña')).toHaveValue('')
  })

  it('cuenta bloqueada muestra el aviso', async () => {
    const usuario = userEvent.setup()
    simularApi({
      'GET /api/auth/yo': () => new Response('', { status: 401 }),
      'POST /api/auth/ingresar': () => problema('Demasiados intentos fallidos. La cuenta queda bloqueada 15 minutos.', 423),
    })
    render(<App />)

    await usuario.type(await screen.findByLabelText('Email'), 'ana@ejemplo.com')
    await usuario.type(screen.getByLabelText('Contraseña'), 'clave-larga-123')
    await usuario.click(screen.getByRole('button', { name: 'Ingresar' }))

    expect(await screen.findByRole('alert')).toHaveTextContent('bloqueada 15 minutos')
  })

  it('si la sesión vence mientras trabaja, vuelve al ingreso con un aviso y después a la misma pantalla', async () => {
    const usuario = userEvent.setup()
    window.history.pushState({}, '', '/cobros')
    let vencida = true
    const vacio = (datos: unknown) => () => (vencida ? new Response('', { status: 401 }) : json(datos))
    simularApi({
      'GET /api/auth/yo': () => json(ana),
      'GET /api/consultas/sin-cobrar': vacio([]),
      'GET /api/cobros/deudores': vacio([]),
      'GET /api/cobros/transferencias-sin-factura': vacio([]),
      'POST /api/auth/ingresar': () => {
        vencida = false
        return json(ana)
      },
    })
    render(<App />)

    expect(await screen.findByRole('status')).toHaveTextContent('Tu sesión venció')
    await usuario.type(screen.getByLabelText('Email'), 'ana@ejemplo.com')
    await usuario.type(screen.getByLabelText('Contraseña'), 'clave-larga-123')
    await usuario.click(screen.getByRole('button', { name: 'Ingresar' }))

    expect(await screen.findByRole('heading', { name: 'Cobros y deudas' })).toBeInTheDocument()
    expect(await screen.findByText('Nadie debe nada.')).toBeInTheDocument()
    window.history.pushState({}, '', '/')
  })

  it('salir cierra la sesión y vuelve al ingreso', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/auth/yo': () => json(ana),
      'POST /api/auth/salir': () => new Response(null, { status: 204 }),
    })
    render(<App />)

    await usuario.click(await screen.findByRole('button', { name: 'Salir' }))

    expect(await screen.findByLabelText('Contraseña')).toBeInTheDocument()
    expect(llamadas).toContain('POST /api/auth/salir')
  })
})
