namespace SistemaOdonto.Dominio.Pacientes;

public static class TiposAntecedente
{
    public const string Alergia = "Alergia";
    public const string Enfermedad = "Enfermedad";
    public const string Medicacion = "Medicacion";
    public const string Observacion = "Observacion";

    public static readonly IReadOnlyList<string> Todos = [Alergia, Enfermedad, Medicacion, Observacion];
}

/// <summary>
/// Dato permanente de la ficha (alergias, enfermedades, medicación, observaciones). Los marcados
/// como alerta se muestran destacados siempre que se abre al paciente. No se editan ni se borran:
/// se dan de baja (con fecha y usuaria) y, si hace falta, se carga uno nuevo; así queda la historia.
/// </summary>
public class AntecedentePaciente
{
    public int IdAntecedente { get; private set; }
    public int IdPaciente { get; private set; }
    public string Tipo { get; private set; } = "";
    public string Descripcion { get; private set; } = "";
    public bool EsAlerta { get; private set; }
    public DateTime FechaRegistro { get; private set; }
    public int IdUsuario { get; private set; }
    public DateTime? FechaBaja { get; private set; }
    public int? IdUsuarioBaja { get; private set; }

    private AntecedentePaciente() { } // EF Core

    internal static AntecedentePaciente Crear(int idPaciente, string tipo, string descripcion, bool esAlerta, int idUsuario, DateTime ahora)
    {
        var texto = descripcion?.Trim() ?? "";
        new Validador()
            .Si(!TiposAntecedente.Todos.Contains(tipo), "tipo", "Tipo de antecedente desconocido.")
            .Si(texto.Length == 0, "descripcion", "Falta la descripción.")
            .Si(texto.Length > 500, "descripcion", "La descripción no puede superar los 500 caracteres.")
            .Lanzar();

        return new AntecedentePaciente
        {
            IdPaciente = idPaciente,
            Tipo = tipo,
            Descripcion = texto,
            EsAlerta = esAlerta,
            IdUsuario = idUsuario,
            FechaRegistro = ahora,
        };
    }

    public bool Vigente => FechaBaja is null;

    public void DarDeBaja(int idUsuario, DateTime ahora)
    {
        if (!Vigente) throw new ErrorDeValidacion("antecedente", "El antecedente ya estaba dado de baja.");
        FechaBaja = ahora;
        IdUsuarioBaja = idUsuario;
    }
}
