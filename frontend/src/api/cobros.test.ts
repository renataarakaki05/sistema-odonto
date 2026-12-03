import { describe, expect, it } from 'vitest'
import { leerImporte } from './cobros'

describe('leerImporte', () => {
  it.each([
    ['25000', 25000],
    ['25.000', 25000],
    ['1.500.000', 1500000],
    ['1.500,50', 1500.5],
    ['1500,50', 1500.5],
    ['1500.5', 1500.5],
    ['$ 25.000', 25000],
    [' 300 ', 300],
  ])('"%s" es %d', (texto, esperado) => {
    expect(leerImporte(texto)).toBe(esperado)
  })

  it.each(['', 'abc', '25.00.0', '1,500.50', '12,345', '-100'])('"%s" no es un importe', (texto) => {
    expect(leerImporte(texto)).toBeNaN()
  })
})
