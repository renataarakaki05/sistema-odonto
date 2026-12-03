import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { MemoryRouter } from 'react-router'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { AplicacionConSesion } from '../App'
import { json, problema, simularApi as simularSinFicha, type Ruta } from '../pruebas/apiSimulada'

/** La ficha también pide la historia clínica y la cuenta; en estas pruebas van vacías. */
const simularApi = (rutas: Record<string, Ruta>) =>
  simularSinFicha({
    'GET /api/pacientes/7/consultas': () => json([]),
    'GET /api/pacientes/7/cuenta': () => json({ idPaciente: 7, paciente: 'Gómez, Lucía', deuda: 0, deudaVencida: 0, saldoAFavor: 0, cargos: [], pagos: [], contactos: [] }),
    ...rutas,
  })

const ana = { id: 1, nombre: 'Ana', rol: 'Recepcionista' as const }
const catalogos = { obrasSociales: ['OSDE', 'Swiss Medical', 'Galeno', 'Medifé'], tiposAntecedente: [] }

const lucia = {
  id: 7,
  apellido: 'Gómez',
  nombre: 'Lucía',
  dni: '30123456',
  obraSocial: 'OSDE',
  telefono: '11 5555-5555',
  cantidadAlertas: 1,
  deuda: 15000,
  deudaVencida: true,
}

const detalleLucia = {
  id: 7,
  datos: {
    nombre: 'Lucía', apellido: 'Gómez', dni: '30123456', fechaNacimiento: '1990-05-20', direccion: null, localidad: null,
    codigoPostal: null, email: null, telefono: '11 5555-5555', telefonoLaboral: null, empresa: null, obraSocial: 'OSDE',
    numeroAfiliado: '123', planCobertura: '210',
  },
  antecedentes: [
    { id: 3, tipo: 'Alergia', descripcion: 'Penicilina', esAlerta: true, fechaRegistro: '2030-01-07T10:00:00', registradoPor: 'Ana' },
    { id: 4, tipo: 'Medicacion', descripcion: 'Enalapril', esAlerta: false, fechaRegistro: '2030-01-07T10:05:00', registradoPor: 'Ana' },
  ],
  deuda: 15000,
  deudaVencida: true,
}

function renderizarEn(ruta: string) {
  render(
    <MemoryRouter initialEntries={[ruta]}>
      <AplicacionConSesion usuario={ana} alSalir={() => {}} />
    </MemoryRouter>,
  )
}

describe('Pacientes', () => {
  afterEach(() => {
    vi.unstubAllGlobals()
    vi.restoreAllMocks()
  })

  it('la lista muestra alertas y deuda, y busca al escribir', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/pacientes?buscar=': () => json([]),
      'GET /api/pacientes?buscar=gomez': () => json([lucia]),
    })
    renderizarEn('/pacientes')

    expect(await screen.findByText('Todavía no hay pacientes cargados.')).toBeInTheDocument()
    await usuario.type(screen.getByLabelText('Buscar paciente'), 'gomez')

    const item = await screen.findByRole('link', { name: /Gómez, Lucía/ })
    expect(within(item).getByText('1 alerta')).toBeInTheDocument()
    expect(within(item).getByText(/Debe/)).toBeInTheDocument()
    expect(llamadas.map((l) => l.clave)).toContain('GET /api/pacientes?buscar=gomez')
  })

  it('la ficha destaca las alertas y la deuda vencida', async () => {
    simularApi({ 'GET /api/pacientes/7': () => json(detalleLucia) })
    renderizarEn('/pacientes/7')

    expect(await screen.findByRole('heading', { name: 'Gómez, Lucía' })).toBeInTheDocument()
    expect(screen.getByRole('note', { name: 'Alertas' })).toHaveTextContent('Alergia: Penicilina')
    expect(screen.getByText(/deuda vencida/)).toBeInTheDocument()
    expect(screen.getByText('OSDE · plan 210 · afiliado 123')).toBeInTheDocument()
  })

  it('agrega un antecedente y recarga la ficha', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/pacientes/7': () => json(detalleLucia),
      'POST /api/pacientes/7/antecedentes': () => json({ id: 9 }, 201),
    })
    renderizarEn('/pacientes/7')

    await usuario.selectOptions(await screen.findByLabelText('Tipo'), 'Enfermedad')
    await usuario.type(screen.getByLabelText('Descripción'), 'Diabetes')
    await usuario.click(screen.getByRole('button', { name: 'Agregar' }))

    expect(llamadas.find((l) => l.clave.startsWith('POST'))?.cuerpo).toEqual({ tipo: 'Enfermedad', descripcion: 'Diabetes', esAlerta: true })
    await vi.waitFor(() => expect(llamadas.filter((l) => l.clave === 'GET /api/pacientes/7')).toHaveLength(2))
  })

  it('dar de baja un antecedente pide confirmación', async () => {
    const usuario = userEvent.setup()
    const confirmar = vi.spyOn(window, 'confirm').mockReturnValue(false)
    const llamadas = simularApi({ 'GET /api/pacientes/7': () => json(detalleLucia) })
    renderizarEn('/pacientes/7')

    await usuario.click(await screen.findByRole('button', { name: 'Dar de baja Penicilina' }))

    expect(confirmar).toHaveBeenCalled()
    expect(llamadas.some((l) => l.clave.startsWith('DELETE'))).toBe(false)
  })

  it('el alta muestra los errores de cada campo y luego abre la ficha', async () => {
    const usuario = userEvent.setup()
    let intento = 0
    const llamadas = simularApi({
      'GET /api/catalogos': () => json(catalogos),
      'POST /api/pacientes': () =>
        ++intento === 1
          ? problema('Ya hay un paciente con ese DNI.', 409, { dni: ['Ya hay un paciente con ese DNI.'] })
          : json({ id: 7 }, 201),
      'GET /api/pacientes/7': () => json(detalleLucia),
    })
    renderizarEn('/pacientes/nuevo')

    await usuario.type(await screen.findByLabelText('Apellido'), 'Gómez')
    await usuario.type(screen.getByLabelText('Nombre'), 'Lucía')
    await usuario.type(screen.getByLabelText('DNI'), '30123456')
    await usuario.selectOptions(screen.getByLabelText('Obra social'), 'OSDE')
    await usuario.type(screen.getByLabelText('Número de afiliado'), '123')
    await usuario.click(screen.getByRole('button', { name: 'Crear paciente' }))

    expect(await screen.findByText('Ya hay un paciente con ese DNI.', { selector: '.campo-error' })).toBeInTheDocument()
    expect(screen.getByLabelText(/DNI/)).toHaveAttribute('aria-invalid', 'true')

    await usuario.click(screen.getByRole('button', { name: 'Crear paciente' }))
    expect(await screen.findByRole('heading', { name: 'Gómez, Lucía' })).toBeInTheDocument()
    expect(llamadas.find((l) => l.clave === 'POST /api/pacientes')?.cuerpo).toMatchObject({
      apellido: 'Gómez', dni: '30123456', obraSocial: 'OSDE', numeroAfiliado: '123', email: null,
    })
  })

  it('pasar a particular oculta y vacía los datos de afiliado', async () => {
    const usuario = userEvent.setup()
    simularApi({ 'GET /api/catalogos': () => json(catalogos), 'GET /api/pacientes/7': () => json(detalleLucia) })
    renderizarEn('/pacientes/7/editar')

    expect(await screen.findByLabelText('Número de afiliado')).toHaveValue('123')
    await usuario.selectOptions(screen.getByLabelText('Obra social'), '')
    expect(screen.queryByLabelText('Número de afiliado')).not.toBeInTheDocument()
  })
})
