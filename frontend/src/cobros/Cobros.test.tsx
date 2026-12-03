import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { MemoryRouter } from 'react-router'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { AplicacionConSesion } from '../App'
import type { Cargo, Cuenta, Pago } from '../api/cobros'
import { json, problema, simularApi as simularSinHistoria, type Ruta } from '../pruebas/apiSimulada'

/** La ficha también pide la historia clínica; en estas pruebas no importa y va vacía. */
const simularApi = (rutas: Record<string, Ruta>) =>
  simularSinHistoria({ 'GET /api/pacientes/7/consultas': () => json([]), 'GET /api/consultas/sin-cobrar': () => json([]), ...rutas })

const ana = { id: 1, nombre: 'Ana', rol: 'Recepcionista' as const }
const sinContenido = () => new Response(null, { status: 204 })

const paciente = {
  id: 7,
  datos: {
    nombre: 'Lucía', apellido: 'Gómez', dni: '30123456', fechaNacimiento: null, direccion: null, localidad: null, codigoPostal: null,
    email: null, telefono: null, telefonoLaboral: null, empresa: null, obraSocial: null, numeroAfiliado: null, planCobertura: null,
  },
  antecedentes: [],
  deuda: 36000,
  deudaVencida: true,
}

const cargo = (c: Partial<Cargo> = {}): Cargo => ({
  id: 1, fecha: '2030-01-02T00:00:00', descripcion: 'Cementado', importe: 6000, pagado: 0, saldo: 6000, vencido: true,
  estado: 'Activo', motivoAnulacion: null, registradoPor: 'Ana', ...c,
})

const pago = (p: Partial<Pago> = {}): Pago => ({
  id: 4, fecha: '2030-01-07T10:00:00', importe: 5000, metodoPago: 'Transferencia', observaciones: null, sinAplicar: 0,
  estado: 'Activo', motivoAnulacion: null, numeroFactura: null, fechaFactura: null,
  aplicaciones: [{ id: 11, idCargo: 1, cargo: 'Cementado', importe: 5000 }], registradoPor: 'Ana', ...p,
})

const cuenta = (c: Partial<Cuenta> = {}): Cuenta => ({
  idPaciente: 7, paciente: 'Gómez, Lucía', deuda: 36000, deudaVencida: 6000, saldoAFavor: 0,
  cargos: [cargo(), cargo({ id: 2, fecha: '2030-01-07T09:00:00', descripcion: 'Control de enero', importe: 30000, saldo: 30000, vencido: false })],
  pagos: [], contactos: [], ...c,
})

function renderizarEn(ruta: string) {
  render(
    <MemoryRouter initialEntries={[ruta]}>
      <AplicacionConSesion usuario={ana} alSalir={() => {}} />
    </MemoryRouter>,
  )
}

describe('Cobros', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['Date'] })
    vi.setSystemTime(new Date(2030, 0, 8, 9, 0))
  })
  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
    vi.restoreAllMocks()
  })

  it('la ficha muestra la cuenta: cuánto debe, cuánto está vencido y cada cargo', async () => {
    simularApi({ 'GET /api/pacientes/7': () => json(paciente), 'GET /api/pacientes/7/cuenta': () => json(cuenta()) })
    renderizarEn('/pacientes/7')

    const bloque = await screen.findByRole('region', { name: 'Cuenta' })
    expect(await within(bloque).findByText('Cementado')).toBeInTheDocument()
    expect(within(bloque).getByText(/Vencido: debe \$\s6\.000/)).toBeInTheDocument()
    expect(within(bloque).getByText(/Pendiente: debe \$\s30\.000/)).toBeInTheDocument()
    expect(within(bloque).getByText('Sin pagos.')).toBeInTheDocument()
    expect(within(bloque).getByRole('heading', { name: 'Contactos por la deuda' })).toBeInTheDocument()
  })

  it('el pago se reparte solo entre las deudas más viejas', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/pacientes/7': () => json(paciente),
      'GET /api/pacientes/7/cuenta': () => json(cuenta()),
      'POST /api/pacientes/7/pagos': () => json({ id: 9 }, 201),
    })
    renderizarEn('/pacientes/7')

    await usuario.click(await screen.findByRole('button', { name: 'Registrar pago' }))
    await usuario.type(screen.getByLabelText('Importe recibido'), '7.000')
    expect(screen.getByLabelText('Importe para Cementado')).toHaveValue('6000') // primero lo más viejo, completo
    expect(screen.getByLabelText('Importe para Control de enero')).toHaveValue('1000') // y el resto al siguiente
    await usuario.click(screen.getByRole('button', { name: 'Guardar pago' }))

    await vi.waitFor(() =>
      expect(llamadas.find((l) => l.clave === 'POST /api/pacientes/7/pagos')?.cuerpo).toEqual({
        importe: 7000,
        metodoPago: 'Efectivo',
        observaciones: null,
        aplicaciones: [
          { idCargo: 1, importe: 6000 },
          { idCargo: 2, importe: 1000 },
        ],
      }),
    )
  })

  it('el reparto se puede cambiar a mano y el resto queda a favor', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/pacientes/7': () => json(paciente),
      'GET /api/pacientes/7/cuenta': () => json(cuenta()),
      'POST /api/pacientes/7/pagos': () => json({ id: 9 }, 201),
    })
    renderizarEn('/pacientes/7')

    await usuario.click(await screen.findByRole('button', { name: 'Registrar pago' }))
    await usuario.type(screen.getByLabelText('Importe recibido'), '10000')
    expect(screen.getByLabelText('Importe para Cementado')).toHaveValue('6000')
    expect(screen.getByLabelText('Importe para Control de enero')).toHaveValue('4000')

    await usuario.clear(screen.getByLabelText('Importe para Control de enero'))
    await usuario.type(screen.getByLabelText('Importe para Control de enero'), '3000')
    expect(screen.getByText(/Queda a favor: \$\s1\.000/)).toBeInTheDocument()
    await usuario.click(screen.getByRole('button', { name: 'Guardar pago' }))

    await vi.waitFor(() =>
      expect(llamadas.find((l) => l.clave === 'POST /api/pacientes/7/pagos')?.cuerpo).toEqual({
        importe: 10000,
        metodoPago: 'Efectivo',
        observaciones: null,
        aplicaciones: [
          { idCargo: 1, importe: 6000 },
          { idCargo: 2, importe: 3000 },
        ],
      }),
    )
    // Recarga la cuenta y la ficha (la deuda de arriba cambia).
    await vi.waitFor(() => expect(llamadas.filter((l) => l.clave === 'GET /api/pacientes/7/cuenta')).toHaveLength(2))
    expect(llamadas.filter((l) => l.clave === 'GET /api/pacientes/7')).toHaveLength(2)
  })

  it('no deja aplicar más de lo que se pagó ni más de lo que debe el cargo', async () => {
    const usuario = userEvent.setup()
    simularApi({ 'GET /api/pacientes/7': () => json(paciente), 'GET /api/pacientes/7/cuenta': () => json(cuenta()) })
    renderizarEn('/pacientes/7')

    await usuario.click(await screen.findByRole('button', { name: 'Registrar pago' }))
    await usuario.type(screen.getByLabelText('Importe recibido'), '5000')
    await usuario.clear(screen.getByLabelText('Importe para Cementado'))
    await usuario.type(screen.getByLabelText('Importe para Cementado'), '7000')

    expect(screen.getByRole('alert')).toHaveTextContent('no se le puede aplicar más')
    expect(screen.getByRole('button', { name: 'Guardar pago' })).toBeDisabled()

    await usuario.clear(screen.getByLabelText('Importe para Cementado'))
    await usuario.type(screen.getByLabelText('Importe para Cementado'), '5500')
    expect(screen.getByRole('alert')).toHaveTextContent('más de los')
  })

  it('muestra el rechazo de la base al cobrar', async () => {
    const usuario = userEvent.setup()
    simularApi({
      'GET /api/pacientes/7': () => json(paciente),
      'GET /api/pacientes/7/cuenta': () => json(cuenta()),
      'POST /api/pacientes/7/pagos': () =>
        problema('Hay un conflicto.', 409, { aplicaciones: ['Se aplica a un cargo más de lo que se debe. Puede que otra persona haya cobrado recién: actualizá la pantalla.'] }),
    })
    renderizarEn('/pacientes/7')

    await usuario.click(await screen.findByRole('button', { name: 'Registrar pago' }))
    await usuario.type(screen.getByLabelText('Importe recibido'), '1000')
    await usuario.click(screen.getByRole('button', { name: 'Guardar pago' }))

    expect(await screen.findByRole('alert')).toHaveTextContent('Puede que otra persona haya cobrado recién')
  })

  it('anular un pago pide el motivo; quitar una aplicación no', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/pacientes/7': () => json(paciente),
      'GET /api/pacientes/7/cuenta': () => json(cuenta({ pagos: [pago()] })),
      'POST /api/pacientes/7/pagos/4/anular': sinContenido,
      'DELETE /api/pacientes/7/pagos/4/aplicaciones/11': sinContenido,
    })
    renderizarEn('/pacientes/7')

    await usuario.click(await screen.findByRole('button', { name: /Anular pago de/ }))
    expect(screen.getByText(/esos cargos vuelven a deberse/)).toBeInTheDocument()
    const confirmar = screen.getByRole('button', { name: /Confirmar anulación del pago/ })
    expect(confirmar).toBeDisabled()
    await usuario.type(screen.getByLabelText('Motivo de la anulación'), 'Cargado dos veces')
    await usuario.click(confirmar)
    expect(llamadas.find((l) => l.clave === 'POST /api/pacientes/7/pagos/4/anular')?.cuerpo).toEqual({ motivo: 'Cargado dos veces' })

    await usuario.click(await screen.findByRole('button', { name: /Quitar .* de Cementado/ }))
    expect(llamadas.some((l) => l.clave === 'DELETE /api/pacientes/7/pagos/4/aplicaciones/11')).toBe(true)
  })

  it('anular un cargo pagado avisa que la plata queda a favor y cierra el formulario', async () => {
    const usuario = userEvent.setup()
    let anulado = false
    const llamadas = simularApi({
      'GET /api/pacientes/7': () => json(paciente),
      'GET /api/pacientes/7/cuenta': () =>
        json(cuenta({ cargos: [cargo(anulado ? { estado: 'Anulado', saldo: 0, pagado: 0, motivoAnulacion: 'Mal cargado' } : { pagado: 5000, saldo: 1000 })] })),
      'POST /api/pacientes/7/cargos/1/anular': () => {
        anulado = true
        return sinContenido()
      },
    })
    renderizarEn('/pacientes/7')

    await usuario.click(await screen.findByRole('button', { name: 'Anular cargo Cementado' }))
    expect(screen.getByText(/esa plata queda a favor/)).toBeInTheDocument()
    await usuario.type(screen.getByLabelText('Motivo de la anulación'), 'Mal cargado')
    await usuario.click(screen.getByRole('button', { name: 'Confirmar anulación de Cementado' }))

    expect(await screen.findByText('Motivo: Mal cargado')).toBeInTheDocument()
    expect(screen.queryByLabelText('Motivo de la anulación')).not.toBeInTheDocument()
    expect(llamadas.find((l) => l.clave === 'POST /api/pacientes/7/cargos/1/anular')?.cuerpo).toEqual({ motivo: 'Mal cargado' })
  })

  it('carga un cargo con fecha anterior', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/pacientes/7': () => json(paciente),
      'GET /api/pacientes/7/cuenta': () => json(cuenta()),
      'POST /api/pacientes/7/cargos': () => json({ id: 3 }, 201),
    })
    renderizarEn('/pacientes/7')

    await usuario.click(await screen.findByRole('button', { name: 'Agregar cargo' }))
    await usuario.type(screen.getByLabelText('Concepto'), 'Deuda de la ficha en papel')
    await usuario.type(screen.getByLabelText('Importe'), '1500,50')
    await usuario.type(screen.getByLabelText('Fecha'), '2029-12-20')
    await usuario.click(screen.getByRole('button', { name: 'Guardar cargo' }))

    await vi.waitFor(() =>
      expect(llamadas.find((l) => l.clave === 'POST /api/pacientes/7/cargos')?.cuerpo).toEqual({
        descripcion: 'Deuda de la ficha en papel', importe: 1500.5, fecha: '2029-12-20',
      }),
    )
  })

  it('la pantalla de cobros lista deudores y deja cargar la factura de una transferencia', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/cobros/deudores': () =>
        json([
          { idPaciente: 7, apellido: 'Gómez', nombre: 'Lucía', telefono: '11 5555-5555', email: null, deuda: 36000, deudaVencida: 6000, diasDeudaMasAntigua: 6, saldoAFavor: 0, ultimoContacto: null },
        ]),
      'GET /api/cobros/transferencias-sin-factura': () =>
        json([{ idPago: 4, idPaciente: 8, paciente: 'Paz, Juan', email: 'juan@ejemplo.com', fecha: '2030-01-07T10:00:00', importe: 5000 }]),
      'PUT /api/pacientes/8/pagos/4/factura': sinContenido,
    })
    renderizarEn('/cobros')

    const deudores = await screen.findByRole('region', { name: 'Deudores' })
    const fila = (await within(deudores).findByRole('link', { name: 'Gómez, Lucía' })).closest('tr')!
    expect(fila).toHaveTextContent('Nunca')
    expect(fila).toHaveClass('fila--alerta')

    await usuario.click(await screen.findByRole('button', { name: 'Cargar factura de Paz, Juan' }))
    expect(screen.getByLabelText('Fecha de la factura')).toHaveValue('2030-01-08')
    await usuario.type(screen.getByLabelText('Número de factura'), '0001-00000123')
    await usuario.click(screen.getByRole('button', { name: 'Guardar factura' }))

    expect(llamadas.find((l) => l.clave === 'PUT /api/pacientes/8/pagos/4/factura')?.cuerpo).toEqual({ numero: '0001-00000123', fecha: '2030-01-08' })
    await vi.waitFor(() => expect(llamadas.filter((l) => l.clave === 'GET /api/cobros/transferencias-sin-factura')).toHaveLength(2))
  })
})
