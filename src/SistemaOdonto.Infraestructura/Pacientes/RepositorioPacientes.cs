using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Aplicacion.Pacientes;
using SistemaOdonto.Dominio.Pacientes;
using SistemaOdonto.Infraestructura.Datos;

namespace SistemaOdonto.Infraestructura.Pacientes;

public sealed class RepositorioPacientes(ContextoOdonto contexto) : IRepositorioPacientes
{
    public async Task<IReadOnlyList<PacienteResumen>> BuscarAsync(IReadOnlyList<string> palabras, int maximo, CancellationToken ct)
    {
        // La base distingue acentos (Modern_Spanish_CI_AS); para buscar no: "lopez" encuentra a "López".
        const string sinAcentos = "Modern_Spanish_CI_AI";
        var consulta = contexto.Pacientes.AsNoTracking();
        foreach (var palabra in palabras)
            consulta = consulta.Where(p =>
                EF.Functions.Collate(p.Apellido, sinAcentos).Contains(palabra) ||
                EF.Functions.Collate(p.Nombre, sinAcentos).Contains(palabra) ||
                p.Dni.Contains(palabra));

        return await consulta
            .OrderBy(p => p.Apellido).ThenBy(p => p.Nombre)
            .Take(maximo)
            .Select(p => new PacienteResumen(
                p.IdPaciente, p.Apellido, p.Nombre, p.Dni,
                contexto.ObrasSociales.Where(o => o.IdObraSocial == p.IdObraSocial).Select(o => o.Nombre).FirstOrDefault(),
                p.Telefono,
                p.Antecedentes.Count(a => a.FechaBaja == null && a.EsAlerta),
                contexto.Deudas.Where(d => d.IdPaciente == p.IdPaciente).Select(d => d.DeudaTotal).FirstOrDefault(),
                contexto.AlertasDeuda.Any(a => a.IdPaciente == p.IdPaciente)))
            .ToListAsync(ct);
    }

    public Task<Paciente?> ObtenerAsync(int idPaciente, CancellationToken ct) =>
        contexto.Pacientes.Include(p => p.Antecedentes).SingleOrDefaultAsync(p => p.IdPaciente == idPaciente, ct);

    public Task<bool> ExisteDniAsync(string dni, int? exceptoIdPaciente, CancellationToken ct) =>
        contexto.Pacientes.AnyAsync(p => p.Dni == dni && p.IdPaciente != exceptoIdPaciente, ct);

    public async Task<SituacionDeuda> DeudaAsync(int idPaciente, CancellationToken ct)
    {
        var deuda = await contexto.Deudas.Where(d => d.IdPaciente == idPaciente).Select(d => d.DeudaTotal).FirstOrDefaultAsync(ct);
        var vencida = await contexto.AlertasDeuda.AnyAsync(a => a.IdPaciente == idPaciente, ct);
        return new SituacionDeuda(deuda, vencida);
    }

    public async Task<IReadOnlyDictionary<int, string>> NombresDeUsuariasAsync(IEnumerable<int> ids, CancellationToken ct)
    {
        var lista = ids.ToList();
        return await contexto.Usuarios.Where(u => lista.Contains(u.IdUsuario)).ToDictionaryAsync(u => u.IdUsuario, u => u.Nombre, ct);
    }

    public void Agregar(Paciente paciente) => contexto.Pacientes.Add(paciente);

    public async Task GuardarAsync(CancellationToken ct)
    {
        try
        {
            await contexto.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is SqlException { Number: 2627 or 2601 })
        {
            // Dos altas simultáneas con el mismo DNI: la restricción UNIQUE de la base decide.
            throw new Conflicto("dni", "Ya hay un paciente con ese DNI.");
        }
    }
}
