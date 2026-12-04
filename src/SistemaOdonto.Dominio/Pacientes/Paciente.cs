using System.Net.Mail;

namespace SistemaOdonto.Dominio.Pacientes;

/// <summary>Datos que se cargan o editan en la ficha del paciente.</summary>
public sealed record DatosPaciente(
    string Nombre,
    string Apellido,
    string Dni,
    DateOnly? FechaNacimiento,
    string? Direccion,
    string? Localidad,
    string? CodigoPostal,
    string? Email,
    string? Telefono,
    string? TelefonoLaboral,
    string? Empresa,
    int? IdObraSocial,
    string? NumeroAfiliado,
    int? IdPlan);

/// <summary>
/// Paciente del consultorio. No se borra nunca: tiene historia clínica, turnos y cobros asociados.
/// </summary>
public class Paciente
{
    public int IdPaciente { get; private set; }
    public string Nombre { get; private set; } = "";
    public string Apellido { get; private set; } = "";
    public string Dni { get; private set; } = "";
    public DateOnly? FechaNacimiento { get; private set; }
    public string? Direccion { get; private set; }
    public string? Localidad { get; private set; }
    public string? CodigoPostal { get; private set; }
    public string? Email { get; private set; }
    public string? Telefono { get; private set; }
    public string? TelefonoLaboral { get; private set; }
    public string? Empresa { get; private set; }
    /// <summary>Sin obra social = particular. Que exista y que el plan sea suyo lo controla el servicio (y la base).</summary>
    public int? IdObraSocial { get; private set; }
    public string? NumeroAfiliado { get; private set; }
    public int? IdPlan { get; private set; }

    private readonly List<AntecedentePaciente> _antecedentes = [];
    public IReadOnlyCollection<AntecedentePaciente> Antecedentes => _antecedentes;

    private Paciente() { } // EF Core

    public static Paciente Crear(DatosPaciente datos, DateOnly hoy)
    {
        var paciente = new Paciente();
        paciente.Actualizar(datos, hoy);
        return paciente;
    }

    /// <summary>"12.345.678" y "12 345 678" son el mismo DNI. Se admiten letras (pasaportes).</summary>
    public static string NormalizarDni(string dni) =>
        new string(dni.Where(c => c is not ('.' or ' ' or '-')).ToArray()).ToUpperInvariant();

    public void Actualizar(DatosPaciente d, DateOnly hoy)
    {
        var nombre = Limpiar(d.Nombre) ?? "";
        var apellido = Limpiar(d.Apellido) ?? "";
        var dni = NormalizarDni(d.Dni ?? "");
        var email = Limpiar(d.Email)?.ToLowerInvariant();
        var obraSocial = d.IdObraSocial;

        new Validador()
            .Si(nombre.Length == 0, "nombre", "Falta el nombre.")
            .Si(nombre.Length > 100, "nombre", "El nombre es demasiado largo.")
            .Si(apellido.Length == 0, "apellido", "Falta el apellido.")
            .Si(apellido.Length > 100, "apellido", "El apellido es demasiado largo.")
            .Si(dni.Length == 0, "dni", "Falta el DNI.")
            .Si(dni.Length > 20 || !dni.All(char.IsAsciiLetterOrDigit), "dni", "El DNI solo puede tener números y letras.")
            .Si(d.FechaNacimiento > hoy, "fechaNacimiento", "La fecha de nacimiento no puede ser futura.")
            .Si(d.FechaNacimiento < hoy.AddYears(-120), "fechaNacimiento", "Revisá la fecha de nacimiento.")
            .Si(email is not null && (email.Length > 150 || !EsEmail(email)), "email", "El email no es válido.")
            .Si(obraSocial is null && d.IdPlan is not null, "idPlan", "Un paciente particular no tiene plan.")
            .Si(obraSocial is null && Limpiar(d.NumeroAfiliado) is not null, "numeroAfiliado", "Un paciente particular no tiene número de afiliado.")
            .Si(Largo(d.Direccion) > 200, "direccion", "La dirección es demasiado larga.")
            .Si(Largo(d.Localidad) > 100, "localidad", "La localidad es demasiado larga.")
            .Si(Largo(d.CodigoPostal) > 15, "codigoPostal", "El código postal es demasiado largo.")
            .Si(Largo(d.Telefono) > 30, "telefono", "El teléfono es demasiado largo.")
            .Si(Largo(d.TelefonoLaboral) > 30, "telefonoLaboral", "El teléfono laboral es demasiado largo.")
            .Si(Largo(d.Empresa) > 100, "empresa", "El nombre de la empresa es demasiado largo.")
            .Si(Largo(d.NumeroAfiliado) > 50, "numeroAfiliado", "El número de afiliado es demasiado largo.")
            .Lanzar();

        Nombre = nombre;
        Apellido = apellido;
        Dni = dni;
        FechaNacimiento = d.FechaNacimiento;
        Direccion = Limpiar(d.Direccion);
        Localidad = Limpiar(d.Localidad);
        CodigoPostal = Limpiar(d.CodigoPostal);
        Email = email;
        Telefono = Limpiar(d.Telefono);
        TelefonoLaboral = Limpiar(d.TelefonoLaboral);
        Empresa = Limpiar(d.Empresa);
        IdObraSocial = obraSocial;
        NumeroAfiliado = obraSocial is null ? null : Limpiar(d.NumeroAfiliado);
        IdPlan = obraSocial is null ? null : d.IdPlan;
    }

    public AntecedentePaciente AgregarAntecedente(string tipo, string descripcion, bool esAlerta, int idUsuario, DateTime ahora)
    {
        var antecedente = AntecedentePaciente.Crear(IdPaciente, tipo, descripcion, esAlerta, idUsuario, ahora);
        _antecedentes.Add(antecedente);
        return antecedente;
    }

    private static string? Limpiar(string? texto) => string.IsNullOrWhiteSpace(texto) ? null : texto.Trim();

    private static int Largo(string? texto) => Limpiar(texto)?.Length ?? 0;

    private static bool EsEmail(string email) =>
        MailAddress.TryCreate(email, out var direccion) && direccion.Address == email && email.Contains('.');
}
