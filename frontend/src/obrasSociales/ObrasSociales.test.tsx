import { render, screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { MemoryRouter } from 'react-router'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { AplicacionConSesion } from '../App'
import { listaVigente } from '../api/obrasSociales'
import { json, problema, simularApi } from '../pruebas/apiSimulada'

const ana = { id: 1, nombre: 'Ana', rol: 'Recepcionista' as const }
const sinContenido = () => new Response(null, { status: 204 })

// Valores inventados: los aranceles reales del consultorio no van al repositorio.
const galeno = {
  id: 3,
  nombre: 'Galeno',
  activa: true,
  planes: [
    { id: 30, nombre: 'Azul', edadMinima: null, edadMaxima: null, activo: true },
    { id: 31, nombre: 'Oro', edadMinima: null, edadMaxima: null, activo: true },
    { id: 32, nombre: 'Blanco', edadMinima: null, edadMaxima: null, activo: false },
  ],
}
const medife = {
  id: 4,
  nombre: 'Medifé',
  activa: true,
  planes: [{ id: 40, nombre: 'Plata 460', edadMinima: 8, edadMaxima: 18, activo: true }],
}

const listas = [
  { id: 2, nombre: 'Lista 2', vigenteDesde: '2099-01-01', cargadaPor: 'Ana', fechaCarga: '2030-01-01T10:00:00', cantidadValores: 3 },
  { id: 1, nombre: 'Lista 1', vigenteDesde: '2020-01-01', cargadaPor: 'Ana', fechaCarga: '2020-01-01T10:00:00', cantidadValores: 3 },
]

const lista1 = {
  id: 1,
  nombre: 'Lista 1',
  vigenteDesde: '2020-01-01',
  filas: [
    { idPrestacion: 100, codigo: '06.01', descripcion: 'Consulta', importes: { '30': 1000.5, '31': 1200 } },
    { idPrestacion: 101, codigo: '06.03.01', descripcion: 'Cuota 1', importes: { '30': 2000 } },
  ],
}

function renderizarEn(ruta: string) {
  render(
    <MemoryRouter initialEntries={[ruta]}>
      <AplicacionConSesion usuario={ana} alSalir={() => {}} />
    </MemoryRouter>,
  )
}

describe('Obras sociales', () => {
  afterEach(() => {
    vi.unstubAllGlobals()
    vi.restoreAllMocks()
  })

  it('muestra los planes con sus edades y marca la lista vigente', async () => {
    simularApi({
      'GET /api/obras-sociales': () => json([galeno, medife]),
      'GET /api/obras-sociales/4/listas': () => json([]),
    })
    renderizarEn('/obras-sociales?obra=4')

    expect(await screen.findByText('Plata 460')).toBeInTheDocument()
    expect(screen.getByText(/cubre ortodoncia de 8 a 18 años/)).toBeInTheDocument()
    expect(await screen.findByText(/Todavía no hay listas/)).toBeInTheDocument()
  })

  it('la lista vigente es la última que ya empezó', () => {
    expect(listaVigente(listas, '2030-06-01')?.id).toBe(1)
    expect(listaVigente(listas, '2099-01-01')?.id).toBe(2)
    expect(listaVigente(listas, '2019-12-31')).toBeNull()
  })

  it('corrige un valor de la lista y vaciar la casilla lo saca', async () => {
    const usuario = userEvent.setup()
    const llamadas = simularApi({
      'GET /api/obras-sociales': () => json([galeno]),
      'GET /api/obras-sociales/3/listas': () => json(listas),
      'GET /api/obras-sociales/3/listas/1': () => json(lista1),
      'PUT /api/obras-sociales/3/listas/1/importe': sinContenido,
    })
    renderizarEn('/obras-sociales?obra=3')

    const filaVigente = (await screen.findByText('Lista 1')).closest('tr')!
    expect(within(filaVigente).getByText('Vigente')).toBeInTheDocument()
    await usuario.click(within(filaVigente).getByRole('button', { name: 'Ver y corregir' }))

    // El plan dado de baja (Blanco) no tiene valores en esta lista: no aparece como columna.
    expect(await screen.findByRole('columnheader', { name: 'Azul' })).toBeInTheDocument()
    expect(screen.queryByRole('columnheader', { name: 'Blanco' })).not.toBeInTheDocument()

    const consultaAzul = screen.getByLabelText('06.01 Azul')
    expect(consultaAzul).toHaveValue('1.000,50')
    await usuario.clear(consultaAzul)
    await usuario.type(consultaAzul, '1.100,75')
    await usuario.tab()

    const cuotaOro = screen.getByLabelText('06.03.01 Oro')
    expect(cuotaOro).toHaveValue('')
    await usuario.clear(screen.getByLabelText('06.01 Oro'))
    await usuario.tab()

    const puts = llamadas.filter((l) => l.clave.startsWith('PUT')).map((l) => l.cuerpo)
    expect(puts).toEqual([
      { idPrestacion: 100, idPlan: 30, importe: 1100.75 },
      { idPrestacion: 100, idPlan: 31, importe: null },
    ])
    expect(consultaAzul).toHaveValue('1.100,75')
  })

  it('importa la planilla y muestra el resumen o el error', async () => {
    const usuario = userEvent.setup()
    let intento = 0
    const llamadas = simularApi({
      'GET /api/obras-sociales': () => json([galeno]),
      'GET /api/obras-sociales/3/listas': () => json([]),
      'GET /api/obras-sociales/3/listas/9': () => json({ ...lista1, id: 9 }),
      'POST /api/obras-sociales/3/listas/importar': () =>
        ++intento === 1
          ? problema('Hay datos inválidos.', 400, { archivo: ['La planilla tiene planes que Galeno no tiene cargados: Violeta.'] })
          : json({ idLista: 9, prestaciones: 2, prestacionesNuevas: 2, valores: 3, planes: ['Azul', 'Oro'] }),
    })
    renderizarEn('/obras-sociales?obra=3')

    await usuario.click(await screen.findByText('Importar planilla de Excel'))
    const archivo = new File(['x'], 'galeno.xlsx', { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' })
    await usuario.upload(screen.getByLabelText('Archivo (.xlsx)'), archivo)
    const formulario = screen.getByLabelText('Archivo (.xlsx)').closest('form')!
    await usuario.type(within(formulario).getByLabelText('Nombre de la lista'), 'Lista 1600')
    await usuario.type(within(formulario).getByLabelText('Rige desde'), '2026-12-01')
    await usuario.click(screen.getByRole('button', { name: 'Importar' }))

    expect(await screen.findByText(/no tiene cargados: Violeta/)).toBeInTheDocument()

    await usuario.click(screen.getByRole('button', { name: 'Importar' }))
    expect(await screen.findByText(/Listo: 3 valores de 2 prácticas/)).toBeInTheDocument()
    const envio = llamadas.find((l) => l.clave.endsWith('/importar'))!.cuerpo as Record<string, unknown>
    expect(envio).toMatchObject({ nombre: 'Lista 1600', vigenteDesde: '2026-12-01' })
    expect((envio.archivo as File).name).toBe('galeno.xlsx')
  })

  it('borrar una lista pide confirmación', async () => {
    const usuario = userEvent.setup()
    vi.spyOn(window, 'confirm').mockReturnValue(false)
    const llamadas = simularApi({
      'GET /api/obras-sociales': () => json([galeno]),
      'GET /api/obras-sociales/3/listas': () => json(listas),
    })
    renderizarEn('/obras-sociales?obra=3')

    const fila = (await screen.findByText('Lista 2')).closest('tr')!
    await usuario.click(within(fila).getByRole('button', { name: 'Borrar' }))
    expect(window.confirm).toHaveBeenCalledWith(expect.stringContaining('No se puede deshacer'))
    expect(llamadas.some((l) => l.clave.startsWith('DELETE'))).toBe(false)
  })
})
