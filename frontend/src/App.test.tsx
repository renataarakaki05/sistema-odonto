import { render, screen } from '@testing-library/react'
import { afterEach, describe, expect, it, vi } from 'vitest'
import App from './App'

function simularRespuesta(respuesta: Response | Error) {
  vi.stubGlobal(
    'fetch',
    vi.fn(() => (respuesta instanceof Error ? Promise.reject(respuesta) : Promise.resolve(respuesta))),
  )
}

describe('App', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('muestra conectado cuando la API responde ok', async () => {
    simularRespuesta(new Response(JSON.stringify({ estado: 'ok' }), { status: 200 }))
    render(<App />)
    expect(await screen.findByText('Conectado al servidor')).toBeInTheDocument()
  })

  it('muestra sin conexión cuando la API falla', async () => {
    simularRespuesta(new Response('', { status: 500 }))
    render(<App />)
    expect(await screen.findByText('Sin conexión con el servidor')).toBeInTheDocument()
  })

  it('muestra sin conexión cuando no hay red', async () => {
    simularRespuesta(new TypeError('Failed to fetch'))
    render(<App />)
    expect(await screen.findByText('Sin conexión con el servidor')).toBeInTheDocument()
  })
})
