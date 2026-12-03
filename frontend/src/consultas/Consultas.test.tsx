import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { MemoryRouter } from 'react-router'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { AplicacionConSesion } from '../App'
import type { Turno } from '../api/agenda'
import type { Consulta } from '../api/consultas'
import { json, simularApi, type Ruta } from '../pruebas/apiSimulada'

const ana = { id: 1, nombre: 'Ana', rol: 'Recepcionista' as const }
const sinContenido = () => new Response(null, { status: 204 })

const paciente = {
  id: 7,
  datos: {
    nombre: 'Lucía', apellido: 'Gómez', dni: '30123456', fechaNacimiento: null, direccion: null, localidad: null, codigoPostal: null,
    email: null, telefono: null, telefonoLaboral: null, empresa: null, obraSocial: 'OSDE', numeroAfiliado: null, planCobertura: null,
  },
  antecedentes: [],
  deuda: 0,
  deudaVencida: false,
}
const cuentaVacia = { idPaciente: 7, paciente: 'Gómez, Lucía', deuda: 0, deudaVencida: 0, saldoAFavor: 0, cargos: [], pagos: [], contactos: [] }

const consulta = (c: Partial<Consulta> = {}): Consulta => ({
  id: 3, fecha: '2030-01-08T09:00:00', idTurno: 5, odontologa: 'Dra. Ana', motivo: 'Control mensual',
  trabajos: ['Cambio de arco superior', 'Ligaduras'], evolucion: 'Buena higiene.', proximoControl: '2030-02-05',
  notaProximoControl: 'Ajuste', registradaPor: 'Dra. Ana', fechaRegistro: '2030-01-08T09:40:00', editable: true,
  aclaraciones: [], estadoCobro: 'Pendiente', motivoSinCargo: null, cargos: [], conceptoSugerido: 'Cambio de arco superior, Ligaduras', ...c,
})

/** La ficha pide el paciente, su historia y su cuenta. */
function simularFicha(historia: () => Consulta[], rutas: Record<string, Ruta> = {}) {
  return simularApi({
    'GET /api/pacientes/7': () => json(paciente),
    'GET /api/pacientes/7/consultas': () => json(historia()),
    'GET /api/pacientes/7/cuenta': () => json(cuentaVacia),
    'GET /api/agenda/odontologas': () => json([{ id: 2, nombre: 'Dra. Ana' }]),
    ...rutas,
  })
}

function renderizarEn(ruta: string) {
  render(
    <MemoryRouter initialEntries={[ruta]}>
      <AplicacionConSesion usuario={ana} alSalir={() => {}} />
    </MemoryRouter>,
  )
}

describe('Consultas', () => {
  beforeEach(() => {
    vi.useFakeTimers({ toFake: ['Date'] })
    vi.setSystemTime(new Date(2030, 0, 8, 10, 0))
  })
  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
    vi.restoreAllMocks()
  })

  it('el turno del paciente que llegó lleva a anotar su consulta', async () => {
    const turno: Turno = {
      id: 5, idPaciente: 7, paciente: 'Gómez, Lucía', telefono: null, idOdontologa: 2, inicio: '2030-01-08T09:00:00',
      fin: '2030-01-08T09:30:00', estadoTurno: 'Reservado', estadoAsistencia: 'Presente', horaLlegada: '2030-01-08T08:55:00',
      atencionConfirmada: false, esSobreturno: false, tieneConflictoHorario: false, observaciones: null, motivoCancelacion: null,
      cantidadAlertas: 0, deudaVencida: false, idConsulta: null,
    }
    simularApi({ 'GET /api/agenda?desde=2030-01-07&hasta=2030-01-13': () => json({ desde: '2030-01-07', hasta: '2030-01-13', disponibilidades: [], turnos: [turno] }) })
    renderizarEn('/agenda?semana=2030-01-07')

    expect(await screen.findByRole('link', { name: 'Anotar consulta' })).toHaveAttribute('href', '/pacientes/7?consultaTurno=5')
  })

  it('anota la consulta del turno con los trabajos uno por renglón', async () => {
    const usuario = userEvent.setup()
    let guardada = false
    const llamadas = simularFicha(() => (guardada ? [consulta()] : []), {
      'POST /api/pacientes/7/consultas': () => {
        guardada = true
        return json({ id: 3 }, 201)
      },
    })
    renderizarEn('/pacientes/7?consultaTurno=5')

    const formulario = await screen.findByRole('form', { name: 'Consulta del turno' })
    expect(within(formulario).queryByLabelText('Atendió')).not.toBeInTheDocument() // la odontóloga sale del turno
    const guardar = within(formulario).getByRole('button', { name: 'Guardar consulta' })
    expect(guardar).toBeDisabled()

    await usuario.type(within(formulario).getByLabelText('Motivo de la consulta'), 'Control mensual')
    await usuario.type(within(formulario).getByLabelText(/Trabajos realizados/), 'Cambio de arco superior{Enter}{Enter}Ligaduras')
    await usuario.type(within(formulario).getByLabelText('Próximo control'), '2030-02-05')
    await usuario.click(guardar)

    await vi.waitFor(() =>
      expect(llamadas.find((l) => l.clave === 'POST /api/pacientes/7/consultas')?.cuerpo).toEqual({
        idTurno: 5, idOdontologa: null, motivo: 'Control mensual', trabajos: ['Cambio de arco superior', 'Ligaduras'],
        evolucion: null, proximoControl: '2030-02-05', notaProximoControl: null,
      }),
    )
    const historia = await screen.findByRole('region', { name: 'Historia clínica' })
    expect(await within(historia).findByText('Ligaduras')).toBeInTheDocument()
    expect(within(historia).getByText(/Próximo control:/, { selector: '.aviso' })).toHaveTextContent('5/2/2030 — Ajuste')
    expect(screen.queryByRole('form', { name: 'Consulta del turno' })).not.toBeInTheDocument()
  })

  it('una consulta de un día anterior no se corrige: se le agrega una aclaración', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularFicha(() => [consulta({ editable: false })], {
      'POST /api/pacientes/7/consultas/3/aclaraciones': sinContenido,
    })
    renderizarEn('/pacientes/7')

    const historia = await screen.findByRole('region', { name: 'Historia clínica' })
    await within(historia).findByText('Ligaduras')
    expect(within(historia).queryByRole('button', { name: 'Corregir' })).not.toBeInTheDocument()

    await usuario.click(within(historia).getByRole('button', { name: 'Agregar aclaración' }))
    await usuario.type(within(historia).getByLabelText('Aclaración'), 'El arco era 0.018')
    await usuario.click(within(historia).getByRole('button', { name: 'Guardar aclaración' }))

    expect(llamadas.find((l) => l.clave.endsWith('/aclaraciones'))?.cuerpo).toEqual({ texto: 'El arco era 0.018' })
  })

  it('recepción genera el cargo con el concepto sugerido y se recarga la cuenta', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularFicha(() => [consulta()], { 'POST /api/pacientes/7/consultas/3/cargo': () => json({ id: 9 }, 201) })
    renderizarEn('/pacientes/7')

    const historia = await screen.findByRole('region', { name: 'Historia clínica' })
    expect(await within(historia).findByText('Sin cobrar')).toBeInTheDocument()
    await usuario.click(within(historia).getByRole('button', { name: 'Generar cargo' }))
    expect(within(historia).getByLabelText('Concepto del cargo')).toHaveValue('Cambio de arco superior, Ligaduras')
    await usuario.type(within(historia).getByLabelText('Importe'), '15000')
    await usuario.click(within(historia).getByRole('button', { name: 'Guardar cargo' }))

    expect(llamadas.find((l) => l.clave.endsWith('/cargo'))?.cuerpo).toEqual({ descripcion: 'Cambio de arco superior, Ligaduras', importe: 15000 })
    await vi.waitFor(() => expect(llamadas.filter((l) => l.clave === 'GET /api/pacientes/7/cuenta')).toHaveLength(2))
  })

  it('en cobros, una consulta sin cobrar se marca como que no se cobra', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/consultas/sin-cobrar': () =>
        json([{ idConsulta: 3, idPaciente: 7, paciente: 'Gómez, Lucía', fecha: '2030-01-08T09:00:00', concepto: 'Control' }]),
      'GET /api/cobros/deudores': () => json([]),
      'GET /api/cobros/transferencias-sin-factura': () => json([]),
      'PUT /api/pacientes/7/consultas/3/sin-cargo': sinContenido,
    })
    renderizarEn('/cobros')

    await usuario.click(await screen.findByRole('button', { name: 'No se cobra a Gómez, Lucía' }))
    await usuario.type(screen.getByLabelText('Por qué no se cobra'), 'Cubre OSDE')
    await usuario.click(screen.getByRole('button', { name: 'Confirmar que no se cobra' }))

    expect(llamadas.find((l) => l.clave.endsWith('/sin-cargo'))?.cuerpo).toEqual({ motivo: 'Cubre OSDE' })
    await vi.waitFor(() => expect(llamadas.filter((l) => l.clave === 'GET /api/consultas/sin-cobrar')).toHaveLength(2))
    await vi.waitFor(() => expect(llamadas.filter((l) => l.clave === 'GET /api/cobros/deudores')).toHaveLength(2)) // cambia quién debe
  })
})
