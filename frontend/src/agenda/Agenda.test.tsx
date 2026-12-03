import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { MemoryRouter } from 'react-router'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { AplicacionConSesion } from '../App'
import type { Turno } from '../api/agenda'
import { json, problema, simularApi } from '../pruebas/apiSimulada'
import { huecosLibres } from './huecos'

const ana = { id: 1, nombre: 'Ana', rol: 'Recepcionista' as const }
const semana = 'GET /api/agenda?desde=2030-01-07&hasta=2030-01-13'

const turno = (cambios: Partial<Turno> = {}): Turno => ({
  id: 5,
  idPaciente: 7,
  paciente: 'Gómez, Lucía',
  telefono: null,
  idOdontologa: 2,
  inicio: '2030-01-08T09:00:00',
  fin: '2030-01-08T10:00:00',
  estadoTurno: 'Reservado',
  estadoAsistencia: 'Pendiente',
  horaLlegada: null,
  atencionConfirmada: false,
  esSobreturno: false,
  tieneConflictoHorario: false,
  observaciones: 'Cementado',
  motivoCancelacion: null,
  cantidadAlertas: 1,
  deudaVencida: false,
  idConsulta: null,
  ...cambios,
})

const horario = { id: 1, idOdontologa: 2, inicio: '2030-01-08T08:00:00', fin: '2030-01-08T11:00:00', estado: 'Disponible' as const }
const agenda = (turnos: Turno[]) => ({ desde: '2030-01-07', hasta: '2030-01-13', disponibilidades: [horario], turnos })

function renderizarEn(ruta: string) {
  render(
    <MemoryRouter initialEntries={[ruta]}>
      <AplicacionConSesion usuario={ana} alSalir={() => {}} />
    </MemoryRouter>,
  )
}

describe('Agenda', () => {
  beforeEach(() => {
    // Solo se congela la fecha (los timers siguen reales para user-event): lunes 7/1/2030, 8:00.
    vi.useFakeTimers({ toFake: ['Date'] })
    vi.setSystemTime(new Date(2030, 0, 7, 8, 0))
  })
  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
    vi.restoreAllMocks()
  })

  it('calcula los horarios libres sin bloqueos, turnos ni horas pasadas', () => {
    const bloqueo = { ...horario, id: 2, inicio: '2030-01-08T10:30:00', fin: '2030-01-08T11:00:00', estado: 'Bloqueada' as const }
    const sobreturno = turno({ id: 6, inicio: '2030-01-08T08:00:00', fin: '2030-01-08T08:30:00', esSobreturno: true })
    const libres = huecosLibres([horario, bloqueo], [turno(), sobreturno], new Date(2030, 0, 8, 8, 10))
    // 8:00 ya pasó, 9:00-10:00 está ocupado, 10:30 bloqueado; el sobreturno no ocupa lugar.
    expect(libres.map((h) => h.inicio.getHours() * 100 + h.inicio.getMinutes())).toEqual([830, 1000])
  })

  it('en el celular baja hasta hoy si no se ve al abrir la semana', async () => {
    vi.setSystemTime(new Date(2030, 0, 8, 8, 0)) // martes
    const desplazar = vi.fn()
    Element.prototype.scrollIntoView = desplazar
    // Días uno abajo del otro: todos empiezan más abajo de lo que se ve.
    vi.spyOn(Element.prototype, 'getBoundingClientRect').mockReturnValue({ top: 2000 } as DOMRect)
    simularApi({ [semana]: () => json(agenda([turno()])) })
    renderizarEn('/agenda')

    const hoy = await screen.findByRole('article', { name: /martes 8/ })
    // @ts-expect-error jsdom no lo implementa: se quita lo que puso la prueba antes de comprobar
    delete Element.prototype.scrollIntoView
    expect(desplazar).toHaveBeenCalledTimes(1)
    expect(desplazar.mock.contexts[0]).toBe(hoy)
  })

  it('muestra la semana con turnos, etiquetas y horarios libres', async () => {
    simularApi({ [semana]: () => json(agenda([turno(), turno({ id: 6, cantidadAlertas: 0, tieneConflictoHorario: true, inicio: '2030-01-08T10:00:00', fin: '2030-01-08T10:30:00', paciente: 'Paz, Juan' })])) })
    renderizarEn('/agenda?semana=2030-01-07')

    const dia = await screen.findByRole('article', { name: /martes 8/ })
    expect(within(dia).getByText('Atiende 08:00–11:00')).toBeInTheDocument()
    expect(within(dia).getByText('09:00–10:00')).toBeInTheDocument()
    expect(within(dia).getByText('Alertas médicas')).toBeInTheDocument()
    expect(within(dia).getByText('Fuera de horario')).toBeInTheDocument()
    expect(screen.getByRole('alert')).toHaveTextContent('Un turno quedó fuera del horario')
    expect(within(dia).getAllByRole('link', { name: /libre/ }).map((l) => l.textContent)).toEqual([
      '08:00 · libre',
      '08:30 · libre',
      '10:30 · libre',
    ])
  })

  it('un horario libre abre el formulario con la fecha y hora, y da el turno', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      [semana]: () => json(agenda([])),
      'GET /api/agenda/odontologas': () => json([{ id: 2, nombre: 'Dra. Ana' }]),
      'GET /api/pacientes?buscar=gomez': () =>
        json([{ id: 7, apellido: 'Gómez', nombre: 'Lucía', dni: '30123456', obraSocial: null, telefono: null, cantidadAlertas: 0, deuda: 0, deudaVencida: false }]),
      'POST /api/turnos': () => json({ id: 9 }, 201),
    })
    renderizarEn('/agenda?semana=2030-01-07')

    await usuario.click(await screen.findByRole('link', { name: '08:30 · libre' }))
    expect(await screen.findByLabelText('Fecha')).toHaveValue('2030-01-08')
    expect(screen.getByLabelText('Hora')).toHaveValue('08:30')

    await usuario.type(screen.getByLabelText('Buscar paciente'), 'gomez')
    await usuario.click(await screen.findByRole('button', { name: /Gómez, Lucía/ }))
    await usuario.selectOptions(screen.getByLabelText('Duración'), '60')
    await usuario.click(screen.getByRole('button', { name: 'Dar turno' }))

    await vi.waitFor(() =>
      expect(llamadas.find((l) => l.clave === 'POST /api/turnos')?.cuerpo).toEqual({
        idPaciente: 7, idOdontologa: 2, inicio: '2030-01-08T08:30:00', duracionMinutos: 60, esSobreturno: false, observaciones: null,
      }),
    )
    expect(await screen.findByRole('heading', { name: 'Agenda' })).toBeInTheDocument()
  })

  it('muestra el rechazo de la base junto al campo', async () => {
    const usuario = userEvent.setup()
    simularApi({
      'GET /api/agenda/odontologas': () => json([{ id: 2, nombre: 'Dra. Ana' }]),
      'GET /api/pacientes/7': () =>
        json({ id: 7, datos: { apellido: 'Gómez', nombre: 'Lucía' }, antecedentes: [], deuda: 0, deudaVencida: false }),
      'POST /api/turnos': () =>
        problema('Ya hay un turno en ese horario.', 409, { inicio: ['Ya hay un turno en ese horario.'] }),
    })
    renderizarEn('/agenda/nuevo?paciente=7&inicio=2030-01-08T09:00:00')

    await usuario.click(await screen.findByRole('button', { name: 'Dar turno' }))
    expect(await screen.findByText('Ya hay un turno en ese horario.', { selector: '.campo-error' })).toBeInTheDocument()
    expect(screen.getByLabelText(/Fecha/)).toHaveAttribute('aria-invalid', 'true')
  })

  it('cancelar pide el motivo', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      [semana]: () => json(agenda([turno()])),
      'POST /api/turnos/5/cancelar': () => new Response(null, { status: 204 }),
    })
    renderizarEn('/agenda?semana=2030-01-07')

    await usuario.click(await screen.findByRole('button', { name: 'Cancelar turno' }))
    const confirmar = screen.getByRole('button', { name: 'Confirmar cancelación de Gómez, Lucía' })
    expect(confirmar).toBeDisabled()
    await usuario.type(screen.getByLabelText('Motivo de la cancelación'), 'Avisó por WhatsApp')
    await usuario.click(confirmar)

    expect(llamadas.find((l) => l.clave === 'POST /api/turnos/5/cancelar')?.cuerpo).toEqual({ motivo: 'Avisó por WhatsApp' })
    await vi.waitFor(() => expect(llamadas.filter((l) => l.clave === semana)).toHaveLength(2))
  })

  it('el día del turno se registra la llegada y después la atención', async () => {
    vi.setSystemTime(new Date(2030, 0, 8, 8, 55))
    const usuario = userEvent.setup()
    let llego = false
    const llamadas = simularApi({
      [semana]: () => json(agenda([llego ? turno({ estadoAsistencia: 'Presente', horaLlegada: '2030-01-08T08:55:00' }) : turno()])),
      'PUT /api/turnos/5/asistencia': () => {
        llego = true
        return new Response(null, { status: 204 })
      },
    })
    renderizarEn('/agenda?semana=2030-01-07')

    expect(await screen.findByRole('button', { name: 'Llegó' })).toBeInTheDocument()
    expect(screen.queryByRole('button', { name: 'Faltó' })).not.toBeInTheDocument() // todavía no son las 9
    await usuario.click(screen.getByRole('button', { name: 'Llegó' }))

    expect(llamadas.find((l) => l.clave === 'PUT /api/turnos/5/asistencia')?.cuerpo).toEqual({ estado: 'Presente' })
    expect(await screen.findByText('Llegó 08:55')).toBeInTheDocument()
    expect(screen.getByRole('button', { name: 'Confirmar atención' })).toBeInTheDocument()
  })

  it('carga un horario semanal', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/agenda/odontologas': () => json([{ id: 2, nombre: 'Dra. Ana' }]),
      'GET /api/agenda?desde=2030-01-07&hasta=2030-02-17': () => json({ ...agenda([]), disponibilidades: [] }),
      'POST /api/agenda/disponibilidad': () => json({ ids: [1, 2, 3, 4] }, 201),
    })
    renderizarEn('/agenda/horarios')

    await usuario.type(await screen.findByLabelText('Fecha'), '2030-01-08')
    await usuario.selectOptions(screen.getByLabelText('Repetir'), '4')
    await usuario.click(screen.getByRole('button', { name: 'Guardar horario' }))

    expect(await screen.findByRole('status')).toHaveTextContent('Se guardaron 4 días.')
    expect(llamadas.find((l) => l.clave === 'POST /api/agenda/disponibilidad')?.cuerpo).toEqual({
      idOdontologa: 2, fecha: '2030-01-08', desde: '06:00', hasta: '14:00', estado: 'Disponible', semanas: 4,
    })
  })
})
