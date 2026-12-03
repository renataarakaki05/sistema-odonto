using Microsoft.Extensions.Time.Testing;
using SistemaOdonto.Aplicacion.Autenticacion;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Pruebas.Autenticacion;

public class ServicioAutenticacionPruebas
{
    private const string Email = "ana@ejemplo.com";
    private const string Clave = "una-clave-larga-1";

    private readonly FakeTimeProvider _reloj = new(new DateTimeOffset(2030, 1, 7, 12, 0, 0, TimeSpan.Zero));
    private readonly RepositorioEnMemoria _repo = new();
    private readonly ServicioAutenticacion _servicio;
    private readonly Usuario _ana;

    public ServicioAutenticacionPruebas()
    {
        var hasheador = new HasheadorFalso();
        _servicio = new ServicioAutenticacion(_repo, hasheador, _reloj);
        _ana = Usuario.Crear("Ana", Email, Roles.Odontologa, hasheador.Hashear(Clave));
        _repo.Agregar(_ana);
    }

    private Task<ResultadoIngreso> IngresarAsync(string email, string clave) => _servicio.IngresarAsync(email, clave, default);

    [Fact]
    public async Task Email_y_contrasena_correctos_ingresan()
    {
        var r = await IngresarAsync(" ANA@ejemplo.com ", Clave);
        Assert.Equal(EstadoIngreso.Correcto, r.Estado);
        Assert.Same(_ana, r.Usuario);
    }

    [Fact]
    public async Task Email_inexistente_y_contrasena_incorrecta_dan_la_misma_respuesta()
    {
        var inexistente = await IngresarAsync("nadie@ejemplo.com", Clave);
        var incorrecta = await IngresarAsync(Email, "otra-clave-larga");
        Assert.Equal(EstadoIngreso.CredencialesInvalidas, inexistente.Estado);
        Assert.Equal(EstadoIngreso.CredencialesInvalidas, incorrecta.Estado);
        Assert.Null(incorrecta.Usuario);
    }

    [Fact]
    public async Task Cinco_errores_bloquean_la_cuenta_aun_con_la_contrasena_correcta()
    {
        for (var i = 0; i < 4; i++)
            Assert.Equal(EstadoIngreso.CredencialesInvalidas, (await IngresarAsync(Email, "mal")).Estado);

        Assert.Equal(EstadoIngreso.Bloqueado, (await IngresarAsync(Email, "mal")).Estado);
        Assert.Equal(EstadoIngreso.Bloqueado, (await IngresarAsync(Email, Clave)).Estado);
    }

    [Fact]
    public async Task El_bloqueo_se_levanta_a_los_15_minutos()
    {
        for (var i = 0; i < 5; i++) await IngresarAsync(Email, "mal");

        _reloj.Advance(TimeSpan.FromMinutes(14));
        Assert.Equal(EstadoIngreso.Bloqueado, (await IngresarAsync(Email, Clave)).Estado);
        _reloj.Advance(TimeSpan.FromMinutes(1));
        Assert.Equal(EstadoIngreso.Correcto, (await IngresarAsync(Email, Clave)).Estado);
    }

    [Fact]
    public async Task Desbloquear_permite_ingresar_antes_de_los_15_minutos()
    {
        for (var i = 0; i < 5; i++) await IngresarAsync(Email, "mal");

        _ana.Desbloquear();
        Assert.Equal(EstadoIngreso.Correcto, (await IngresarAsync(Email, Clave)).Estado);
    }

    [Fact]
    public async Task Un_ingreso_correcto_reinicia_los_errores()
    {
        for (var i = 0; i < 4; i++) await IngresarAsync(Email, "mal");

        Assert.Equal(EstadoIngreso.Correcto, (await IngresarAsync(Email, Clave)).Estado);
        Assert.Equal(0, _ana.IntentosFallidos);
        Assert.Equal(EstadoIngreso.CredencialesInvalidas, (await IngresarAsync(Email, "mal")).Estado);
    }

    [Fact]
    public async Task Una_usuaria_desactivada_no_ingresa()
    {
        var desactivada = Usuario.Crear("Eva", "eva@ejemplo.com", Roles.Recepcionista, "h:" + Clave);
        typeof(Usuario).GetProperty(nameof(Usuario.Activo))!.SetValue(desactivada, false);
        _repo.Agregar(desactivada);

        Assert.Equal(EstadoIngreso.CredencialesInvalidas, (await IngresarAsync("eva@ejemplo.com", Clave)).Estado);
    }

    [Fact]
    public async Task Cambiar_la_contrasena_invalida_las_sesiones()
    {
        var sello = _ana.SelloSeguridad;
        Assert.True(await _servicio.SesionVigenteAsync(_ana.IdUsuario, sello, default));

        _ana.CambiarContrasena("h:otra");
        Assert.False(await _servicio.SesionVigenteAsync(_ana.IdUsuario, sello, default));
    }

    [Fact]
    public async Task Contrasena_con_hash_viejo_se_rehashea()
    {
        _ana.ActualizarHash("viejo:" + Clave);
        Assert.Equal(EstadoIngreso.Correcto, (await IngresarAsync(Email, Clave)).Estado);
        Assert.Equal("h:" + Clave, _ana.ContrasenaHash);
    }

    [Theory]
    [InlineData("corta", false)]
    [InlineData("doce-letras!", true)]
    public void Largo_minimo_de_contrasena(string contrasena, bool valida)
    {
        Assert.Equal(valida, ServicioAutenticacion.ValidarContrasenaNueva(contrasena) is null);
    }

    private sealed class RepositorioEnMemoria : IRepositorioUsuarios
    {
        private readonly List<Usuario> _usuarios = [];

        public Task<Usuario?> BuscarPorEmailAsync(string email, CancellationToken ct) =>
            Task.FromResult(_usuarios.SingleOrDefault(u => u.Email == email));

        public Task<Usuario?> BuscarPorIdAsync(int idUsuario, CancellationToken ct) =>
            Task.FromResult(_usuarios.SingleOrDefault(u => u.IdUsuario == idUsuario));

        public void Agregar(Usuario usuario) => _usuarios.Add(usuario);

        public Task GuardarAsync(CancellationToken ct) => Task.CompletedTask;
    }

    private sealed class HasheadorFalso : IHasheadorContrasenas
    {
        public string Hashear(string contrasena) => "h:" + contrasena;

        public VerificacionContrasena Verificar(string hash, string contrasena) =>
            hash == "h:" + contrasena ? VerificacionContrasena.Correcta
            : hash == "viejo:" + contrasena ? VerificacionContrasena.CorrectaRehashear
            : VerificacionContrasena.Incorrecta;
    }
}
